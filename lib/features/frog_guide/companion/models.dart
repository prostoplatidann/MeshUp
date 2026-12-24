import 'dart:async';
import 'knowledge.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/models/frog_presence.dart';
import '../../../state/app_controller.dart';
import '../../local_reader/reader_store.dart';

const _manifestSha =
    '514c24d38fd3e77292b7c08803b35b1222e73fb8d5cc0dd8740db74682eb052c';
const frogModelChannel = MethodChannel('ru.meshup/frog_intelligence');

class FrogModelSpec {
  const FrogModelSpec(this.id, this.name, this.bytes, this.ramMiB, this.sha,
      this.source, this.quant);
  final String id, name, sha, quant;
  final Uri source;
  final int bytes, ramMiB;
  static Future<List<FrogModelSpec>> verified() async {
    final raw = await rootBundle.load('assets/frog-models-v1.json');
    final b = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
    if (b.length > 12000 || sha256.convert(b).toString() != _manifestSha)
      throw const FormatException('Подпись APK не подтверждает этот манифест.');
    final v = jsonDecode(utf8.decode(b)) as Map;
    if (v['schema'] != 1 || v['id'] != 'meshup-frog-models-v1')
      throw const FormatException();
    return [
      for (final m in v['models'] as List)
        FrogModelSpec(m['id'], m['name'], m['bytes'], m['ram_mib'], m['sha256'],
            Uri.parse(m['source']), m['quant'])
    ];
  }
}

class FrogModelManager extends ChangeNotifier {
  FrogModelManager(
      {Future<List<FrogModelSpec>> Function()? manifest,
      HttpClient Function()? newClient})
      : _manifest = manifest ?? FrogModelSpec.verified,
        _newClient = newClient ?? _defaultClient;
  final Future<List<FrogModelSpec>> Function() _manifest;
  final HttpClient Function() _newClient;
  static HttpClient _defaultClient() =>
      HttpClient()..findProxy = HttpClient.findProxyFromEnvironment;
  Completer<void>? _closing;
  bool _isKnown(FrogModelSpec s) =>
      RegExp(r'^[a-z0-9]{2,9}$').hasMatch(s.id) &&
      models.any((m) =>
          m.id == s.id &&
          m.sha == s.sha &&
          m.bytes == s.bytes &&
          m.source == s.source);
  List<FrogModelSpec> models = [];
  final bytes = <String, int>{}, complete = <String>{};
  String? active, selected, notice;
  bool verifying = false, supported = false, low = true, disposed = false;
  int freeDisk = 0, freeRam = 0, _epoch = 0;
  Directory? _dir;
  HttpClient? _client;
  Isolate? _hash;
  Completer<String>? _digest;
  ReceivePort? _port;
  void _emit() {
    if (!disposed) notifyListeners();
  }

  String get _root => _dir!.path;
  File _f(FrogModelSpec s, {bool part = false}) =>
      File(_root + '/' + s.id + '.gguf' + (part ? '.part' : ''));
  Future<void> refresh() async {
    try {
      models = await _manifest();
      final d = await frogModelChannel.invokeMapMethod<String, dynamic>('info');
      if (disposed || d == null) return;
      supported = d['supported'] == true;
      low = d['low'] != false;
      freeDisk = d['freeDisk'] as int;
      freeRam = d['freeRam'] as int;
      _dir = Directory(d['directory'] as String);
      for (final s in models) {
        final f = _f(s), p = _f(s, part: true);
        if (await f.exists() && await f.length() == s.bytes) {
          complete.add(s.id);
          bytes[s.id] = s.bytes;
        } else {
          complete.remove(s.id);
          bytes[s.id] = await p.exists() ? await p.length() : 0;
        }
      }
      selected = (await SharedPreferences.getInstance())
          .getString('frog.verified_model.v1');
    } catch (_) {
      notice = 'Локальный движок недоступен на этой платформе.';
    }
    _emit();
  }

  Future<void> select(String? id) async {
    if (id != null && !complete.contains(id)) return;
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove('frog.verified_model.v1');
    } else {
      await prefs.setString('frog.verified_model.v1', id);
    }
    selected = id;
    _emit();
  }

  static bool allowedHost(Uri u) =>
      u.scheme == 'https' &&
      u.userInfo.isEmpty &&
      (!u.hasPort || u.port == 443) &&
      (u.host == 'huggingface.co' ||
          u.host.endsWith('.huggingface.co') ||
          u.host.endsWith('.hf.co'));
  static bool room(
          FrogModelSpec s, int disk, int ram, bool low, int existing) =>
      !low &&
      ram >= s.ramMiB * 1048576 &&
      disk >= s.bytes - existing + 96 * 1048576;
  static Future<void> _hashFile((String, SendPort) m) async {
    try {
      final d = await sha256.bind(File(m.$1).openRead()).first;
      m.$2.send(d.toString());
    } catch (_) {
      m.$2.send('');
    }
  }

  Future<String> _checksum(File f, int ticket) async {
    final port = ReceivePort();
    final done = Completer<String>();
    _port = port;
    _digest = done;
    port.listen((v) {
      if (!done.isCompleted) done.complete(v is String ? v : '');
    });
    final iso = await Isolate.spawn(_hashFile, (f.path, port.sendPort));
    if (ticket != _epoch) {
      iso.kill(priority: Isolate.immediate);
      port.close();
      return '';
    }
    _hash = iso;
    try {
      return await done.future;
    } finally {
      port.close();
      iso.kill(priority: Isolate.immediate);
      if (identical(_hash, iso)) _hash = null;
    }
  }

  Future<void> download(FrogModelSpec s) async {
    if (active != null || disposed) return;
    final closing = _closing;
    if (closing != null) await closing.future;
    if (active != null || disposed) return;
    final finished = Completer<void>();
    _closing = finished;
    final ticket = ++_epoch;
    active = s.id;
    notice = null;
    _emit();
    bool valid() => ticket == _epoch && !disposed;
    IOSink? sink;
    try {
      await refresh();
      if (!valid()) return;
      if (!_isKnown(s))
        throw const FormatException(
            'Эта модель не указана в проверенном манифесте.');
      if (!supported || _dir == null)
        throw const FormatException(
            'Нужен поддерживаемый 64-разрядный Android.');
      final f = _f(s), part = _f(s, part: true);
      var n = await part.exists() ? await part.length() : 0;
      if (complete.contains(s.id)) return;
      if (n < 0 || n > s.bytes)
        throw const FormatException(
            'Частичный файл повреждён. Удали его и попробуй снова.');
      if (!room(s, freeDisk, freeRam, low, n))
        throw const FormatException(
            'Сейчас недостаточно свободной памяти или места. Загрузка не начата.');
      if (n < s.bytes) {
        final c = _newClient()
          ..autoUncompress = false
          ..connectionTimeout = const Duration(seconds: 15);
        _client = c;
        var u = s.source;
        HttpClientResponse? response;
        for (int redirects = 0; redirects < 6; redirects++) {
          if (!valid() || !allowedHost(u))
            throw const FormatException('Недопустимый адрес модели.');
          final r = await c.getUrl(u);
          r.followRedirects = false;
          r.headers.set('Accept-Encoding', 'identity');
          if (n > 0) r.headers.set('Range', 'bytes=' + n.toString() + '-');
          final res = await r.close();
          if ([301, 302, 303, 307, 308].contains(res.statusCode)) {
            final path = res.headers.value('location');
            if (path == null || path.length > 8192) break;
            u = u.resolve(path);
            await res.drain<void>().timeout(const Duration(seconds: 8));
            continue;
          }
          response = res;
          break;
        }
        if (response == null || !valid())
          throw const FormatException(
              'Не удалось получить модель с официального источника.');
        if (n > 0 && response.statusCode == 206) {
          final expected = 'bytes ' +
              n.toString() +
              '-' +
              (s.bytes - 1).toString() +
              '/' +
              s.bytes.toString();
          if (response.headers.value('content-range') != expected)
            throw const FormatException(
                'Источник не подтвердил точку продолжения.');
        } else if (response.statusCode == 200) {
          n = 0;
        } else {
          throw FormatException(
              'Источник вернул HTTP ' + response.statusCode.toString() + '.');
        }
        if (response.contentLength >= 0 &&
            response.contentLength != s.bytes - n)
          throw const FormatException('Объём не совпадает с манифестом.');
        sink = part.openWrite(mode: n > 0 ? FileMode.append : FileMode.write);
        var threshold = n + 1048576;
        await for (final block
            in response.timeout(const Duration(seconds: 25))) {
          if (!valid()) return;
          if (n + block.length > s.bytes)
            throw const FormatException('Файл больше заявленного.');
          sink.add(block);
          n += block.length;
          if (n >= threshold) {
            await sink.flush();
            bytes[s.id] = n;
            threshold = n + 1048576;
            _emit();
          }
        }
        await sink.flush();
        await sink.close();
        sink = null;
        if (!valid()) return;
      }
      if (!await part.exists() || await part.length() != s.bytes)
        throw const FormatException('Загрузка прервалась. Можно продолжить.');
      bytes[s.id] = s.bytes;
      verifying = true;
      _emit();
      final digest = await _checksum(part, ticket);
      if (!valid()) return;
      if (digest != s.sha) {
        await part.delete();
        throw const FormatException(
            'Вычисленный хеш файла не совпал с доверенным манифестом приложения. Копия удалена.');
      }
      await part.rename(f.path);
      if (valid()) {
        complete.add(s.id);
        notice =
            'Веса модели проверены. Включи модель и попроси короткий ответ.';
      }
    } catch (e) {
      if (valid())
        notice = e is FormatException
            ? e.message
            : 'Соединение прервано. Проверь сеть и продолжи загрузку.';
    } finally {
      if (sink != null) {
        try {
          await sink.flush();
          await sink.close();
        } catch (_) {}
      }
      if (valid()) {
        _client?.close(force: true);
        _client = null;
        verifying = false;
        active = null;
        _emit();
      }
      if (identical(_closing, finished)) _closing = null;
      if (!finished.isCompleted) finished.complete();
    }
  }

  void pause() {
    _epoch++;
    _client?.close(force: true);
    _client = null;
    _hash?.kill(priority: Isolate.immediate);
    _hash = null;
    _port?.close();
    _port = null;
    final d = _digest;
    if (d != null && !d.isCompleted) d.complete('');
    _digest = null;
    active = null;
    verifying = false;
    _emit();
  }

  Future<void> remove(FrogModelSpec s) async {
    pause();
    final closing = _closing;
    if (closing != null) await closing.future;
    if (_dir == null || !_isKnown(s)) return;
    for (final f in [_f(s), _f(s, part: true)]) {
      if (await f.exists()) await f.delete();
    }
    if (selected == s.id) await select(null);
    await refresh();
  }

  @override
  void dispose() {
    disposed = true;
    pause();
    super.dispose();
  }
}

class FrogModelsPage extends StatefulWidget {
  const FrogModelsPage({super.key, required this.ctrl});
  final AppController ctrl;
  @override
  State<FrogModelsPage> createState() => _ModelPageState();
}

class _ModelPageState extends State<FrogModelsPage>
    with WidgetsBindingObserver {
  final manager = FrogModelManager();
  String? owner;
  bool foreground = true;
  String? probe;
  bool probing = false;
  bool get authorized =>
      mounted &&
      foreground &&
      owner != null &&
      readerOwnerForSession(widget.ctrl.session) == owner &&
      !widget.ctrl.isAppLocked &&
      widget.ctrl.settings.frogPresence == FrogPresence.companion;
  @override
  void initState() {
    super.initState();
    owner = readerOwnerForSession(widget.ctrl.session);
    widget.ctrl.addListener(_secure);
    WidgetsBinding.instance.addObserver(this);
    manager.refresh();
  }

  void _secure() {
    if (!authorized) {
      manager.pause();
      unawaited(
          frogModelChannel.invokeMethod('cancel').catchError((_) => null));
      if (mounted) setState(() => probe = null);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    foreground = s == AppLifecycleState.resumed;
    _secure();
    if (foreground && mounted) {
      manager.refresh();
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.ctrl.removeListener(_secure);
    manager.dispose();
    super.dispose();
  }

  Future<void> agree(FrogModelSpec s) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: Text(s.name),
                content: Text('Скачать ' +
                    (s.bytes / 1048576).ceil().toString() +
                    ' МиБ с официального Hugging Face? Данные дневника не отправляются. Загрузка продолжится только пока открыт этот экран.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Отмена')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Скачать'))
                ]));
    if (yes == true && authorized) await manager.download(s);
  }

  Future<void> check(FrogModelSpec s) async {
    if (!authorized || probing) return;
    setState(() => probing = true);
    try {
      final b = await frogModelChannel.invokeMethod<Uint8List>('answer', {
        'model': s.id,
        'owner': owner,
        'message': 'Поздоровайся одним коротким предложением.'
      });
      if (authorized)
        setState(() => probe = b == null
            ? 'Движок не ответил в отведённое время.'
            : (FrogIntent.parse(jsonDecode(utf8.decode(b)))?.line ??
                'Ответ не прошёл проверку формата.'));
    } catch (_) {
      if (authorized)
        setState(() => probe = 'Не удалось получить проверочный ответ.');
    } finally {
      if (mounted) setState(() => probing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Локальные модели')),
      body: !authorized
          ? const Center(child: Text('Экран недоступен'))
          : AnimatedBuilder(
              animation: manager,
              builder: (c, _) =>
                  ListView(padding: const EdgeInsets.all(16), children: [
                    const Text(
                        'Эксперимент. Эксперимент для тестирования. Модель может ошибаться, а старший вариант не успел ответить в нашем CPU-тесте. Основные реакции и движения доступны без неё. В модель попадает только текст твоего сообщения; облачного ИИ нет.'),
                    if (manager.notice != null) Text(manager.notice!),
                    if (!manager.supported)
                      const Text(
                          'Для генерации требуется поддерживаемый 64-разрядный Android.'),
                    for (final s in manager.models)
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s.name + ' · ' + s.quant,
                                        style:
                                            Theme.of(c).textTheme.titleMedium),
                                    Text((s.bytes / 1048576).ceil().toString() +
                                        ' МиБ загрузки · от ' +
                                        s.ramMiB.toString() +
                                        ' МиБ свободной памяти · Apache 2.0'),
                                    Text(s.id == 'q06'
                                        ? 'Для коротких фраз; ошибки вероятны.'
                                        : s.id == 'q17'
                                            ? 'Больше контекста в ответе, медленнее.'
                                            : 'Требовательный пробный вариант. Не рекомендуется на слабом телефоне.'),
                                    if (manager.active == s.id)
                                      LinearProgressIndicator(
                                          value: manager.verifying
                                              ? null
                                              : (manager.bytes[s.id] ?? 0) /
                                                  s.bytes),
                                    Wrap(spacing: 4, children: [
                                      if (!manager.complete.contains(s.id) &&
                                          manager.active == null)
                                        TextButton(
                                            onPressed: manager.supported
                                                ? () => agree(s)
                                                : null,
                                            child: Text(
                                                (manager.bytes[s.id] ?? 0) > 0
                                                    ? 'Продолжить'
                                                    : 'Скачать')),
                                      if (manager.active == s.id)
                                        TextButton(
                                            onPressed: manager.pause,
                                            child: const Text('Пауза')),
                                      if (manager.complete.contains(s.id))
                                        TextButton(
                                            onPressed: () => manager.select(
                                                manager.selected == s.id
                                                    ? null
                                                    : s.id),
                                            child: Text(manager.selected == s.id
                                                ? 'Выключить'
                                                : 'Использовать')),
                                      if (manager.complete.contains(s.id))
                                        TextButton(
                                            onPressed:
                                                probing ? null : () => check(s),
                                            child:
                                                const Text('Проверить ответ')),
                                      if ((manager.bytes[s.id] ?? 0) > 0 ||
                                          manager.active == s.id)
                                        TextButton(
                                            onPressed: () => manager.remove(s),
                                            child: const Text(
                                                'Отменить и удалить'))
                                    ])
                                  ]))),
                    if (probing) const LinearProgressIndicator(),
                    if (probe != null) Text(probe!),
                  ])));
}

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
    '65db4b4c037a9cc3d57c76c34a15e07abab10ffdcf7b1f24b205b8dd2881da58';
const frogModelChannel = MethodChannel('ru.meshup/frog_intelligence');

enum FrogEngineCode {
  ok('ok', 'Ответ получен.'),
  unsupported(
    'unsupported',
    'Локальная модель не поддерживается этим устройством.',
  ),
  lowMemory(
    'low_memory',
    'Недостаточно свободной оперативной памяти. Закрой другие приложения или используй лягушку без модели.',
  ),
  busy('busy', 'Модель уже выполняет запрос. Дождись ответа или отмени его.'),
  unauthorized('unauthorized', 'Запрос недоступен для текущего профиля.'),
  invalidRequest(
    'invalid_request',
    'Запрос не принят. Попробуй короткое сообщение.',
  ),
  fileMissing('file_missing', 'Файл модели отсутствует. Скачай модель заново.'),
  fileInvalid(
    'file_invalid',
    'Файл модели не прошёл проверку. Удали его и скачай заново.',
  ),
  fileChanged(
    'file_changed',
    'Файл модели изменился. Удали его и скачай заново.',
  ),
  verifyTimeout(
    'verify_timeout',
    'Не удалось вовремя проверить файл модели. Освободи оперативную память или используй лягушку без модели.',
  ),
  bindFailed(
    'bind_failed',
    'Не удалось запустить изолированный движок. Попробуй ещё раз.',
  ),
  bindTimeout(
    'bind_timeout',
    'Изолированный движок не успел запуститься. Попробуй ещё раз.',
  ),
  engineUnavailable(
    'engine_unavailable',
    'Локальный движок недоступен. Проверь версию приложения и поддержку устройства.',
  ),
  serviceLost(
    'service_lost',
    'Связь с изолированным движком потеряна. Попробуй ещё раз или используй лягушку без модели.',
  ),
  loadFailed(
    'load_failed',
    'Не удалось загрузить веса модели. Проверь файл и свободную память.',
  ),
  loadTimeout(
    'load_timeout',
    'Модель не успела загрузить веса. Освободи оперативную память или используй лягушку без модели.',
  ),
  contextFailed(
    'context_failed',
    'Не удалось подготовить память для ответа. Освободи оперативную память или используй лягушку без модели.',
  ),
  contextTimeout(
    'context_timeout',
    'Не удалось вовремя подготовить память для ответа. Освободи оперативную память или используй лягушку без модели.',
  ),
  prefillFailed(
    'prefill_failed',
    'Движок не смог обработать сообщение. Попробуй более короткий вопрос.',
  ),
  prefillTimeout(
    'prefill_timeout',
    'Движок не успел обработать сообщение. Попробуй короткий вопрос или используй лягушку без модели.',
  ),
  generationFailed(
    'generation_failed',
    'Движок не смог сформировать ответ. Попробуй ещё раз.',
  ),
  generationTimeout(
    'generation_timeout',
    'Генерация не успела завершиться. Попробуй короткий вопрос или используй лягушку без модели.',
  ),
  invalidOutput(
    'invalid_output',
    'Модель не сформировала пригодный ответ. Попробуй другой вопрос.',
  ),
  promptTooLong(
    'prompt_too_long',
    'Сообщение слишком длинное для модели. Сократи его.',
  ),
  cancelled('cancelled', 'Запрос отменён.'),
  internalError(
    'internal_error',
    'Локальный движок завершился с ошибкой. Попробуй ещё раз.',
  ),
  idle('idle', 'Ожидание запуска…'),
  running('running', 'Локальная обработка…'),
  // Dart-only transport states. Never interpret an unknown wire value as a timeout.
  connectionTimeout(
    '',
    'Приложение не получило подтверждение от движка. Попробуй позже.',
  ),
  invalidResponse(
    '',
    'Движок не передал корректный результат. Попробуй обновить приложение.',
  ),
  notReturned('', 'Движок не вернул результат.'),
  retiredModel('',
      'Старая модель Qwen отключена. Файлы сохранены. Выбери Gemma 3 в разделе локальных моделей.'),
  templateInvalid('template_invalid',
      'Шаблон или токены модели несовместимы с движком. Не подменяй файл; переустанови модель или обнови приложение.'),
  termsRequired('terms_required',
      'Для Gemma 3 нужно самостоятельно принять условия использования в настройках модели. Обычная лягушка доступна без неё.');

  const FrogEngineCode(this.wire, this.message);
  final String wire, message;
  static FrogEngineCode? parse(Object? v) {
    if (v is! String || v.isEmpty) return null;
    return values.where((c) => c.wire == v).firstOrNull;
  }
}

enum FrogEnginePhase {
  idle('Ожидание запуска…'),
  verify('Проверяю файл модели…'),
  bind('Запускаю изолированный движок…'),
  load('Загружаю веса модели…'),
  context('Подготавливаю память для ответа…'),
  prefill('Обрабатываю сообщение…'),
  generate('Формирую ответ…'),
  complete('Проверяю ответ…');

  const FrogEnginePhase(this.label);
  final String label;
  static FrogEnginePhase? parse(Object? v) =>
      values.where((p) => p.name == v).firstOrNull;
}

int? _boundedInt(Object? v, int maximum) =>
    v is int && v >= 0 && v <= maximum ? v : null;

class FrogEngineProgress {
  const FrogEngineProgress(
    this.phase,
    this.code,
    this.percent,
    this.tokens,
    this.warm,
  );
  final FrogEnginePhase phase;
  final FrogEngineCode code;
  final int? percent;
  final int tokens;
  final bool warm;
  static FrogEngineProgress? parse(Object? raw) {
    if (raw is! Map ||
        !raw.keys.every(
          const {'phase', 'code', 'percent', 'tokens', 'warm'}.contains,
        )) return null;
    final phase = FrogEnginePhase.parse(raw['phase']);
    final code = FrogEngineCode.parse(raw['code']);
    final tokens = _boundedInt(raw['tokens'], 4096);
    final percent = _boundedInt(raw['percent'], 100);
    final warm = raw['warm'];
    if (phase == null ||
        code == null ||
        tokens == null ||
        warm is! bool ||
        (raw['percent'] != null && percent == null)) return null;
    return FrogEngineProgress(phase, code, percent, tokens, warm);
  }

  String get label => code != FrogEngineCode.ok &&
          code != FrogEngineCode.idle &&
          code != FrogEngineCode.running
      ? code.message
      : '${phase.label}${percent == null ? '' : ' $percent%'}${phase == FrogEnginePhase.generate ? ' · $tokens ток.' : ''}';
}

class FrogEngineResult {
  const FrogEngineResult(
    this.code, {
    this.phase,
    this.answer,
    this.warm = false,
    this.loadMs = 0,
    this.contextMs = 0,
    this.prefillMs = 0,
    this.generateMs = 0,
    this.tokens = 0,
  });
  final FrogEngineCode code;
  final FrogEnginePhase? phase;
  final Uint8List? answer;
  final bool warm;
  final int loadMs, contextMs, prefillMs, generateMs, tokens;
  static FrogEngineResult parse(Object? raw) {
    if (raw == null) return const FrogEngineResult(FrogEngineCode.notReturned);
    const invalid = FrogEngineResult(FrogEngineCode.invalidResponse);
    if (raw is! Map ||
        !raw.keys.every(
          const {
            'code',
            'phase',
            'answer',
            'warm',
            'loadMs',
            'contextMs',
            'prefillMs',
            'generateMs',
            'tokens',
          }.contains,
        )) return invalid;
    final code = FrogEngineCode.parse(raw['code']);
    final phase = FrogEnginePhase.parse(raw['phase']);
    final b = raw['answer'];
    final warm = raw['warm'];
    final load = _boundedInt(raw['loadMs'], 240000);
    final context = raw.containsKey('contextMs')
        ? _boundedInt(raw['contextMs'], 240000)
        : 0;
    final prefill = _boundedInt(raw['prefillMs'], 240000);
    final generate = _boundedInt(raw['generateMs'], 240000);
    final tokens = _boundedInt(raw['tokens'], 4096);
    if (code == null ||
        code == FrogEngineCode.idle ||
        code == FrogEngineCode.running ||
        phase == null ||
        warm is! bool ||
        load == null ||
        context == null ||
        prefill == null ||
        generate == null ||
        tokens == null ||
        (b != null && (b is! Uint8List || b.length > 1800))) return invalid;
    if (code == FrogEngineCode.ok &&
        (b is! Uint8List || b.isEmpty || phase != FrogEnginePhase.complete))
      return const FrogEngineResult(FrogEngineCode.invalidOutput);
    if (code != FrogEngineCode.ok && b != null) return invalid;
    return FrogEngineResult(
      code,
      phase: phase,
      answer: b as Uint8List?,
      warm: warm,
      loadMs: load,
      contextMs: context,
      prefillMs: prefill,
      generateMs: generate,
      tokens: tokens,
    );
  }

  // Echoes are structurally valid but must never count as a useful response.
  static bool nonEcho(String question, String line) {
    List<String> words(String v) => RegExp(
          r'[а-яёa-z0-9]+',
          caseSensitive: false,
        ).allMatches(v.toLowerCase()).map((x) => x.group(0)!).toList();
    final a = words(question), b = words(line);
    if (b.length < 2 || a.join(' ') == b.join(' ')) return false;
    final aa = a.toSet(), bb = b.toSet();
    return !(aa.length >= 4 &&
        bb.length >= 4 &&
        aa.intersection(bb).length / aa.union(bb).length > .84);
  }

  FrogIntent? intent() {
    final b = answer;
    if (code != FrogEngineCode.ok || b == null) return null;
    try {
      return FrogIntent.parse(jsonDecode(utf8.decode(b)));
    } catch (_) {
      return null;
    }
  }

  String get diagnostic => code != FrogEngineCode.ok
      ? code.message
      : '${warm ? 'Модель уже была загружена' : 'Холодный запуск'} · '
          'веса ${loadMs} мс · контекст ${contextMs} мс · ввод ${prefillMs} мс · ответ ${generateMs} мс · $tokens ток.';
}

/// One native request per process; an operation owns its cancellation and progress.
/// Closing an old screen must never cancel a newer operation. Model selection/removal
/// is intentionally global and holds a barrier through the file/preferences mutation.
class FrogEngineOperation {
  static FrogEngineOperation? _active;
  static Future<bool>? _releasing;
  static bool _changingModel = false;
  bool _cancelled = false;
  bool _polled = false;
  String? _owner;
  bool get running => identical(_active, this) && !_cancelled;

  Future<FrogEngineResult> run(
    String owner,
    String model,
    String message,
    bool Function() current,
  ) async {
    if (model != frogRecommendedModelId)
      return FrogEngineResult(frogLegacyModelIds.contains(model)
          ? FrogEngineCode.retiredModel
          : FrogEngineCode.invalidRequest);
    if (_cancelled || !current())
      return const FrogEngineResult(FrogEngineCode.cancelled);
    if (_active != null || _releasing != null || _changingModel) {
      return const FrogEngineResult(FrogEngineCode.busy);
    }
    _active = this;
    _owner = owner;
    try {
      final raw = await frogModelChannel.invokeMethod<Object?>('answer', {
        'owner': owner,
        'model': model,
        'message': message,
      }).timeout(const Duration(seconds: 180));
      if (model != frogRecommendedModelId)
        return FrogEngineResult(frogLegacyModelIds.contains(model)
            ? FrogEngineCode.retiredModel
            : FrogEngineCode.invalidRequest);
      if (_cancelled || !current())
        return const FrogEngineResult(FrogEngineCode.cancelled);
      return FrogEngineResult.parse(raw);
    } on TimeoutException {
      await cancel();
      return const FrogEngineResult(FrogEngineCode.connectionTimeout);
    } on MissingPluginException {
      return const FrogEngineResult(FrogEngineCode.engineUnavailable);
    } catch (_) {
      return const FrogEngineResult(FrogEngineCode.internalError);
    } finally {
      if (identical(_active, this)) _active = null;
      _owner = null;
    }
  }

  Future<FrogEngineProgress?> progress() async {
    final owner = _owner;
    if (!running || owner == null || _polled) return null;
    _polled = true;
    try {
      final raw = await frogModelChannel.invokeMethod<Object?>(
          'progress', {'owner': owner}).timeout(const Duration(seconds: 2));
      return running ? FrogEngineProgress.parse(raw) : null;
    } catch (_) {
      return null;
    } finally {
      _polled = false;
    }
  }

  Future<bool> cancel() {
    _cancelled = true;
    if (!identical(_active, this)) return Future.value(true);
    return _release();
  }

  static Future<bool> _release() {
    final old = _releasing;
    if (old != null) return old;
    final done = Completer<bool>();
    _releasing = done.future;
    final victim = _active;
    if (victim != null) victim._cancelled = true;
    unawaited(() async {
      bool ok = false;
      try {
        final reply = await frogModelChannel
            .invokeMethod<Object?>('cancel')
            .timeout(const Duration(seconds: 8));
        // Deleting files is allowed only after the native release acknowledges success.
        ok = reply == true;
      } catch (_) {
        // Never delete a model on a failed native release.
      } finally {
        if (ok && identical(_active, victim)) _active = null;
        _releasing = null;
        done.complete(ok);
      }
    }());
    return done.future;
  }

  static Future<bool> changeModel(
    Future<void> Function() change,
    bool Function() current,
  ) async {
    if (_changingModel || !current()) return false;
    _changingModel = true;
    try {
      if (!await _release() || !current()) return false;
      await change();
      return true;
    } finally {
      _changingModel = false;
    }
  }
}

const frogRecommendedModelId = 'gemma1b';
const frogLegacyModelIds = {'q06', 'q17', 'q4'};
const frogModelPreference = 'frog.verified_model.v1';

class FrogModelSpec {
  const FrogModelSpec(this.id, this.name, this.bytes, this.ramMiB, this.sha,
      this.source, this.quant,
      {this.license = '',
      this.termsUrl,
      this.prohibitedUseUrl,
      this.termsSha = '',
      this.prohibitedUseSha = '',
      this.termsVersion = ''});
  final String id,
      name,
      sha,
      quant,
      license,
      termsSha,
      prohibitedUseSha,
      termsVersion;
  final Uri source;
  final Uri? termsUrl, prohibitedUseUrl;
  final int bytes, ramMiB;
  static Future<({List<FrogModelSpec> models, List<FrogModelSpec> legacy})>
      _verifiedCatalog() async {
    final raw = await rootBundle.load('assets/frog-models-v1.json');
    final b = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
    if (b.length > 12000 || sha256.convert(b).toString() != _manifestSha) {
      throw const FormatException('Подпись APK не подтверждает этот манифест.');
    }
    final v = jsonDecode(utf8.decode(b)) as Map;
    if (v['schema'] != 2 || v['id'] != 'meshup-frog-models-v2')
      throw const FormatException();
    FrogModelSpec decode(Object? entry) {
      final m = entry as Map;
      final terms = m['terms_url'], prohibited = m['prohibited_use_url'];
      return FrogModelSpec(m['id'], m['name'], m['bytes'], m['ram_mib'],
          m['sha256'], Uri.parse(m['source']), m['quant'],
          license: m['license'] as String? ?? '',
          termsUrl: terms is String ? Uri.parse(terms) : null,
          prohibitedUseUrl: prohibited is String ? Uri.parse(prohibited) : null,
          termsSha: m['terms_sha256'] as String? ?? '',
          prohibitedUseSha: m['prohibited_use_sha256'] as String? ?? '',
          termsVersion: m['terms_version'] as String? ?? '');
    }

    final models = (v['models'] as List).map(decode).toList();
    final legacy = (v['legacy'] as List).map(decode).toList();
    if (models.length != 1 ||
        models.single.id != frogRecommendedModelId ||
        models.single.license.isEmpty ||
        models.single.termsVersion.isEmpty ||
        models.single.termsUrl?.scheme != 'https' ||
        models.single.prohibitedUseUrl?.scheme != 'https' ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(models.single.termsSha) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(models.single.prohibitedUseSha) ||
        legacy.length != frogLegacyModelIds.length ||
        legacy
            .map((m) => m.id)
            .toSet()
            .difference(frogLegacyModelIds)
            .isNotEmpty ||
        legacy.map((m) => m.id).toSet().length != legacy.length)
      throw const FormatException();
    return (models: models, legacy: legacy);
  }

  static Future<List<FrogModelSpec>> verified() async =>
      (await _verifiedCatalog()).models;
  static Future<List<FrogModelSpec>> verifiedLegacy() async =>
      (await _verifiedCatalog()).legacy;
}

class FrogModelManager extends ChangeNotifier {
  FrogModelManager({
    Future<List<FrogModelSpec>> Function()? manifest,
    Future<List<FrogModelSpec>> Function()? legacyManifest,
    HttpClient Function()? newClient,
    this.consentOwner,
  })  : _manifest = manifest ?? FrogModelSpec.verified,
        _legacyManifest = legacyManifest ??
            (manifest == null ? FrogModelSpec.verifiedLegacy : _emptyLegacy),
        _newClient = newClient ?? _defaultClient;
  static Future<List<FrogModelSpec>> _emptyLegacy() async => [];
  final Future<List<FrogModelSpec>> Function() _manifest, _legacyManifest;
  final String? consentOwner;
  final HttpClient Function() _newClient;
  static HttpClient _defaultClient() =>
      HttpClient()..findProxy = HttpClient.findProxyFromEnvironment;
  Completer<void>? _closing;
  bool _isKnown(FrogModelSpec s, {bool includeLegacy = false}) =>
      RegExp(r'^[a-z0-9]{2,9}$').hasMatch(s.id) &&
      (includeLegacy ? [...models, ...legacy] : models).any(
        (m) =>
            m.id == s.id &&
            m.sha == s.sha &&
            m.bytes == s.bytes &&
            m.source == s.source &&
            m.termsSha == s.termsSha &&
            m.prohibitedUseSha == s.prohibitedUseSha &&
            m.termsUrl == s.termsUrl &&
            m.prohibitedUseUrl == s.prohibitedUseUrl,
      );
  List<FrogModelSpec> models = [], legacy = [];
  final legacyInstalled = <String, int>{}, legacyPartial = <String, int>{};
  final bytes = <String, int>{}, complete = <String>{};
  String? active, selected, notice;
  bool verifying = false,
      supported = false,
      low = true,
      disposed = false,
      gemmaTermsAccepted = false;
  int freeDisk = 0, freeRam = 0, _epoch = 0, _refreshEpoch = 0;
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
  void invalidateConsent() {
    _refreshEpoch++;
    gemmaTermsAccepted = false;
    _emit();
  }

  Future<void> refresh() async {
    final ticket = ++_refreshEpoch;
    bool current() => ticket == _refreshEpoch && !disposed;
    gemmaTermsAccepted = false;
    try {
      models = await _manifest();
      legacy = await _legacyManifest();
      if (!current()) return;
      final prefs = await SharedPreferences.getInstance();
      if (!current()) return;
      final previous = prefs.getString(frogModelPreference);
      if (frogLegacyModelIds.contains(previous)) {
        await prefs.remove(frogModelPreference);
        if (!current()) return;
        selected = null;
        notice = FrogEngineCode.retiredModel.message;
      } else {
        selected = previous;
      }
      if (!current()) return;
      final d = await frogModelChannel.invokeMapMethod<String, dynamic>(
          'info', consentOwner == null ? null : {'owner': consentOwner});
      if (!current()) return;
      if (d == null) {
        notice = 'Локальный движок недоступен на этой платформе.';
        _emit();
        return;
      }
      supported = d['supported'] == true;
      gemmaTermsAccepted = d['gemmaTermsAccepted'] == true;
      low = d['low'] != false;
      freeDisk = d['freeDisk'] as int;
      freeRam = d['freeRam'] as int;
      _dir = Directory(d['directory'] as String);
      complete.removeWhere((id) => !models.any((s) => s.id == id));
      bytes.removeWhere((id, _) => !models.any((s) => s.id == id));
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
      legacyInstalled.clear();
      legacyPartial.clear();
      for (final s in legacy) {
        final f = _f(s), p = _f(s, part: true);
        if (await f.exists()) legacyInstalled[s.id] = await f.length();
        if (await p.exists()) legacyPartial[s.id] = await p.length();
      }
    } catch (_) {
      if (current()) notice = 'Локальный движок недоступен на этой платформе.';
    }
    if (current()) _emit();
  }

  Future<bool> acceptGemmaTerms(
      FrogModelSpec s, String owner, bool Function() current) async {
    if (disposed ||
        !current() ||
        consentOwner != owner ||
        s.id != frogRecommendedModelId ||
        !_isKnown(s) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(s.termsSha)) return false;
    try {
      final ack = await frogModelChannel.invokeMethod<bool>('acceptGemmaTerms',
          {'owner': owner, 'termsSha': s.termsSha, 'accepted': true});
      if (disposed || !current()) return false;
      if (ack != true) {
        notice =
            'Не удалось сохранить согласие с условиями Gemma. Загрузка не начата.';
        _emit();
        return false;
      }
      notice = null;
      await refresh();
      return !disposed && current() && gemmaTermsAccepted;
    } catch (_) {
      if (!disposed && current()) {
        notice =
            'Не удалось сохранить согласие с условиями Gemma. Загрузка не начата.';
        _emit();
      }
      return false;
    }
  }

  Future<void> _selectValue(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(frogModelPreference);
    } else {
      await prefs.setString(frogModelPreference, id);
    }
    selected = id;
    _emit();
  }

  Future<void> select(String? id, {bool Function()? current}) async {
    if (disposed ||
        selected == id ||
        (id == frogRecommendedModelId && !gemmaTermsAccepted) ||
        (id != null &&
            (!complete.contains(id) || !models.any((s) => s.id == id)))) return;
    bool allowed() => !disposed && (current?.call() ?? true);
    try {
      final ok = await FrogEngineOperation.changeModel(() async {
        if (allowed()) await _selectValue(id);
      }, allowed);
      if (!ok && allowed()) {
        notice = 'Не удалось освободить движок. Повтори выбор модели.';
        _emit();
      }
    } catch (_) {
      if (allowed()) {
        notice = 'Не удалось изменить выбранную модель.';
        _emit();
      }
    }
  }

  static bool _secureUri(Uri u) =>
      u.scheme == 'https' &&
      u.userInfo.isEmpty &&
      (!u.hasPort || u.port == 443) &&
      !u.hasFragment;
  static bool allowedGemmaHost(Uri u) =>
      _secureUri(u) &&
      const {
        'registry.ollama.ai',
        'dd20bb891979d25aebc8bec07b2b3bbc.r2.cloudflarestorage.com'
      }.contains(u.host);
  static bool allowedHost(Uri u) =>
      allowedGemmaHost(u) ||
      (_secureUri(u) &&
          (u.host == 'huggingface.co' ||
              u.host.endsWith('.huggingface.co') ||
              u.host.endsWith('.hf.co')));
  static bool room(
    FrogModelSpec s,
    int disk,
    int ram,
    bool low,
    int existing,
  ) =>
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
      if (s.id == frogRecommendedModelId && !gemmaTermsAccepted)
        throw const FormatException(
            'Сначала самостоятельно прими условия использования Gemma.');
      if (!_isKnown(s))
        throw const FormatException(
          'Эта модель не указана в проверенном манифесте.',
        );
      if (!supported || _dir == null)
        throw const FormatException(
          'Нужен поддерживаемый 64-разрядный Android.',
        );
      final f = _f(s), part = _f(s, part: true);
      var n = await part.exists() ? await part.length() : 0;
      if (complete.contains(s.id)) return;
      if (n < 0 || n > s.bytes)
        throw const FormatException(
          'Частичный файл повреждён. Удали его и попробуй снова.',
        );
      if (!room(s, freeDisk, freeRam, low, n))
        throw const FormatException(
          'Сейчас недостаточно свободной памяти или места. Загрузка не начата.',
        );
      if (n < s.bytes) {
        final c = _newClient()
          ..autoUncompress = false
          ..connectionTimeout = const Duration(seconds: 15);
        _client = c;
        var u = s.source;
        HttpClientResponse? response;
        for (int redirects = 0; redirects < 6; redirects++) {
          if (!valid() ||
              !(s.id == frogRecommendedModelId
                  ? allowedGemmaHost(u)
                  : allowedHost(u)))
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
            'Не удалось получить модель с официального источника.',
          );
        if (n > 0 && response.statusCode == 206) {
          final expected = 'bytes ' +
              n.toString() +
              '-' +
              (s.bytes - 1).toString() +
              '/' +
              s.bytes.toString();
          if (response.headers.value('content-range') != expected)
            throw const FormatException(
              'Источник не подтвердил точку продолжения.',
            );
        } else if (response.statusCode == 200) {
          n = 0;
        } else {
          throw FormatException(
            'Источник вернул HTTP ' + response.statusCode.toString() + '.',
          );
        }
        if (response.contentLength >= 0 &&
            response.contentLength != s.bytes - n)
          throw const FormatException('Объём не совпадает с манифестом.');
        sink = part.openWrite(mode: n > 0 ? FileMode.append : FileMode.write);
        var threshold = n + 1048576;
        await for (final block in response.timeout(
          const Duration(seconds: 25),
        )) {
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
          'Вычисленный хеш файла не совпал с доверенным манифестом приложения. Копия удалена.',
        );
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

  Future<void> remove(FrogModelSpec s, {bool Function()? current}) async {
    bool allowed() => !disposed && (current?.call() ?? true);
    if (!allowed() || _dir == null || !_isKnown(s, includeLegacy: true)) return;
    pause();
    final closing = _closing;
    if (closing != null) await closing.future;
    try {
      final ok = await FrogEngineOperation.changeModel(() async {
        if (!allowed()) return;
        if (selected == s.id) await _selectValue(null);
        for (final f in [_f(s), _f(s, part: true)]) {
          if (!allowed()) return;
          if (await f.exists() && allowed()) await f.delete();
        }
        if (allowed()) await refresh();
      }, allowed);
      if (!ok && allowed()) {
        notice = 'Не удалось освободить движок. Файл модели не удалён.';
        _emit();
      }
    } catch (_) {
      if (allowed()) {
        notice = 'Не удалось удалить модель. Попробуй ещё раз.';
        _emit();
      }
    }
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
  late final FrogModelManager manager;
  String? owner;
  bool foreground = true;
  String? probe;
  bool probing = false, changing = false;
  int _probeTicket = 0, _authorizationEpoch = 0;
  FrogEngineOperation? _operation;
  FrogEngineProgress? _progress;
  Timer? _timer;
  bool _polling = false;
  bool get authorized =>
      mounted &&
      foreground &&
      owner != null &&
      readerOwnerForSession(widget.ctrl.session) == owner &&
      !widget.ctrl.isAppLocked &&
      widget.ctrl.signOut == SignOutState.idle &&
      widget.ctrl.settings.frogPresence == FrogPresence.companion;
  @override
  void initState() {
    super.initState();
    owner = readerOwnerForSession(widget.ctrl.session);
    manager = FrogModelManager(consentOwner: owner);
    widget.ctrl.addListener(_secure);
    WidgetsBinding.instance.addObserver(this);
    manager.refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // isCurrentOf is an inherited route dependency, including coverage/pop.
    if (ModalRoute.isCurrentOf(context) == false && probing) _abortProbe();
  }

  void _secure() {
    if (!authorized) {
      _authorizationEpoch++;
      manager.invalidateConsent();
      manager.pause();
      _abortProbe();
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
    _abortProbe();
    manager.dispose();
    super.dispose();
  }

  Future<String> _legalDocument(String path, String expected) async {
    final raw = await rootBundle.load(path);
    final bytes = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
    if (bytes.length > 50000 || sha256.convert(bytes).toString() != expected)
      throw const FormatException();
    return utf8.decode(bytes);
  }

  Future<void> _showLegalText(BuildContext c, String title, String text) async {
    await showDialog<void>(
        context: c,
        builder: (d) => AlertDialog(
                title: Text(title),
                content: SingleChildScrollView(child: SelectableText(text)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(d),
                      child: const Text('Закрыть'))
                ]));
  }

  Future<void> agree(FrogModelSpec s) async {
    if (!authorized ||
        changing ||
        s.id != frogRecommendedModelId ||
        s.termsUrl == null ||
        s.prohibitedUseUrl == null) return;
    final epoch = _authorizationEpoch;
    bool current() => authorized && epoch == _authorizationEpoch;
    late final String termsText, policyText;
    try {
      termsText =
          await _legalDocument('assets/GEMMA-TERMS-2026-04-01.txt', s.termsSha);
      policyText = await _legalDocument(
          'assets/GEMMA-PROHIBITED-USE.txt', s.prohibitedUseSha);
    } catch (_) {
      if (current())
        setState(() => manager.notice =
            'Не удалось проверить документы Google Gemma. Согласие и скачивание недоступны.');
      return;
    }
    if (!current()) return;
    bool checked = false;
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, redraw) => AlertDialog(
                  title: Text(s.name),
                  content: SingleChildScrollView(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(
                            'Размер: ${(s.bytes / 1048576).ceil()} МиБ (${s.bytes} байт).'),
                        const Text('Источник файла:'),
                        SelectableText(s.source.toString()),
                        const SizedBox(height: 8),
                        Text(
                            'Лицензия: ${s.license} · версия условий: ${s.termsVersion}'),
                        const Text('Условия использования Google Gemma:'),
                        SelectableText(s.termsUrl.toString()),
                        TextButton(
                            onPressed: () => _showLegalText(
                                c, 'Условия Google Gemma', termsText),
                            child: const Text('Показать текст условий')),
                        const Text('Запрещённые способы использования:'),
                        SelectableText(s.prohibitedUseUrl.toString()),
                        TextButton(
                            onPressed: () => _showLegalText(
                                c,
                                'Запрещённые способы использования',
                                policyText),
                            child: const Text('Показать полный документ')),
                        const SizedBox(height: 8),
                        const Text(
                            'Если у тебя нет права самостоятельно принять эти условия, не скачивай и не включай модель. Обычная лягушка работает без неё. Не отправляй личные или чужие данные в модель. Данные дневника поставщику не передаются.'),
                        CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: checked,
                            onChanged: (v) => redraw(() => checked = v == true),
                            title: const Text(
                                'Я прочитал(а) оба документа, имею право принять условия и самостоятельно соглашаюсь с ними.')),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Отмена')),
                    FilledButton(
                        onPressed:
                            checked ? () => Navigator.pop(c, true) : null,
                        child: const Text('Подтвердить согласие')),
                  ],
                )));
    if (yes != true || !checked || !current()) return;
    if (!await manager.acceptGemmaTerms(s, owner!, current) || !current())
      return;
    if (!manager.complete.contains(s.id)) await manager.download(s);
  }

  Future<void> agreeRemoveLegacy(FrogModelSpec s) async {
    if (!authorized || changing || !frogLegacyModelIds.contains(s.id)) return;
    final epoch = _authorizationEpoch;
    final count = (manager.legacyInstalled[s.id] ?? 0) +
        (manager.legacyPartial[s.id] ?? 0);
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: Text('Удалить ${s.name}?'),
              content: Text(
                  'Будут удалены только локальные файлы этой старой модели ($count байт). Дневник, книги и настройки не затрагиваются. Это действие нельзя отменить.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Сохранить файлы')),
                FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Удалить файлы'))
              ],
            ));
    if (yes == true && authorized && epoch == _authorizationEpoch)
      await _mutate((current) => manager.remove(s, current: current));
  }

  void _abortProbe({bool visible = false}) {
    _probeTicket++;
    _timer?.cancel();
    _timer = null;
    final op = _operation;
    _operation = null;
    if (op != null) unawaited(op.cancel());
    _progress = null;
    probing = false;
    if (visible && authorized) {
      setState(() => probe = FrogEngineCode.cancelled.message);
    }
  }

  Future<void> _mutate(Future<void> Function(bool Function()) change) async {
    if (!authorized || changing) return;
    final epoch = _authorizationEpoch;
    _abortProbe();
    setState(() {
      changing = true;
      probe = null;
    });
    try {
      await change(() => authorized && epoch == _authorizationEpoch);
    } finally {
      if (mounted) setState(() => changing = false);
    }
  }

  Future<void> _poll(FrogEngineOperation op, int token) async {
    if (_polling || !authorized || !probing || token != _probeTicket) return;
    _polling = true;
    try {
      final p = await op.progress();
      if (authorized && probing && token == _probeTicket && p != null) {
        setState(() => _progress = p);
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> check(FrogModelSpec s) async {
    if (!authorized ||
        probing ||
        changing ||
        !manager.gemmaTermsAccepted ||
        s.id != frogRecommendedModelId) return;
    final token = ++_probeTicket;
    final op = FrogEngineOperation();
    _operation = op;
    setState(() {
      probing = true;
      probe = null;
      _progress = null;
    });
    bool current() => authorized && token == _probeTicket;
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => unawaited(_poll(op, token)),
    );
    try {
      const message = 'Поздоровайся одним коротким предложением.';
      final result = await op.run(owner!, s.id, message, current);
      if (current()) {
        final intent = result.intent();
        final line = intent?.line.trim();
        // A structurally valid but echoed greeting is not a successful check.
        setState(
          () => probe = result.code != FrogEngineCode.ok
              ? result.diagnostic
              : line == null || !FrogEngineResult.nonEcho(message, line)
                  ? FrogEngineCode.invalidOutput.message
                  : '$line\n${result.diagnostic}',
        );
      }
    } finally {
      if (current()) {
        _timer?.cancel();
        _timer = null;
        _operation = null;
        setState(() {
          probing = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Локальные модели')),
        body: !authorized
            ? const Center(child: Text('Экран недоступен'))
            : AnimatedBuilder(
                animation: manager,
                builder: (c, _) => ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text(
                      'Экспериментальная локальная Gemma 3: не готовый разговорный ассистент. Модель может ошибаться. Основные реакции и движения доступны без неё; в модель попадает только текст твоего сообщения, облачного ИИ нет.',
                    ),
                    if (manager.notice != null) Text(manager.notice!),
                    if (!manager.supported)
                      const Text(
                        'Для генерации требуется поддерживаемый 64-разрядный Android.',
                      ),
                    for (final s in manager.models)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name + ' · ' + s.quant,
                                style: Theme.of(c).textTheme.titleMedium,
                              ),
                              Text(
                                (s.bytes / 1048576).ceil().toString() +
                                    ' МиБ загрузки · от ' +
                                    s.ramMiB.toString() +
                                    ' МиБ свободной памяти · ' +
                                    s.license,
                              ),
                              const Text(
                                  'Локальные короткие ответы; качество и скорость зависят от устройства.'),
                              if (manager.active == s.id)
                                LinearProgressIndicator(
                                  value: manager.verifying
                                      ? null
                                      : (manager.bytes[s.id] ?? 0) / s.bytes,
                                ),
                              Wrap(
                                spacing: 4,
                                children: [
                                  if ((!manager.complete.contains(s.id) ||
                                          !manager.gemmaTermsAccepted) &&
                                      manager.active == null)
                                    TextButton(
                                      onPressed: manager.supported
                                          ? () => agree(s)
                                          : null,
                                      child: Text(
                                        !manager.gemmaTermsAccepted &&
                                                manager.complete.contains(s.id)
                                            ? 'Прочитать и принять условия'
                                            : (manager.bytes[s.id] ?? 0) > 0
                                                ? 'Продолжить'
                                                : 'Скачать',
                                      ),
                                    ),
                                  if (manager.active == s.id)
                                    TextButton(
                                      onPressed: manager.pause,
                                      child: const Text('Пауза'),
                                    ),
                                  if (manager.complete.contains(s.id) &&
                                      manager.gemmaTermsAccepted)
                                    TextButton(
                                      onPressed: changing
                                          ? null
                                          : () => _mutate(
                                                (current) => manager.select(
                                                  manager.selected == s.id
                                                      ? null
                                                      : s.id,
                                                  current: current,
                                                ),
                                              ),
                                      child: Text(
                                        manager.selected == s.id
                                            ? 'Выключить'
                                            : 'Использовать',
                                      ),
                                    ),
                                  if (manager.complete.contains(s.id) &&
                                      manager.gemmaTermsAccepted)
                                    TextButton(
                                      onPressed: probing || changing
                                          ? null
                                          : () => check(s),
                                      child: const Text('Проверить ответ'),
                                    ),
                                  if ((manager.bytes[s.id] ?? 0) > 0 ||
                                      manager.active == s.id)
                                    TextButton(
                                      onPressed: changing
                                          ? null
                                          : () => _mutate(
                                                (current) => manager.remove(
                                                  s,
                                                  current: current,
                                                ),
                                              ),
                                      child: const Text('Отменить и удалить'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (manager.legacy.any((s) =>
                        manager.legacyInstalled.containsKey(s.id) ||
                        manager.legacyPartial.containsKey(s.id)))
                      ExpansionTile(
                          title: const Text('Старые файлы Qwen'),
                          subtitle: const Text(
                              'Не используются и не удаляются автоматически'),
                          children: [
                            for (final s in manager.legacy.where((s) =>
                                manager.legacyInstalled.containsKey(s.id) ||
                                manager.legacyPartial.containsKey(s.id)))
                              ListTile(
                                  title: Text(s.name),
                                  subtitle: Text(
                                      'Файл: ${manager.legacyInstalled[s.id] ?? 0} байт · загрузка: ${manager.legacyPartial[s.id] ?? 0} байт'),
                                  trailing: TextButton(
                                      onPressed: changing
                                          ? null
                                          : () => agreeRemoveLegacy(s),
                                      child: const Text('Удалить'))),
                          ]),
                    if (probing) ...[
                      LinearProgressIndicator(
                        value: _progress?.percent == null
                            ? null
                            : _progress!.percent! / 100,
                      ),
                      Text(_progress?.label ?? 'Ожидание запуска…'),
                      TextButton(
                        onPressed: () => _abortProbe(visible: true),
                        child: const Text('Отменить ответ'),
                      ),
                    ],
                    if (probe != null) Text(probe!),
                  ],
                ),
              ),
      );
}

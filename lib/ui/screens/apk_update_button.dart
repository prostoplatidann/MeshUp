import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/services/app_updater_service.dart';

bool validApkUrl(Uri uri, {bool redirect = false}) {
  if (uri.scheme != 'https' || uri.userInfo.isNotEmpty || uri.port != 443)
    return false;
  if (redirect &&
      const {
        'release-assets.githubusercontent.com',
        'objects.githubusercontent.com',
        'github-releases.githubusercontent.com'
      }.contains(uri.host)) return true;
  return uri.host == 'github.com' &&
      uri.path.startsWith(
          '/${AppUpdaterService.publicGitHubRepo}/releases/download/') &&
      uri.path.toLowerCase().endsWith('.apk');
}

class ApkUpdateButton extends StatefulWidget {
  const ApkUpdateButton({super.key, required this.release});
  final GitHubReleaseInfo release;
  @override
  State<ApkUpdateButton> createState() => _ApkUpdateButtonState();
}

class _ApkUpdateButtonState extends State<ApkUpdateButton>
    with WidgetsBindingObserver {
  static const channel = MethodChannel('meshup/apk');
  static const timeout = Duration(seconds: 30);
  HttpClient? client;
  bool downloaded = false;
  bool busy = false, waiting = false, cancel = false;
  String? message;
  int count = 0, total = -1;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    client?.close(force: true);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && waiting && !busy)
      unawaited(start(returned: true));
  }

  Future<void> start({bool returned = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      waiting = false;
      message = null;
      cancel = false;
      count = 0;
      total = -1;
    });
    File? partial;
    try {
      final sha = widget.release.sha256Checksum;
      var url = Uri.parse(widget.release.apkDownloadUrl);
      if (sha == null ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha) ||
          !validApkUrl(url)) {
        throw const FormatException(
            'Нет проверенной ссылки или контрольной суммы APK.');
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/updates/$sha.apk');
      if (!await file.exists()) {
        await file.parent.create(recursive: true);
        if (!mounted) return;
        final http = HttpClient()..connectionTimeout = timeout;
        setState(() {
          client = http;
          message = 'Подключение к GitHub…';
        });
        HttpClientResponse response;
        for (int hop = 0;; hop++) {
          if (hop > 4 || !validApkUrl(url, redirect: hop > 0))
            throw const FormatException('Ссылка загрузки не прошла проверку.');
          final request = await http.getUrl(url).timeout(timeout);
          request.followRedirects = false;
          response = await request.close().timeout(timeout);
          if (!response.isRedirect) break;
          final next = response.headers.value(HttpHeaders.locationHeader);
          if (next == null) throw const FormatException('Нет ссылки на файл.');
          url = url.resolve(next);
          await response.drain<void>().timeout(timeout);
        }
        if (response.statusCode != 200)
          throw const FormatException(
              'GitHub не отдал файл. Повтори попытку позже.');
        const limit = 300 * 1024 * 1024;
        total = response.contentLength;
        if (total > limit) throw const FormatException('APK слишком большой.');
        partial =
            File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.part');
        final sink = partial.openWrite();
        final clock = Stopwatch()..start();
        try {
          await sink.addStream(response.timeout(timeout).map((chunk) {
            count += chunk.length;
            if (count > limit)
              throw const FormatException('APK слишком большой.');
            if (mounted && clock.elapsedMilliseconds >= 100) {
              setState(() {
                message = 'Загрузка обновления';
              });
              clock.reset();
            }
            return chunk;
          }));
        } finally {
          await sink.close();
        }
        if (cancel || !mounted) return;
        if (count == 0 || (total >= 0 && count != total))
          throw const FormatException('Загрузка прервалась.');
        await partial.rename(file.path);
      }
      if (!mounted || cancel) return;
      setState(() {
        client?.close(force: true);
        client = null;
        message = 'Проверяем SHA-256, пакет и подпись…';
      });
      if (!downloaded) {
        await channel.invokeMethod<void>('verify', {'sha': sha});
        downloaded = true;
        message = 'Обновление проверено и готово к установке.';
        return;
      }
      final allowed = await channel.invokeMethod<bool>('permitted');
      if (!mounted) return;
      if (allowed != true) {
        message =
            'Разреши установку приложений из МЭШапа в настройках Android и вернись сюда.';
        if (!returned) {
          waiting = true;
          await channel.invokeMethod<void>('permission');
        }
        return;
      }
      await channel.invokeMethod<void>('install', {'sha': sha});
      message =
          'Подтверди обновление в окне Android. Если отменил, можно запустить установку ещё раз.';
    } on PlatformException catch (e) {
      if (e.code == 'invalid') downloaded = false;
      message = e.message ?? 'Установщик недоступен.';
    } on FormatException catch (e) {
      message = e.message;
    } on FileSystemException {
      message = 'Не удалось сохранить APK. Проверь свободное место.';
    } catch (_) {
      message =
          'Не удалось скачать обновление. Проверь соединение и повтори попытку.';
    } finally {
      client?.close(force: true);
      client = null;
      try {
        await partial?.delete();
      } on FileSystemException {/* Already renamed. */}
      if (mounted)
        setState(() {
          busy = false;
          if (cancel) message = 'Загрузка отменена.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = total > 0 ? (count / total).clamp(0.0, 1.0) : null;
    String mb(int n) => (n / 1048576).toStringAsFixed(1);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (message != null)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child:
                Text(message!, style: Theme.of(context).textTheme.bodyMedium)),
      if (busy) ...[
        LinearProgressIndicator(
            value: client == null ? null : progress,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8)),
        if (client != null)
          Row(children: [
            Expanded(
                child: Text(progress == null
                    ? '${mb(count)} МБ'
                    : '${(progress * 100).floor()}% · ${mb(count)} из ${mb(total)} МБ')),
            IconButton(
                tooltip: 'Отменить загрузку',
                icon: const Icon(Icons.close),
                onPressed: () {
                  cancel = true;
                  client?.close(force: true);
                }),
          ]),
      ] else
        FilledButton.icon(
            onPressed: start,
            icon: const Icon(Icons.system_update_rounded),
            label: Text(downloaded
                ? 'Установить обновление'
                : 'Скачать ${widget.release.version}')),
    ]);
  }
}

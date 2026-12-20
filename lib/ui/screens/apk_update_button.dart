import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/services/apk_download.dart';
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
    try {
      final sha = widget.release.sha256Checksum;
      final url = Uri.parse(widget.release.apkDownloadUrl);
      if (sha == null ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha) ||
          !validApkUrl(url)) {
        throw const FormatException(
            'Нет проверенной ссылки или контрольной суммы APK.');
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/updates/$sha.apk');
      if (!await file.exists()) {
        if (!mounted) return;
        final http = HttpClient()
          ..connectionTimeout = apkDownloadTimeout
          ..autoUncompress = false;
        setState(() {
          client = http;
          message = 'Подключение к GitHub…';
        });
        final clock = Stopwatch()..start();
        await downloadApk(
          file,
          request: (offset) => _requestApk(http, url, offset),
          onProgress: (received, size) {
            final firstUpdate = total == -1 && count == 0;
            count = received;
            total = size;
            if (mounted && (firstUpdate || clock.elapsedMilliseconds >= 100)) {
              setState(() {
                message = 'Загрузка обновления';
              });
              clock.reset();
            }
          },
        );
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
          'Не удалось скачать обновление. Проверь соединение и повтори попытку, чтобы продолжить.';
    } finally {
      client?.close(force: true);
      client = null;
      if (mounted)
        setState(() {
          busy = false;
          if (cancel) message = 'Загрузка остановлена. Её можно продолжить.';
        });
    }
  }

  Future<HttpClientResponse> _requestApk(
    HttpClient http,
    Uri url,
    int offset,
  ) async {
    for (var hop = 0; hop <= 4; hop++) {
      if (!validApkUrl(url, redirect: hop > 0)) break;
      final request = await http.getUrl(url).timeout(apkDownloadTimeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      if (offset > 0)
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
      final response = await request.close().timeout(apkDownloadTimeout);
      if (!response.isRedirect) return response;
      final next = response.headers.value(HttpHeaders.locationHeader);
      if (next == null) throw const FormatException('Нет ссылки на файл.');
      url = url.resolve(next);
      await response.drain<void>().timeout(apkDownloadTimeout);
    }
    throw const FormatException('Ссылка загрузки не прошла проверку.');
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

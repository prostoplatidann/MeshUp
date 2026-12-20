import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/apk_delta.dart';
import '../../core/services/apk_download.dart';
import '../../core/services/app_updater_service.dart';

bool validApkUrl(Uri uri, {bool redirect = false}) =>
    _validUpdateUrl(uri, redirect: redirect);

bool _validUpdateUrl(Uri uri, {bool redirect = false, String? patchName}) {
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
      (patchName == null
          ? uri.path.toLowerCase().endsWith('.apk')
          : uri.pathSegments.isNotEmpty && uri.pathSegments.last == patchName);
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
  String _transport = 'other';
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
      if (!await file.exists() && mounted && !await _tryDelta(file, sha)) {
        if (!mounted || cancel) return;
        await _download(file, url, expectedBytes: widget.release.apkBytes);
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

  Future<bool> _tryDelta(File apk, String sha) async {
    final release = widget.release;
    final apkBytes = release.apkBytes;
    if (release.deltaAssets.isEmpty || apkBytes == null) return false;
    try {
      final info = await channel.invokeMapMethod<String, Object?>('deltaInfo');
      final freeBytes = info?['freeBytes'];
      final baseSha = info?['sha'];
      if (freeBytes is! int || baseSha is! String || !mounted || cancel)
        return false;
      final transport = info?['transport'];
      if (transport is String &&
          const {'wifi', 'cellular', 'ethernet'}.contains(transport)) {
        _transport = transport;
      }

      final candidates = release.deltaAssets
          .where((patch) =>
              patch.baseSha == baseSha &&
              patch.targetSha == sha &&
              _validUpdateUrl(patch.url,
                  patchName: patch.url.pathSegments.last))
          .toList()
        ..sort((a, b) => a.bytes.compareTo(b.bytes));
      if (candidates.isEmpty) return false;
      final patch = candidates.first;
      final patchFile = File('${apk.parent.path}/${patch.sha}.patch.gz');
      final link = info?['networkKbps'];
      final defaultRate = link is int && link > 0
          ? math.min(link * 125.0, 12500000.0)
          : 12500000.0;
      final rate = await _recentRate() ?? defaultRate;
      final observed = info?['applyMs'];
      if (!preferApkDelta(
        apkBytes: apkBytes,
        apkCached: await _partialBytes(apk, apkBytes),
        patchBytes: patch.bytes,
        patchCached: await patchFile.exists()
            ? patch.bytes
            : await _partialBytes(patchFile, patch.bytes),
        freeBytes: freeBytes,
        lowMemory: info?['lowMemory'] != false,
        bytesPerSecond: rate,
        applyMs: observed is int && observed > 0 ? observed : 2000,
      )) return false;
      if (!mounted || cancel) return false;
      await _download(patchFile, patch.url,
          expectedBytes: patch.bytes, patchName: patch.url.pathSegments.last);
      if (!mounted || cancel) return false;
      setState(() => message = 'Собираем обновление из изменений…');
      try {
        return await channel.invokeMethod<bool>('applyDelta', {
              'oldSha': patch.baseSha,
              'sha': sha,
              'size': apkBytes,
              'patchSha': patch.sha,
              'patchSize': patch.bytes,
            }) ==
            true;
      } finally {
        try {
          await patchFile.delete();
        } on FileSystemException {
          // The native updater may have already removed the patch.
        }
      }
    } catch (_) {
      // The full APK is available when a patch cannot be used.
      return false;
    }
  }

  Future<int> _partialBytes(File target, int expectedBytes) async {
    final partial = File('${target.path}.part');
    final bytes = await partial.exists() ? await partial.length() : 0;
    return bytes < expectedBytes ? bytes : 0;
  }

  Future<double?> _recentRate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sample = prefs.getString('apkDownloadRate.$_transport') ??
          prefs.getString('apkDownloadRate.other');
      final values = sample?.split(':');
      if (values == null || values.length != 2) return null;
      final time = int.tryParse(values[0]);
      final rate = double.tryParse(values[1]);
      if (time == null || rate == null || !rate.isFinite || rate <= 0)
        return null;
      final age =
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(time));
      return age.isNegative || age > const Duration(hours: 24) ? null : rate;
    } catch (_) {
      return null;
    }
  }

  Future<void> _download(
    File file,
    Uri url, {
    int? expectedBytes,
    String? patchName,
  }) async {
    if (await file.exists() || !mounted || cancel) return;
    final http = HttpClient()
      ..connectionTimeout = apkDownloadTimeout
      ..autoUncompress = false;
    setState(() {
      count = 0;
      total = -1;
      client = http;
      message = 'Подключение к GitHub…';
    });
    final displayClock = Stopwatch()..start();
    final transferClock = Stopwatch();
    int? initialBytes;
    try {
      await downloadApk(
        file,
        expectedBytes: expectedBytes,
        request: (offset) => _requestApk(http, url, offset, patchName),
        onProgress: (received, size) {
          final firstUpdate = initialBytes == null;
          if (firstUpdate) {
            initialBytes = received;
            transferClock.start();
          }
          count = received;
          total = size;
          if (mounted &&
              (firstUpdate || displayClock.elapsedMilliseconds >= 100)) {
            setState(() {
              message = patchName == null
                  ? 'Загрузка обновления'
                  : 'Загружаем изменения';
            });
            displayClock.reset();
          }
        },
      );
      transferClock.stop();
      final receivedBytes = count - (initialBytes ?? count);
      final milliseconds = transferClock.elapsedMilliseconds;
      if (receivedBytes >= 1024 * 1024 && milliseconds >= 250) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final rate = receivedBytes * 1000 / milliseconds;
          final time = DateTime.now().millisecondsSinceEpoch;
          await prefs.setString('apkDownloadRate.$_transport', '$time:$rate');
        } catch (_) {
          // Download success does not depend on saving a speed sample.
        }
      }
    } finally {
      http.close(force: true);
      if (mounted) setState(() => client = null);
    }
  }

  Future<HttpClientResponse> _requestApk(
    HttpClient http,
    Uri url,
    int offset,
    String? patchName,
  ) async {
    for (var hop = 0; hop <= 4; hop++) {
      if (!_validUpdateUrl(url, redirect: hop > 0, patchName: patchName)) break;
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

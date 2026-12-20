import 'dart:io';

const apkDownloadTimeout = Duration(seconds: 30);
const _maxApkBytes = 300 * 1024 * 1024;
final _activeDownloads = <String>{};

/// Saves the received prefix under the target APK's checksum-based name.
/// The caller verifies the completed APK before offering installation.
Future<void> downloadApk(
  File target, {
  required Future<HttpClientResponse> Function(int offset) request,
  required void Function(int received, int total) onProgress,
  int? expectedBytes,
}) async {
  if (!_activeDownloads.add(target.path)) {
    throw const FormatException('Загрузка этого обновления уже идёт.');
  }
  try {
    if (await target.exists()) return;
    await target.parent.create(recursive: true);
    final partial = File('${target.path}.part');
    var offset = await partial.exists() ? await partial.length() : 0;
    final limit = expectedBytes ?? _maxApkBytes;
    if (limit <= 0 || limit > _maxApkBytes) {
      throw const FormatException('Файл обновления слишком большой.');
    }
    if (offset >= limit) offset = 0;
    var response = await request(offset);
    if (offset > 0 &&
        response.statusCode == HttpStatus.requestedRangeNotSatisfiable) {
      await response.drain<void>().timeout(apkDownloadTimeout);
      offset = 0;
      response = await request(offset);
    }

    var total = response.contentLength;
    switch (response.statusCode) {
      case HttpStatus.ok:
        // A server can ignore Range and send the complete APK.
        offset = 0;
        break;
      case HttpStatus.partialContent:
        final contentRange =
            response.headers.value(HttpHeaders.contentRangeHeader);
        final match =
            RegExp(r'^bytes (\d+)-(\d+)/(\d+)$').firstMatch(contentRange ?? '');
        final start = int.tryParse(match?.group(1) ?? '');
        final end = int.tryParse(match?.group(2) ?? '');
        final size = int.tryParse(match?.group(3) ?? '');
        if (offset == 0 ||
            start != offset ||
            size == null ||
            end != size - 1 ||
            size <= offset ||
            (total >= 0 && total != size - offset)) {
          if (offset > 0) await partial.delete();
          throw const FormatException(
              'GitHub вернул неверный диапазон APK. Повтори загрузку.');
        }
        total = size;
        break;
      default:
        throw const FormatException(
            'GitHub не отдал файл. Повтори попытку позже.');
    }

    final encoding = response.headers.value(HttpHeaders.contentEncodingHeader);
    if (encoding != null && encoding.toLowerCase() != 'identity') {
      throw const FormatException('GitHub вернул APK в неожиданном формате.');
    }
    if (expectedBytes != null && total >= 0 && total != expectedBytes) {
      throw const FormatException(
          'Размер файла отличается от указанного в релизе.');
    }
    if (total > limit) {
      throw const FormatException('APK слишком большой.');
    }

    if (total < 0 && expectedBytes != null) total = expectedBytes;
    var received = offset;
    onProgress(received, total);
    final output = await partial.open(
        mode: offset == 0 ? FileMode.write : FileMode.append);
    try {
      await for (final chunk in response.timeout(apkDownloadTimeout)) {
        final next = received + chunk.length;
        if (next > limit || (total >= 0 && next > total)) {
          throw const FormatException('APK больше заявленного размера.');
        }
        await output.writeFrom(chunk);
        received = next;
        onProgress(received, total);
      }
    } finally {
      await output.close();
    }
    if (received == 0 || (total >= 0 && received != total)) {
      throw const FormatException(
          'Загрузка прервалась. Повтори попытку, чтобы продолжить.');
    }
    await partial.rename(target.path);
  } finally {
    _activeDownloads.remove(target.path);
  }
}

import 'package:flutter/services.dart';

class SaveDownloadResult {
  final bool saved;
  final bool opened;
  final String displayPath;
  final String? localPath;

  const SaveDownloadResult({
    required this.saved,
    required this.opened,
    required this.displayPath,
    this.localPath,
  });
}

class NativeBridge {
  static const MethodChannel _channel = MethodChannel('ru.meshup/native');

  /// Persists serialized session inside hardware-backed Android Keystore (AES-256-GCM).
  /// Returns `true` when encrypted storage succeeded on Android.
  static Future<bool> saveSecureSession(String payload) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'saveSecureSession',
        {'payload': payload},
      );
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Loads and decrypts session from Android Keystore AES-256-GCM vault.
  static Future<String?> loadSecureSession() async {
    try {
      return await _channel.invokeMethod<String>('loadSecureSession');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Immediately wipes encrypted session from Android Keystore vault.
  static Future<void> deleteSecureSession() async {
    try {
      await _channel.invokeMethod<bool>('deleteSecureSession');
    } catch (_) {}
  }

  /// Enables or disables Android `FLAG_SECURE` (blocks screenshots & recents preview).
  static Future<void> setSecureScreen(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>(
        'setSecureScreen',
        {'enabled': enabled},
      );
    } catch (_) {}
  }

  static Future<Map<String, String>> getAndroidCookies([List<String>? urls]) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'getCookies',
        urls != null ? {'urls': urls} : null,
      );
      if (raw == null) return const {};
      final out = <String, String>{};
      raw.forEach((k, v) {
        if (k != null && v != null) {
          out[k.toString()] = v.toString();
        }
      });
      return out;
    } on PlatformException {
      return const {};
    } on MissingPluginException {
      return const {};
    }
  }

  static Future<void> syncSessionCookies({
    required String token,
    String cookieHeader = '',
  }) async {
    if (token.isEmpty && cookieHeader.isEmpty) return;
    try {
      await _channel.invokeMethod('setCookies', {
        'token': token,
        'cookieHeader': cookieHeader,
      });
    } catch (_) {}
  }

  static Future<void> clearAndroidCookies() async {
    try {
      await _channel.invokeMethod('clearCookies');
    } catch (_) {}
  }

  static Future<SaveDownloadResult?> saveToDownloads({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    bool openAfter = true,
  }) async {
    try {
      final res = await _channel.invokeMethod<Map<Object?, Object?>>('saveDownload', {
        'bytes': bytes,
        'fileName': fileName,
        'mimeType': mimeType,
        'openAfter': openAfter,
      });
      if (res == null) return null;
      return SaveDownloadResult(
        saved: true,
        opened: res['opened'] == true,
        displayPath: res['displayPath']?.toString() ?? fileName,
        localPath: res['localPath']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  static String inferMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    if (lower.endsWith('.doc')) return 'application/msword';
    if (lower.endsWith('.xlsx')) {
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    }
    if (lower.endsWith('.xls')) return 'application/vnd.ms-excel';
    if (lower.endsWith('.pptx')) {
      return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    }
    if (lower.endsWith('.ppt')) return 'application/vnd.ms-powerpoint';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.zip')) return 'application/zip';
    if (lower.endsWith('.txt')) return 'text/plain';
    return 'application/octet-stream';
  }
}

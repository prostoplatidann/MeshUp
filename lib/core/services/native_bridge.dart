import 'dart:io' show Platform;
import 'package:flutter/services.dart';

class SaveDownloadResult {
  final bool saved;
  final bool opened;
  final bool shared;
  final String displayPath;
  final String? localPath;

  const SaveDownloadResult({
    required this.saved,
    required this.opened,
    this.shared = false,
    required this.displayPath,
    this.localPath,
  });
}

class PickedTextFile {
  final String name;
  final String content;

  const PickedTextFile({required this.name, required this.content});
}

class PinVerifyResult {
  final bool ok;
  final int failedAttempts;
  final int lockoutSec;

  const PinVerifyResult({
    required this.ok,
    this.failedAttempts = 0,
    this.lockoutSec = 0,
  });
}

class ScheduledNotifPayload {
  final int id;
  final int triggerAtMs;
  final String title;
  final String body;

  const ScheduledNotifPayload({
    required this.id,
    required this.triggerAtMs,
    required this.title,
    required this.body,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'triggerAtMs': triggerAtMs,
        'title': title,
        'body': body,
      };
}

class NativeBridge {
  static const MethodChannel _channel = MethodChannel('ru.meshup/native');

  // ---------------- SESSION KEYSTORE VAULT ----------------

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

  static Future<String?> loadSecureSession() async {
    try {
      return await _channel.invokeMethod<String>('loadSecureSession');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Do not tell the UI a protected entry was erased unless Android confirmed
  /// it. Test hosts and other platforms have no Android vault or WebView jar.
  static Future<void> _erase(String method, String error) async {
    try {
      if (await _channel.invokeMethod<bool>(method) != true) {
        throw StateError(error);
      }
    } on MissingPluginException {
      if (Platform.isAndroid) rethrow;
    }
  }

  static Future<void> deleteSecureSession() =>
      _erase('deleteSecureSession', 'Не удалось удалить защищённую сессию');

  static Future<void> eraseAccountNotifications() =>
      _erase('eraseAccountNotifications', 'Не удалось удалить напоминания');

  static Future<void> setSecureScreen(bool enabled) async {
    try {
      await _channel.invokeMethod<bool>(
        'setSecureScreen',
        {'enabled': enabled},
      );
    } catch (_) {}
  }

  // ---------------- SECURE APP PIN & ANDROID BIOMETRICS ----------------

  static Future<int> pinLength() async {
    try { return (await _channel.invokeMethod<int>('pinLength') ?? 4).clamp(4,8); } catch (_) { return 4; }
  }
  static Future<String?> loadDiaryCache() => _channel.invokeMethod<String>('loadDiaryCache');
  static Future<bool> saveDiaryCache(String raw) async =>
      await _channel.invokeMethod<bool>('saveDiaryCache', {'payload':raw}) == true;
  static Future<void> clearDiaryCache() =>
      _erase('clearDiaryCache', 'Не удалось удалить снимок дневника');

  static Future<bool> hasAppPin() async {
    try {
      // An unknown state must not remove an existing lock from a live session.
      return await _channel.invokeMethod<bool>('hasAppPin') != false;
    } on MissingPluginException {
      return Platform.isAndroid;
    } on PlatformException {
      return true;
    }
  }

  static Future<int> getPinLockoutSec() async {
    try {
      final sec = await _channel.invokeMethod<int>('getPinLockoutSec');
      return sec ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Stores a one-way PBKDF2-HMAC-SHA256 (210,000 iter, 256-bit salt) PIN verifier
  /// encrypted under a dedicated Android Keystore AES-256-GCM hardware key.
  static Future<bool> setAppPin(String pin) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setAppPin',
        {'pin': pin},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<PinVerifyResult> verifyAppPin(String pin) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'verifyAppPin',
        {'pin': pin},
      );
      if (raw == null) return const PinVerifyResult(ok: false);
      return PinVerifyResult(
        ok: raw['ok'] == true,
        failedAttempts: (raw['failedAttempts'] as num?)?.toInt() ?? 0,
        lockoutSec: (raw['lockoutSec'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const PinVerifyResult(ok: false);
    }
  }

  static Future<void> clearAppPin() =>
      _erase('clearAppPin', 'Не удалось удалить код-пароль');

  static Future<bool> isBiometricAvailable() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isBiometricAvailable');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticateBiometric({
    String title = 'Вход в МЭШап',
    String subtitle = 'Приложите палец к сканеру отпечатков',
    String negativeText = 'Ввести ПИН-код',
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('authenticateBiometric', {
        'title': title,
        'subtitle': subtitle,
        'negativeText': negativeText,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  // ---------------- LOCAL EVENT NOTIFICATIONS ----------------

  static Future<bool> areNotificationsEnabled() async {
    try {
      final ok = await _channel.invokeMethod<bool>('areNotificationsEnabled');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      final ok =
          await _channel.invokeMethod<bool>('requestNotificationPermission');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> watchDocumentScreenshots(bool visible) async {
    try {
      await _channel.invokeMethod<void>('watchDocumentScreenshots', visible);
    } on MissingPluginException {
      // The callback is provided by Android only.
    }
  }

  static Future<void> setLockScreenNotificationText(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setLockScreenNotificationText', enabled);
    } on MissingPluginException {
      // Android owns the native notification visibility.
    }
  }

  static Future<void> scheduleNotifications(
    List<ScheduledNotifPayload> items,
  ) async {
    try {
      await _channel.invokeMethod<bool>('scheduleNotifications', {
        'items': items.map((e) => e.toMap()).toList(),
      });
    } catch (_) {}
  }

  static Future<void> cancelAllNotifications() async {
    try {
      await _channel.invokeMethod<bool>('cancelAllNotifications');
    } catch (_) {}
  }

  static Future<bool> showTestNotification({
    String title = 'МЭШап · Напоминания',
    String body = 'Уведомления о ваших событиях работают исправно!',
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('showTestNotification', {
        'title': title,
        'body': body,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  // ---------------- MESH COOKIES & DOWNLOADS ----------------

  static Future<Map<String, String>> getAndroidCookies([
    List<String>? urls,
  ]) async {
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

  static Future<void> clearAndroidCookies() =>
      _erase('clearCookies', 'Не удалось очистить данные авторизации');

  static Future<SaveDownloadResult?> saveToDownloads({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    bool openAfter = true,
    bool shareAfter = false,
    String subDir = '',
  }) async {
    try {
      final res =
          await _channel.invokeMethod<Map<Object?, Object?>>('saveDownload', {
        'bytes': bytes,
        'fileName': fileName,
        'mimeType': mimeType,
        'openAfter': openAfter,
        'shareAfter': shareAfter,
        if (subDir.isNotEmpty) 'subDir': subDir,
      });
      if (res == null) return null;
      return SaveDownloadResult(
        saved: true,
        opened: res['opened'] == true,
        shared: res['shared'] == true,
        displayPath: res['displayPath']?.toString() ?? fileName,
        localPath: (res['uri'] ?? res['localPath'])?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<bool> savePrivatePin(String id, Uint8List bytes) async =>
      await _channel.invokeMethod<bool>('savePrivatePin', {'id': id, 'bytes': bytes}) == true;

  static Future<bool> openPrivatePin(String id, String mime) async =>
      await _channel.invokeMethod<bool>('openPrivatePin', {'id': id, 'mime': mime}) == true;

  static Future<void> removePrivatePin(String id) async {
    try {
      if (await _channel.invokeMethod<bool>('removePrivatePin', {'id': id}) != true) {
        throw StateError('Не удалось удалить закрытую копию');
      }
    } on MissingPluginException {
      if (Platform.isAndroid) rethrow;
    }
  }

  static Future<void> clearPrivatePins() =>
      _erase('clearPrivatePins', 'Не удалось очистить закреплённые файлы');

  static Future<void> stopWatchSharing() async {
    try { await _channel.invokeMethod<bool>('watchStopSharing'); }
    on MissingPluginException { /* No Android watch bridge. */ }
    on PlatformException { /* Native session erase also revokes the grant. */ }
  }

  /// Opens a previously saved MediaStore file URI offline if it still exists.
  static Future<bool> openSavedFile({
    required String uri,
    required String mimeType,
  }) async {
    if (uri.trim().isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openSavedFile', {
        'uri': uri,
        'mimeType': mimeType,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Opens the Android system document picker to read a UTF-8 JSON/text file.

  static Future<PickedTextFile?> pickTextFile() async {
    try {
      final raw =
          await _channel.invokeMethod<Map<Object?, Object?>>('pickTextFile');
      if (raw == null) return null;
      final content = raw['content']?.toString();
      if (content == null) return null;
      return PickedTextFile(
        name: raw['name']?.toString() ?? 'settings.json',
        content: content,
      );
    } on PlatformException catch (e) {
      throw Exception(e.message ?? 'Не удалось прочитать выбранный файл');
    } on MissingPluginException {
      return null;
    }
  }

  // ---------------- WATCH SYNC (XIAOMI WEARABLE INTERCONNECT) ----------------

  static Map<String, dynamic> _stringKeyMap(Map<Object?, Object?>? raw) {
    if (raw == null) return <String, dynamic>{};
    final out = <String, dynamic>{};
    raw.forEach((k, v) {
      if (k != null) out[k.toString()] = v;
    });
    return out;
  }

  /// Saves the schedule payload in the Android bridge so it can answer the
  /// watch's `need_schedule` request even without the UI being open.
  static Future<Map<String, dynamic>> cacheWatchSchedule(String payload, String owner) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'watchCacheSchedule',
        {'payload': payload, 'owner': owner},
      );
      return _stringKeyMap(raw);
    } on MissingPluginException {
      return {
        'ok': false,
        'message': 'Синхронизация с браслетом доступна только на Android',
      };
    } on PlatformException catch (e) {
      return {
        'ok': false,
        'message': e.message ?? 'Не удалось сохранить расписание для браслета',
      };
    } catch (_) {
      return {
        'ok': false,
        'message': 'Не удалось сохранить расписание для браслета',
      };
    }
  }

  /// Sends [payload] to the watch via Xiaomi Wearable interconnect. Waits for
  /// the native bridge's connect/send attempt (bounded by its own timeout).
  static Future<Map<String, dynamic>> sendWatchSchedule(String payload, String owner, String node) async {
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>(
            'watchSendSchedule',
            {'payload': payload, 'owner': owner, 'node': node},
          )
          .timeout(const Duration(seconds: 15));
      return _stringKeyMap(raw);
    } on MissingPluginException {
      return {
        'ok': false,
        'message': 'Синхронизация с браслетом доступна только на Android',
      };
    } on PlatformException catch (e) {
      return {
        'ok': false,
        'message': e.message ?? 'Не удалось отправить расписание на браслет',
      };
    } catch (_) {
      return {
        'ok': false,
        'message': 'Браслет не ответил. Проверьте подключение в Mi Fitness.',
      };
    }
  }

  static Future<Map<String, dynamic>> watchSyncStatus() async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'watchSyncStatus',
      );
      return _stringKeyMap(raw);
    } on MissingPluginException {
      return {
        'ok': false,
        'available': false,
        'message': 'Синхронизация с браслетом доступна только на Android',
      };
    } on PlatformException catch (e) {
      return {
        'ok': false,
        'available': false,
        'message': e.message ?? 'Не удалось получить статус синхронизации',
      };
    } catch (_) {
      return {
        'ok': false,
        'available': false,
        'message': 'Не удалось получить статус синхронизации',
      };
    }
  }

  static String inferMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.json')) return 'application/json';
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

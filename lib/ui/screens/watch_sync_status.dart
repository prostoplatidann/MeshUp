/// Типизированное состояние синхронизации с браслетом (Xiaomi Band 10).
///
/// Читает плоскую map, которую отдаёт Android-мост по MethodChannel
/// (`NativeBridge.watchSyncStatus`, канал `ru.meshup/native`). Набор полей —
/// это контракт `android_overlay/WatchSyncBridge.kt#status()`, здесь мы его
/// только интерпретируем для UI, не меняя.
///
/// Чистая Dart-логика без Flutter: покрыта юнит-тестами
/// (`test/watch_sync_status_test.dart`).
library;

enum WatchSyncOverall {
  /// Всё готово: канал связи открыт и данные на телефоне есть.
  ready,

  /// Служба Xiaomi Wearable недоступна (нет Mi Fitness / не Android).
  serviceUnavailable,

  /// Мост жив, но браслет не найден / ещё не подключался.
  deviceMissing,

  /// Браслет найден, но доступ к устройству не подтверждён.
  permissionPending,

  /// Есть браслет, но канал приёма сообщений ещё не открыт.
  listenerPending,

  /// Связь в порядке, но данные расписания ещё не подготовлены.
  noData,
}

/// Интерпретация статуса моста для экрана «Браслет МЭШап».
class WatchSyncStatus {
  final bool ok;
  final String? okMessage;

  final bool available;
  final bool connected;
  final bool listenerRegistered;
  final bool permissionGranted;
  final bool hasPayload;

  final int payloadBytes;
  final int payloadUpdatedAtMs;
  final int lastSentAtMs;
  final int lastAckAtMs;

  final String lastResult;
  final String lastError;
  final String device;

  const WatchSyncStatus({
    this.ok = true,
    this.okMessage,
    this.available = false,
    this.connected = false,
    this.listenerRegistered = false,
    this.permissionGranted = false,
    this.hasPayload = false,
    this.payloadBytes = 0,
    this.payloadUpdatedAtMs = 0,
    this.lastSentAtMs = 0,
    this.lastAckAtMs = 0,
    this.lastResult = '',
    this.lastError = '',
    this.device = '',
  });

  /// Читает сырую map моста; неизвестные/пропущенные поля приравниваются к
  /// «выключено/пусто» (как в `_stringKeyMap` в NativeBridge).
  factory WatchSyncStatus.fromMap(Map<String, dynamic> raw) {
    bool b(String key) => raw[key] == true;
    int i(String key) => (raw[key] is num)
        ? (raw[key] as num).toInt()
        : (int.tryParse('${raw[key] ?? ''}') ?? 0);
    return WatchSyncStatus(
      ok: b('ok'),
      okMessage: (raw['message'] as String?)?.trim(),
      available: b('available'),
      connected: b('connected'),
      listenerRegistered: b('listenerRegistered'),
      permissionGranted: b('permissionGranted'),
      hasPayload: b('hasPayload'),
      payloadBytes: i('payloadBytes'),
      payloadUpdatedAtMs: i('payloadUpdatedAt'),
      lastSentAtMs: i('lastSentAt'),
      lastAckAtMs: i('lastAckAt'),
      lastResult: '${raw['lastResult'] ?? ''}'.trim(),
      lastError: '${raw['lastError'] ?? ''}'.trim(),
      device: '${raw['device'] ?? ''}'.trim(),
    );
  }

  /// Обобщённое состояние — один итог вместо набора низкоуровневых флагов.
  WatchSyncOverall get overall {
    if (!ok) return WatchSyncOverall.serviceUnavailable;
    if (!available) return WatchSyncOverall.serviceUnavailable;
    if (!connected) return WatchSyncOverall.deviceMissing;
    if (!permissionGranted) return WatchSyncOverall.permissionPending;
    if (!listenerRegistered) return WatchSyncOverall.listenerPending;
    if (!hasPayload) return WatchSyncOverall.noData;
    return WatchSyncOverall.ready;
  }

  /// Короткий заголовок для шапки состояния.
  String get title => switch (overall) {
        WatchSyncOverall.ready => 'Всё готово',
        WatchSyncOverall.serviceUnavailable =>
          okMessage != null && okMessage!.isNotEmpty
              ? okMessage!
              : 'Служба Xiaomi Wearable недоступна',
        WatchSyncOverall.deviceMissing => 'Браслет не найден',
        WatchSyncOverall.permissionPending => 'Нужно подтвердить доступ',
        WatchSyncOverall.listenerPending => 'Канал связи настраивается',
        WatchSyncOverall.noData =>
          'Данные для браслета ещё не готовы',
      };

  /// Понятная подсказка «что это значит / что делать».
  String get detail => switch (overall) {
        WatchSyncOverall.ready =>
          'Телефон и браслет связаны. Откройте «МЭШап Браслет» на Band 10 — '
              'он сам запросит свежее расписание.',
        WatchSyncOverall.serviceUnavailable =>
          'На телефоне должен быть установлен Mi Fitness; синхронизация живёт '
              'только на Android.',
        WatchSyncOverall.deviceMissing =>
          'Проверьте Bluetooth и подключение Band 10 в Mi Fitness. '
              'Если браслет уже подключён, Mi Fitness может не предоставлять '
              'сторонним приложениям доступ к этой модели.',
        WatchSyncOverall.permissionPending =>
          'Когда Mi Fitness покажет запрос доступа к устройству — разрешите, '
              'затем обновите статус или отправьте расписание ещё раз.',
        WatchSyncOverall.listenerPending =>
          'Браслет найден, но канал приёма сообщений ещё не открыт — '
              'обновите статус или нажмите «Отправить».',
        WatchSyncOverall.noData =>
          'Расписание подтянется автоматически после входа и обновления '
              'данных, либо нажмите «Отправить расписание на браслет».',
      };

  bool get hasBridgeError => !ok || !available;

  String get lastResultLabel => switch (lastResult) {
        'sent' => 'отправлено',
        'ack' => 'браслет подтвердил приём',
        'cached' => 'сохранено на телефоне',
        'error' => 'ошибка',
        _ => '',
      };

  @override
  String toString() =>
      'WatchSyncStatus(ok=$ok, available=$available, connected=$connected, '
      'permission=$permissionGranted, listener=$listenerRegistered, '
      'payload=$hasPayload, overall=${overall.name})';
}

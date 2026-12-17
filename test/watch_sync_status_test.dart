import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/ui/screens/watch_sync_status.dart';

void main() {
  group('WatchSyncStatus.fromMap', () {
    Map<String, dynamic> base() => {
          'ok': true,
          'available': true,
          'connected': true,
          'listenerRegistered': true,
          'permissionGranted': true,
          'hasPayload': true,
          'payloadBytes': 1234,
          'payloadUpdatedAt': 1700000000000,
          'lastSentAt': 1700000001000,
          'lastAckAt': 1700000002000,
          'lastResult': 'ack',
          'lastError': '',
          'device': 'Band 10',
        };

    test('interprets an all-green map as ready', () {
      final s = WatchSyncStatus.fromMap(base());
      expect(s.ok, isTrue);
      expect(s.available, isTrue);
      expect(s.connected, isTrue);
      expect(s.permissionGranted, isTrue);
      expect(s.listenerRegistered, isTrue);
      expect(s.hasPayload, isTrue);
      expect(s.device, 'Band 10');
      expect(s.payloadBytes, 1234);
      expect(s.overall, WatchSyncOverall.ready);
      expect(s.title, 'Всё готово');
      expect(s.hasBridgeError, isFalse);
    });

    test('empty map (no bridge) -> service unavailable', () {
      final s = WatchSyncStatus.fromMap(const {});
      expect(s.ok, isFalse);
      expect(s.available, isFalse);
      expect(s.overall, WatchSyncOverall.serviceUnavailable);
      expect(s.hasBridgeError, isTrue);
    });

    test('ok=false + message keeps the bridge message as title', () {
      final s = WatchSyncStatus.fromMap({
        'ok': false,
        'available': false,
        'message': 'Синхронизация с браслетом доступна только на Android',
      });
      expect(s.overall, WatchSyncOverall.serviceUnavailable);
      expect(s.title, 'Синхронизация с браслетом доступна только на Android');
      expect(s.hasBridgeError, isTrue);
    });

    test('available but no node -> device missing (браслет не найден)', () {
      final m = base();
      m['connected'] = false;
      final s = WatchSyncStatus.fromMap(m);
      expect(s.overall, WatchSyncOverall.deviceMissing);
      expect(s.title, 'Браслет не найден');
    });

    test('connected but permission not granted -> permission pending', () {
      final m = base();
      m['permissionGranted'] = false;
      final s = WatchSyncStatus.fromMap(m);
      expect(s.overall, WatchSyncOverall.permissionPending);
      expect(s.title, 'Нужно подтвердить доступ');
    });

    test('connected+permission but no listener -> listener pending', () {
      final m = base();
      m['listenerRegistered'] = false;
      final s = WatchSyncStatus.fromMap(m);
      expect(s.overall, WatchSyncOverall.listenerPending);
      expect(s.title, 'Канал связи настраивается');
    });

    test('channel ready but no payload -> no data', () {
      final m = base();
      m['hasPayload'] = false;
      final s = WatchSyncStatus.fromMap(m);
      expect(s.overall, WatchSyncOverall.noData);
    });

    test('reads numeric timestamps and payload bytes', () {
      final s = WatchSyncStatus.fromMap(base());
      expect(s.payloadUpdatedAtMs, 1700000000000);
      expect(s.lastSentAtMs, 1700000001000);
      expect(s.lastAckAtMs, 1700000002000);
      expect(s.lastResultLabel, 'браслет подтвердил приём');
    });

    test('tolerates string-encoded numbers and booleans', () {
      final s = WatchSyncStatus.fromMap({
        'ok': true,
        'available': true,
        'connected': true,
        'listenerRegistered': true,
        'permissionGranted': true,
        'hasPayload': true,
        'payloadBytes': '2048',
        'payloadUpdatedAt': '1700000000000',
        'lastResult': 'sent',
        'device': '  Band 10  ',
      });
      expect(s.payloadBytes, 2048);
      expect(s.payloadUpdatedAtMs, 1700000000000);
      expect(s.lastResultLabel, 'отправлено');
      expect(s.device, 'Band 10');
    });
  });

  group('lastResultLabel', () {
    test('maps every Android result token', () {
      final map = WatchSyncStatus.fromMap({'lastResult': 'sent'});
      expect(map.lastResultLabel, 'отправлено');
      final ack = WatchSyncStatus.fromMap({'lastResult': 'ack'});
      expect(ack.lastResultLabel, 'браслет подтвердил приём');
      final cached = WatchSyncStatus.fromMap({'lastResult': 'cached'});
      expect(cached.lastResultLabel, 'сохранено на телефоне');
      final err = WatchSyncStatus.fromMap({'lastResult': 'error'});
      expect(err.lastResultLabel, 'ошибка');
      final none = WatchSyncStatus.fromMap({'lastResult': ''});
      expect(none.lastResultLabel, isEmpty);
    });
  });
}

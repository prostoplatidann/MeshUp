import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/services/app_diagnostics.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('diagnostics are opt-in, sanitized, persistent, and clearable',
      () async {
    SharedPreferences.setMockInitialValues({});
    final events = StreamController<Object?>.broadcast(sync: true);
    final journal = AppDiagnostics(nativeEvents: events.stream);
    final client = DiagnosticsHttpClient(
      MockClient((_) async => http.Response('private response', 403)),
      journal,
    );
    addTearDown(events.close);
    addTearDown(journal.dispose);
    addTearDown(client.close);
    await journal.initialize();

    final url = Uri.parse('https://api.github.com/private-path?token=secret');
    final headers = {'Authorization': 'private header'};
    await client.get(url, headers: headers);
    expect(journal.entries, isEmpty);

    await journal.setEnabled(true);
    await client.get(url, headers: headers);
    events.add('watch.bluetooth.connected');
    events.add('private native message');
    journal.recordError(
        StackTrace.fromString(
            'private error\n#0 app (package:meshup_app/main.dart:42:2)'),
        engine: false);
    await journal.setEnabled(false);
    await client.get(url, headers: headers);
    events.add('watch.bluetooth.connected');

    final restored = AppDiagnostics(nativeEvents: events.stream);
    addTearDown(restored.dispose);
    await restored.initialize();
    expect(restored.enabled, isFalse);
    expect(restored.entries, hasLength(4));
    final output = restored.entries.join('\n');
    expect(output, contains('http.github 403'));
    expect(output, contains('watch.bluetooth.connected'));
    expect(output, contains('package:meshup_app/main.dart:42:2'));
    for (final sensitive in ['private', 'secret', 'github.com']) {
      expect(output, isNot(contains(sensitive)));
    }

    await restored.clear();
    final cleared = AppDiagnostics(nativeEvents: events.stream);
    addTearDown(cleared.dispose);
    await cleared.initialize();
    expect(cleared.entries, isEmpty);
  });

  test('keeps only the latest 300 events', () async {
    SharedPreferences.setMockInitialValues({});
    final journal = AppDiagnostics(nativeEvents: const Stream.empty());
    addTearDown(journal.dispose);
    await journal.initialize();
    await journal.setEnabled(true);
    for (var code = 0; code < 320; code++) {
      journal.recordWebViewError(code, signIn: true);
    }
    expect(journal.entries, hasLength(300));
    expect(journal.entries.first, endsWith('error 20'));
    expect(journal.entries.last, endsWith('error 319'));
    await journal.flush();
  });
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/ui/screens/watch_auto_settings.dart';

void main() {
  const channel = MethodChannel('meshup/watch-auto');
  for (final ready in [true, false]) {
    testWidgets('Auto sync ready=$ready', (t) async {
      final calls = <int>[];
      var settings = false;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
          (call) async {
        if (call.method == 'settings') {
          settings = true;
          return null;
        }
        if (call.method == 'configure')
          calls.add(call.arguments['minutes'] as int);
        return {
          'minutes': ready && calls.isNotEmpty ? calls.last : 0,
          'ready': ready,
          'lastAt': 0,
          'lastResult': ready ? 'ack' : ''
        };
      });
      await t.pumpWidget(const MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(child: WatchAutoSettings()))));
      await t.pumpAndSettle();
      bool enabled() =>
          t.widget<SwitchListTile>(find.byType(SwitchListTile)).value;
      expect(enabled(), false);
      await t.tap(find.text('1 час'));
      await t.pumpAndSettle();
      await t.tap(find.text('30 минут').last);
      await t.pumpAndSettle();
      expect(calls, isEmpty);
      Future<void> toggle() async {
        await t.tap(find.byType(SwitchListTile));
        await t.pumpAndSettle();
      }

      await toggle();
      expect(calls, [30]);
      expect(enabled(), ready);
      if (ready) {
        expect(find.textContaining('подтвердил'), findsOneWidget);
        await toggle();
        expect(calls, [30, 0]);
      } else {
        expect(find.textContaining('Не удалось включить'), findsOneWidget);
        expect(find.textContaining('Запомнить'), findsOneWidget);
      }
      await t.ensureVisible(find.text('Настройки Android'));
      await t.tap(find.text('Настройки Android'));
      await t.pumpAndSettle();
      expect(settings, true);
    });
  }
}

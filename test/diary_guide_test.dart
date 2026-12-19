import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/diary_guide.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Controller extends AppController {
  _Controller() : super(storage: SettingsService());

  @override
  bool get isAuthenticated => true;
  @override
  bool isAppLocked = false;
  @override
  bool isDemo = false;
}

void main() {
  testWidgets('Only unlocked non-demo users see setup, once per installation',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = _Controller();
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () =>
                    DiaryGuide.show(context, ctrl, automatic: true),
                child: const Text('Проверить')))));
    Future<void> check() async {
      await t.tap(find.text('Проверить'));
      await t.pumpAndSettle();
    }

    ctrl.isAppLocked = true;
    await check();
    expect(find.byType(AlertDialog), findsNothing);
    ctrl.isAppLocked = false;
    ctrl.isDemo = true;
    await check();
    expect(find.byType(AlertDialog), findsNothing);
    ctrl.isDemo = false;
    await check();
    expect(find.text('Знакомство с дневником'), findsOneWidget);
    await t.tap(find.text('К настройке'));
    await t.pumpAndSettle();
    expect(find.text('Быстрая настройка'), findsOneWidget);
    await t.tap(find.text('Пропустить'));
    await t.pumpAndSettle();
    await check();
    expect(find.byType(AlertDialog), findsNothing);
    await (await SharedPreferences.getInstance())
        .setString('diary.guide.seenVersion', '0.1.0');
    await check();
    expect(find.textContaining('Что нового'), findsOneWidget);
    await t.tap(find.text('Настроить'));
    await t.pumpAndSettle();
    expect(find.text('Быстрая настройка'), findsOneWidget);
  });
}

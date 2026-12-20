import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/olympiads_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}

  @override
  Future<void> saveSession(AuthSession? session) async {}
}

void main() {
  testWidgets('Plan, result filters and alert settings work on compact screen',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final ctrl = AppController(storage: _Memory());
    await ctrl.enterDemoMode();
    await t.pumpWidget(MaterialApp(home: OlympiadsScreen(ctrl: ctrl)));
    await t.pumpAndSettle();
    expect(find.text('Мой план'), findsOneWidget);
    await t.tap(find.text('Свайпы'));
    await t.pumpAndSettle();
    expect(find.byType(PageView), findsOneWidget);
    await t.tap(find.text('Каталог'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await t.tap(find.text('Лента'));
    await t.pumpAndSettle();
    expect(find.text('Подробнее'), findsWidgets);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Результаты').first);
    await t.pumpAndSettle();
    expect(find.text('Все предметы'), findsWidgets);
    expect(find.text('Все этапы'), findsOneWidget);
    await t.tap(find.text('Сначала новые'));
    await t.pumpAndSettle();
    await t.tap(find.text('Сначала старые'));
    await t.pumpAndSettle();
    expect(find.text('Сначала старые'), findsOneWidget);
    final awards = find.textContaining('Награды ·');
    await t.scrollUntilVisible(awards, 250, scrollable: find.byType(Scrollable).first);
    await t.tap(awards);
    await t.pumpAndSettle();
    await t.tap(find.text('Мой план').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Результаты').first);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.byTooltip('Подбор и уведомления'));
    await t.pumpAndSettle();
    await t.tap(find.text('Первые баллы и изменения'));
    await t.pumpAndSettle();
    expect(ctrl.settings.olympiadScoreAlerts, 2);
    expect(t.takeException(), isNull);
  });
}

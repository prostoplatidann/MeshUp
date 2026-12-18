import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/school_screen.dart';
import 'package:meshup_app/ui/screens/settings_screen.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}

  @override
  Future<void> saveSession(AuthSession? session) async {}
}

void main() {
  testWidgets(
      'Olympiads lead the default dashboard without duplicating a custom tile',
      (t) async {
    final ctrl = AppController(storage: _Memory());
    await ctrl.enterDemoMode();
    Future<void> render() async {
      await t.pumpWidget(MaterialApp(
        home: SchoolScreen(ctrl: ctrl, onOpenSettings: () {}),
      ));
      await t.pumpAndSettle();
    }

    await render();
    expect(find.text('Каталог'), findsOneWidget);
    expect(t.getTopLeft(find.text('Каталог')).dy,
        lessThan(t.getTopLeft(find.text('ПИТАНИЕ СЕГОДНЯ')).dy));
    await ctrl.updateSettings(ctrl.settings.copyWith(
      schoolTiles: const [SchoolTileId.quickAccess, SchoolTileId.olympiads],
    ));
    await render();
    expect(find.text('Олимпиады'), findsNothing);
    expect(find.text('Каталог'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Profile search looks inside collapsed groups', (t) async {
    final ctrl = AppController(storage: _Memory());
    await ctrl.enterDemoMode();
    await t.pumpWidget(MaterialApp(home: SettingsScreen(ctrl: ctrl)));
    expect(find.text('Рамки и фон карточек'), findsNothing);
    await t.enterText(find.byType(TextField), 'рамки');
    await t.pumpAndSettle();
    expect(find.text('Рамки и фон карточек'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

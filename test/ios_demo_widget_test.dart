import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/main.dart';
import 'package:meshup_app/ui/screens/auth_screen.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';
import 'package:meshup_app/ui/screens/settings_v15_pages.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'iOS presentation: live login stays closed; enter sample diary; export uses Files',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MeshUpApp());
    await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsNothing);
    final open = find.text('Открыть демодневник');
    expect(open, findsOneWidget);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tab_schedule')), findsOneWidget);
    final shell = tester.widget<HomeShell>(find.byType(HomeShell));
    expect(shell.ctrl.isDemo, isTrue);
    // Inspect the same page that the Profile menu opens. Do not stub Files
    // or Keychain and then pretend this was an iOS system interaction.
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(
        builder: (_) => SettingsBackupPage(ctrl: shell.ctrl)));
    await tester.pumpAndSettle();
    expect(find.text('Сохранить в Файлы или поделиться'), findsOneWidget);
    expect(find.text('Сохранить в Загрузки/МЭШап'), findsNothing);
    expect(
        tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .map((item) => item.value),
        [false, false, false]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}

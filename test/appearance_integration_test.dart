import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/features/appearance/appearance_editor.dart';
import 'package:meshup_app/ui/widgets/mark_badge.dart';
import 'package:meshup_app/ui/screens/settings_screen.dart';
import 'package:meshup_app/state/app_controller.dart';

void main() {
  test('Russian goal survives appearance reset and a settings reload', () {
    final saved =
        const AppSettings(compactCards: true, customBlockColor: 0xff120120)
            .withSubjectGoal('Русский язык', SubjectGoal.forGrade(4));
    final restored = AppSettings.fromJson(
        jsonDecode(jsonEncode(resetAppearance(saved).toJson())));
    expect(restored.goalForSubject('Русский язык').threshold, 3.5);
    expect(restored.goalForSubject('Биология').grade, 5);
    expect(restored.customBlockColor, isNull);
    expect(SubjectGoal.fromJson({'threshold': 3.5}).grade, 4);
  });

  test('ordinary cards have no outline, custom frames take precedence', () {
    const s = AppSettings();
    expect(MeshTheme.blockShape(s).side, BorderSide.none);
    expect(MeshTheme.blockShape(s, frame: Colors.red).side.color, Colors.red);
    expect(
        MeshTheme.blockShape(s.copyWith(customBlockBorderColor: 0xff0000ff))
            .side
            .color,
        const Color(0xff0000ff));
  });

  testWidgets('only exam marks have a regular grade outline', (tester) async {
    for (final exam in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: MarkTileBadge(
                  mark: MarkItem(rawValue: '4', isExam: exam),
                  settings: const AppSettings()))));
      final tile = find
          .descendant(
              of: find.byType(MarkTileBadge), matching: find.byType(Container))
          .first;
      final box = tester.widget<Container>(tile).decoration as BoxDecoration;
      expect(box.border != null, exam);
    }
  });

  testWidgets('appearance editor opens color panel at 320dp', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final ctrl = AppController();
    await tester.pumpWidget(MaterialApp(
        theme: MeshTheme.buildTheme(ctrl.settings),
        home: AppearanceSettingsPage(ctrl: ctrl)));
    await tester.ensureVisible(find.text('Акцент'));
    await tester.tap(find.text('Акцент'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
        Navigator.canPop(tester.element(find.byType(AppearanceSettingsPage))),
        isTrue);
  });
}

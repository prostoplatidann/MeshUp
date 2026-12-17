import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/marks_screen.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}

  @override
  Future<void> saveSession(AuthSession? session) async {}
}

class _TestCtrl extends AppController {
  _TestCtrl() : super(storage: _Memory());

  static const ChildAccount _child = ChildAccount(
    id: 1,
    contingentGuid: '00000001-aaaa-bbbb-cccc-000000000001',
    firstName: 'Тест',
    lastName: 'Ученик',
    className: '10 А',
    schoolName: 'Школа 1',
    groups: [StudentSectionInfo(id: 1, name: 'Профиль')],
    sections: [],
  );

  @override
  StudentProfile get profile => const StudentProfile(profileId: 1, children: [_child]);

  @override
  ChildAccount? get activeChild => _child;
}

Future<void> _pumpMarks(
  WidgetTester t, {
  required double width,
  required double scale,
}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);

  final ctrl = _TestCtrl();
  await ctrl.enterDemoMode();
  await t.pumpWidget(MaterialApp(
    theme: MeshTheme.buildTheme(
      const AppSettings(themePreset: ThemePresetId.coal),
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: MarksScreen(ctrl: ctrl, onOpenSettings: () {}),
  ));
  await t.pumpAndSettle();
}

Future<void> _loadAppFonts() async {
  final families = <String, List<String>>{
    'Inter': [
      'Inter-400.ttf',
      'Inter-500.ttf',
      'Inter-600.ttf',
      'Inter-700.ttf',
    ],
    'Manrope': [
      'Manrope-400.ttf',
      'Manrope-600.ttf',
      'Manrope-700.ttf',
      'Manrope-800.ttf',
    ],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final file in entry.value) {
      loader.addFont(rootBundle.load('assets/fonts/$file'));
    }
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  testWidgets(
      'marks by-date panel wraps to two rows at 320dp / 1.2x with full range',
      (t) async {
    await _pumpMarks(t, width: 320, scale: 1.2);

    await t.tap(find.text('По датам'));
    await t.pumpAndSettle();

    // All-days mode: label and «По неделям» chip stay readable.
    expect(find.text('Все оценки по дням'), findsOneWidget);
    expect(find.text('По неделям'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.tap(find.text('По неделям'));
    await t.pumpAndSettle();

    // Current week on a narrow screen still shows the navigator.
    expect(find.byKey(const ValueKey('marks_week_navigator')), findsOneWidget);
    expect(find.byKey(const ValueKey('marks_date_filter_chip')), findsOneWidget);
    expect(find.byKey(const ValueKey('marks_date_today_chip')), findsNothing);

    // Switch to the previous week: «Сегодня» appears and the panel wraps.
    await t.tap(find.byTooltip('Предыдущая неделя'));
    await t.pumpAndSettle();

    final nav = find.byKey(const ValueKey('marks_week_navigator'));
    final today = find.byKey(const ValueKey('marks_date_today_chip'));
    final chip = find.byKey(const ValueKey('marks_date_filter_chip'));
    expect(today, findsOneWidget);

    final navRect = t.getRect(nav);
    final todayRect = t.getRect(today);
    final chipRect = t.getRect(chip);

    // «Сегодня» and «Все дни» moved below the navigator row.
    expect(todayRect.top, greaterThanOrEqualTo(navRect.bottom));
    expect(chipRect.top, greaterThanOrEqualTo(navRect.bottom));

    // The whole range label is laid out without clipping or ellipsis.
    final rangeText = t.widget<Text>(
      find.descendant(of: nav, matching: find.byType(Text)),
    );
    expect(rangeText.data, contains('–'));
    expect(rangeText.overflow, isNull);
    expect(rangeText.softWrap, isTrue);
    final rangeRect = t.getRect(
      find.descendant(of: nav, matching: find.byType(Text)),
    );
    expect(rangeRect.width, greaterThan(0));
    expect(rangeRect.height, greaterThan(0));

    // Navigator uses minHeight (not fixed 36) and fits its own row.
    final container = t.widget<Container>(nav);
    expect(container.constraints, isNotNull);
    expect(container.constraints!.minHeight, 36);
    expect(container.constraints!.maxHeight, greaterThan(36));
    expect(navRect.height, greaterThanOrEqualTo(36));

    // Everything stays within the viewport width.
    expect(todayRect.right, lessThanOrEqualTo(320));
    expect(chipRect.right, lessThanOrEqualTo(320));
    expect(navRect.right, lessThanOrEqualTo(320));
    expect(t.takeException(), isNull);

    // «Сегодня» returns to the current week and collapses to one row.
    await t.tap(today);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('marks_date_today_chip')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('marks all-days header wraps cleanly at 320dp / 1.5x',
      (t) async {
    await _pumpMarks(t, width: 320, scale: 1.5);

    await t.tap(find.text('По датам'));
    await t.pumpAndSettle();

    final label = find.text('Все оценки по дням');
    final chip = find.byKey(const ValueKey('marks_date_filter_chip'));
    expect(label, findsOneWidget);
    expect(chip, findsOneWidget);

    final labelRect = t.getRect(label);
    final chipRect = t.getRect(chip);
    expect(chipRect.top, greaterThanOrEqualTo(labelRect.bottom));
    expect(chipRect.right, lessThanOrEqualTo(320));
    expect(t.takeException(), isNull);
  });

  testWidgets('marks week panel keeps range readable without today at 320/1.2',
      (t) async {
    await _pumpMarks(t, width: 320, scale: 1.2);
    await t.tap(find.text('По датам'));
    await t.pumpAndSettle();
    await t.tap(find.text('По неделям'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Следующая неделя'));
    await t.pumpAndSettle();

    final today = find.byKey(const ValueKey('marks_date_today_chip'));
    expect(today, findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

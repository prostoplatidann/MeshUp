import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/models/custom_event.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/schedule_screen.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}

  @override
  Future<void> saveSession(AuthSession? session) async {}
}

class _Schedule extends AppController {
  _Schedule() : super(storage: _Memory());

  @override
  List<CustomEvent> customEventsForDate(DateTime date) => const [
    CustomEvent(
      id: 'daily', title: 'Робототехника', place: 'Учебный корпус, кабинет 201',
      dateIso: '2026-01-01', startTime: '06:00', endTime: '07:00',
      repeatMode: EventRepeatMode.daily, placeAfterLessons: false,
    ),
  ];
}

Future<void> _loadFonts() async {
  for (final entry in {
    'Inter': ['Inter-400.ttf', 'Inter-500.ttf', 'Inter-600.ttf', 'Inter-700.ttf'],
    'Manrope': ['Manrope-600.ttf', 'Manrope-700.ttf', 'Manrope-800.ttf'],
  }.entries) {
    final loader = FontLoader(entry.key);
    for (final f in entry.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  testWidgets('recurring event fits a narrow schedule with large text', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 900);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final ctrl = _Schedule();
    await ctrl.enterDemoMode();
    await t.pumpWidget(MaterialApp(
      theme: MeshTheme.buildTheme(const AppSettings(themePreset: ThemePresetId.light)),
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: 1.2, maxScaleFactor: 1.2, child: child!,
      ),
      home: ScheduleScreen(ctrl: ctrl, onOpenProfile: () {}, onOpenSchoolFood: () {}),
    ));
    await t.pumpAndSettle();
    expect(find.text('Моё событие'), findsWidgets);
    expect(find.byTooltip('Убрать только на этот день'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  for (final preset in MeshTheme.presets.keys) {
    test('event and final grade labels meet 4.5:1 in $preset', () {
      final cs = MeshTheme.buildTheme(AppSettings(themePreset: preset)).colorScheme;
      for (final accent in [
        ...CustomEvent.colorPalette.map(Color.new),
        MeshTheme.markFive,
        MeshTheme.markThree,
        MeshTheme.markTwo,
        cs.primary,
        cs.secondary,
      ]) {
        final colors = MeshTheme.tagColors(accent, cs.surfaceContainerLow);
        expect(colors.background.a, 1);
        final fg = colors.foreground.computeLuminance() + 0.05;
        final bg = colors.background.computeLuminance() + 0.05;
        expect(fg > bg ? fg / bg : bg / fg, greaterThanOrEqualTo(4.5),
            reason: '$preset: $accent');
      }
    });
  }
}

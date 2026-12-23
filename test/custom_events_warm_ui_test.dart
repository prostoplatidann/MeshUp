import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/custom_event.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/custom_events_screen.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}

  @override
  Future<void> saveSession(AuthSession? session) async {}
}

class _EventsCtrl extends AppController {
  _EventsCtrl() : super(storage: _Memory());

  // The editor selects the anchor weekday. Keep Wednesday unselected before
  // the test taps it, regardless of the calendar day on the CI runner.
  @override
  DateTime get selectedDate => DateTime(2026, 1, 5); // Monday.

  final List<CustomEvent> _events = [];

  @override
  List<CustomEvent> get customEvents => List.unmodifiable(_events);

  @override
  bool get osNotificationsGranted => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<void> saveCustomEvent(CustomEvent event) async {
    final idx = _events.indexWhere((e) => e.id == event.id);
    if (idx >= 0) {
      _events[idx] = event;
    } else {
      _events.add(event);
    }
    notifyListeners();
  }

  @override
  Future<void> deleteCustomEvent(String eventId) async {
    _events.removeWhere((e) => e.id == eventId);
    notifyListeners();
  }

  @override
  Future<void> toggleCustomEventEnabled(String eventId, bool enabled) async {
    final idx = _events.indexWhere((e) => e.id == eventId);
    if (idx < 0) return;
    _events[idx] = _events[idx].copyWith(enabled: enabled);
    notifyListeners();
  }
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

Future<_EventsCtrl> _pump(
  WidgetTester t, {
  required double width,
  required double scale,
  required ThemePresetId preset,
}) async {
  t.view.physicalSize = Size(width, 820);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final ctrl = _EventsCtrl();
  final theme = MeshTheme.buildTheme(AppSettings(themePreset: preset));
  await t.pumpWidget(MaterialApp(
    theme: theme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: CustomEventsScreen(ctrl: ctrl),
  ));
  await t.pumpAndSettle();
  return ctrl;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  testWidgets('events page empty state and editor fit 320dp at 1.4x',
      (t) async {
    final ctrl = await _pump(
      t,
      width: 320,
      scale: 1.4,
      preset: ThemePresetId.coal,
    );

    expect(find.text('Мои события'), findsOneWidget);
    expect(find.text('Уведомления о событиях'), findsOneWidget);
    expect(find.text('Напоминать по умолчанию'), findsOneWidget);
    expect(t.takeException(), isNull);

    final addBtn = find.widgetWithText(FilledButton, 'Добавить событие');
    await t.scrollUntilVisible(addBtn, 220);
    await t.pumpAndSettle();
    expect(find.text('Пока нет своих событий'), findsOneWidget);
    expect(find.text('Добавить событие'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    expect(addBtn, findsOneWidget);
    final addRect = t.getRect(addBtn);
    expect(addRect.right, lessThanOrEqualTo(320));
    expect(t.takeException(), isNull);

    await t.ensureVisible(addBtn);
    await t.tap(addBtn);
    await t.pumpAndSettle();
    expect(find.text('Новое событие'), findsOneWidget);
    expect(find.text('ВРЕМЯ'), findsOneWidget);
    expect(find.text('ЦВЕТ СОБЫТИЯ'), findsOneWidget);

    // Switch repeat mode to weekly: weekday row and date tiles appear.
    await t.ensureVisible(find.text('По дням'));
    await t.tap(find.text('По дням'));
    await t.pumpAndSettle();
    for (final d in ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс']) {
      expect(find.text(d), findsWidgets);
    }
    expect(find.text('НАЧАЛО С'), findsOneWidget);
    expect(find.text('ПОВТОРЯТЬ ДО'), findsOneWidget);
    expect(find.text('Бессрочно'), findsOneWidget);
    expect(t.takeException(), isNull);

    await t.enterText(find.byType(TextField).first, 'Бассейн');
    await t.pump();
    await t.ensureVisible(find.text('Ср'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ср'));
    await t.pump();
    expect(t.takeException(), isNull);

    // Save from the sheet.
    final sheet = find.byType(BottomSheet);
    final saveBtn = find.descendant(
      of: sheet,
      matching: find.widgetWithText(FilledButton, 'Добавить событие'),
    );
    await t.ensureVisible(saveBtn);
    await t.pumpAndSettle();
    await t.tap(saveBtn);
    await t.pumpAndSettle();

    expect(ctrl.customEvents, hasLength(1));
    final ev = ctrl.customEvents.single;
    expect(ev.title, 'Бассейн');
    expect(ev.repeatMode, EventRepeatMode.weekly);
    expect(ev.weekdays, contains(3));
    expect(CustomEvent.colorPalette.contains(ev.colorValue), isTrue);

    // Event card is shown and the add action remains reachable.
    expect(find.text('Бассейн'), findsOneWidget);
    expect(find.text('Добавить событие'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    expect(find.byType(Switch), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('events page and editor render in light theme without overflow',
      (t) async {
    final ctrl = await _pump(
      t,
      width: 360,
      scale: 1.2,
      preset: ThemePresetId.light,
    );
    expect(t.takeException(), isNull);

    final addBtn = find.text('Добавить событие');
    await t.scrollUntilVisible(addBtn, 220);
    await t.pumpAndSettle();
    await t.ensureVisible(addBtn);
    await t.tap(addBtn);
    await t.pumpAndSettle();
    expect(find.text('Новое событие'), findsOneWidget);

    // Switch to daily; recurring date tiles appear instead of a single date.
    await t.ensureVisible(find.text('Каждый день'));
    await t.tap(find.text('Каждый день'));
    await t.pumpAndSettle();
    expect(find.text('НАЧАЛО С'), findsOneWidget);
    expect(find.text('Бессрочно'), findsOneWidget);
    expect(find.text('Пн'), findsNothing);
    expect(t.takeException(), isNull);

    // Validation state (empty title) is visible without layout issues.
    final sheet = find.byType(BottomSheet);
    final saveBtn = find.descendant(
      of: sheet,
      matching: find.widgetWithText(FilledButton, 'Добавить событие'),
    );
    await t.ensureVisible(saveBtn);
    await t.pumpAndSettle();
    await t.tap(saveBtn);
    await t.pumpAndSettle();
    expect(find.text('Введите название события'), findsOneWidget);
    expect(ctrl.customEvents, isEmpty);
    expect(t.takeException(), isNull);
  });
}

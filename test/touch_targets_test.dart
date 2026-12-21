import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/features/olympiad_library/library_controller.dart';
import 'package:meshup_app/features/olympiad_library/library_models.dart';
import 'package:meshup_app/features/olympiad_library/organizer_card.dart';
import 'package:meshup_app/features/olympiad_library/public_source_client.dart';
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

  @override
  bool get osNotificationsGranted => true;

  @override
  Future<bool> requestNotificationPermission() async => true;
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

Future<LibraryController> _library() async {
  SharedPreferences.setMockInitialValues({});
  final library = LibraryController(
    'touch-targets',
    asset: () async => '''
      {"season":"test","entries":[
        {"id":"test-org","title":"Олимпиада с длинным названием для проверки вёрстки",
         "subjects":"Математика, информатика",
         "sites":["https://olympiad.example.org/"]}
      ]}
    ''',
    client: PublicSourceClient(
      createClient: () =>
          MockClient((_) async => http.Response('not found', 404)),
    ),
  );
  await library.init();
  return library;
}

Future<void> _pumpOrganizer(
  WidgetTester t, {
  required LibraryController library,
  required Organizer source,
}) async {
  t.view.physicalSize = const Size(320, 820);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(
    theme: MeshTheme.buildTheme(const AppSettings()),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.4)),
      child: child!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: AnimatedBuilder(
          animation: library,
          builder: (context, _) => OrganizerCard(library, source),
        ),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

Future<void> _pumpEvents(WidgetTester t) async {
  t.view.physicalSize = const Size(360, 820);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(
    theme: MeshTheme.buildTheme(const AppSettings()),
    home: CustomEventsScreen(ctrl: _EventsCtrl()),
  ));
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  testWidgets('sheet switch toggles when its title row is tapped', (t) async {
    await _pumpEvents(t);
    final addBtn = find.byType(FilledButton);
    await t.scrollUntilVisible(addBtn, 220);
    await t.ensureVisible(addBtn);
    await t.pumpAndSettle();
    await t.tap(addBtn.hitTestable());
    await t.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    final switches = find.descendant(
      of: sheet,
      matching: find.byType(Switch),
    );
    expect(switches, findsNWidgets(2));
    expect(t.widget<Switch>(switches.at(0)).value, isTrue);

    final title = find.text('Показывать в блоке «После уроков»');
    await t.ensureVisible(title);
    await t.pumpAndSettle();
    await t.tap(title);
    await t.pumpAndSettle();
    expect(t.widget<Switch>(switches.at(0)).value, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('follow row toggles when its label is tapped', (t) async {
    final library = await _library();
    addTearDown(library.dispose);
    final source = library.sources.values.single;
    await _pumpOrganizer(t, library: library, source: source);

    expect(library.following, isNot(contains(source.id)));
    final title = find.text(source.title);
    await t.ensureVisible(title);
    await t.tap(title);
    await t.pumpAndSettle();

    final label = find.text('Подписка на публикации');
    await t.ensureVisible(label);
    await t.pumpAndSettle();
    final rowSwitch = find.descendant(
      of: find.ancestor(of: label, matching: find.byType(MergeSemantics)),
      matching: find.byType(Switch),
    );
    expect(t.widget<Switch>(rowSwitch).value, isFalse);

    await t.tap(label);
    await t.pumpAndSettle();
    expect(t.widget<Switch>(rowSwitch).value, isTrue);
    expect(library.following, contains(source.id));
    expect(t.takeException(), isNull);
  });

  testWidgets('star, site chip and action buttons are at least 48x48 at 320dp',
      (t) async {
    final library = await _library();
    addTearDown(library.dispose);
    final source = library.sources.values.single;
    await _pumpOrganizer(t, library: library, source: source);

    final star = find.byTooltip('В избранное');
    final starSize = t.getSize(star);
    expect(starSize.width, greaterThanOrEqualTo(48));
    expect(starSize.height, greaterThanOrEqualTo(48));
    await t.tap(star);
    await t.pumpAndSettle();
    expect(library.favorites, contains(source.id));
    expect(t.takeException(), isNull);

    final title = find.text(source.title);
    await t.ensureVisible(title);
    await t.tap(title);
    await t.pumpAndSettle();

    final chip = find.text('Сайт · olympiad.example.org');
    await t.ensureVisible(chip);
    await t.pumpAndSettle();
    final chipInk = find.ancestor(of: chip, matching: find.byType(InkWell)).first;
    final chipSize = t.getSize(chipInk);
    expect(chipSize.width, greaterThanOrEqualTo(48));
    expect(chipSize.height, greaterThanOrEqualTo(48));

    for (final label in ['Мои источники']) {
      final action = find.text(label);
      await t.ensureVisible(action);
      await t.pumpAndSettle();
      final ink =
          find.ancestor(of: action, matching: find.byType(InkWell)).first;
      final size = t.getSize(ink);
      expect(size.width, greaterThanOrEqualTo(48), reason: label);
      expect(size.height, greaterThanOrEqualTo(48), reason: label);
    }
    expect(t.takeException(), isNull);
  });
}

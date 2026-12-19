import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/services/app_updater_service.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/utils/date_utils.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/marks_screen.dart';
import 'package:meshup_app/ui/screens/schedule_screen.dart';
import 'package:meshup_app/ui/screens/school_screen.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}

  @override
  Future<void> saveSession(AuthSession? session) async {}
}

class _TestCtrl extends AppController {
  _TestCtrl() : super(storage: _Memory());

  final ChildAccount _child = const ChildAccount(
    id: 1,
    contingentGuid: '00000001-aaaa-bbbb-cccc-000000000001',
    firstName: 'Дмитрий',
    lastName: 'Константинопольский',
    className: '10 А',
    schoolName: 'Школа № 1502',
    schoolPhone: '+7 495 000-00-00',
    groups: [
      StudentSectionInfo(id: 1, name: 'Инженерный профиль'),
    ],
    sections: [
      StudentSectionInfo(id: 10, name: 'Олимпиадное программирование'),
    ],
  );

  @override
  StudentProfile get profile =>
      StudentProfile(profileId: 1, children: [_child]);

  @override
  ChildAccount? get activeChild => _child;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Dev: School minimal defaults', () {
    test('clean install shows only minimal dashboard tiles', () {
      const d = AppSettings();
      expect(d.schoolTiles, const [
        SchoolTileId.nutritionToday,
        SchoolTileId.importantToday,
        SchoolTileId.quickAccess,
      ]);
      expect(d.schoolTiles, isNot(contains(SchoolTileId.sections)));
      expect(d.schoolTiles, isNot(contains(SchoolTileId.subgroups)));
      expect(d.schoolTiles.any((t) => t.isOptionalMeshExtra), isFalse);
      expect(SchoolTileId.nutritionToday.isOptionalMeshExtra, isFalse);
      expect(SchoolTileId.sections.isOptionalMeshExtra, isFalse);
      expect(SchoolTileId.classRating.isOptionalMeshExtra, isTrue);
    });

    test('legacy default migrates, explicit custom list is preserved', () {
      final legacy = AppSettings.fromJson({
        'schoolTiles':
            AppSettings.legacyDefaultSchoolTiles.map((t) => t.name).toList(),
      });
      expect(legacy.schoolTiles, AppSettings.defaultSchoolTiles);

      final custom = AppSettings.fromJson({
        'schoolTiles': ['sections', 'subgroups', 'classRating'],
      });
      expect(custom.schoolTiles, const [
        SchoolTileId.sections,
        SchoolTileId.subgroups,
        SchoolTileId.classRating,
      ]);
    });

    test('resetSchoolTiles returns to the minimal preset', () async {
      final ctrl = _TestCtrl();
      await ctrl.updateSettings(ctrl.settings.copyWith(
        schoolTiles: const [SchoolTileId.sections, SchoolTileId.foodMenu],
      ));
      expect(ctrl.activeSchoolTiles, isNot(AppSettings.defaultSchoolTiles));
      await ctrl.resetSchoolTiles();
      expect(ctrl.activeSchoolTiles, AppSettings.defaultSchoolTiles);
    });

    testWidgets('school screen hides old default blocks and customizer resets',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 800);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);

      final ctrl = _TestCtrl();
      await ctrl.enterDemoMode();
      await t.pumpWidget(MaterialApp(
        home: SchoolScreen(ctrl: ctrl, onOpenSettings: () {}),
      ));
      await t.pumpAndSettle();

      expect(find.text('ПИТАНИЕ СЕГОДНЯ'), findsOneWidget);
      expect(find.text('БЫСТРЫЙ ДОСТУП'), findsOneWidget);
      expect(find.text('КРУЖКИ И СЕКЦИИ'), findsNothing);
      expect(find.text('УЧЕБНЫЕ ПОДГРУППЫ'), findsNothing);

      await t.tap(find.byTooltip('Настроить Школу'));
      await t.pumpAndSettle();
      expect(find.text('Сбросить к минимуму'), findsOneWidget);
      expect(find.text('АКТИВНЫЕ БЛОКИ (ПЕРЕТАЩИТЕ ЗА ЗНАЧОК ≡)'),
          findsOneWidget);
    });

    testWidgets('opt-in tiles can be enabled and rendered', (t) async {
      final ctrl = _TestCtrl();
      await ctrl.enterDemoMode();
      await ctrl.setSchoolTileEnabled(SchoolTileId.sections, true);
      expect(ctrl.activeSchoolTiles, contains(SchoolTileId.sections));

      await ctrl.enterDemoMode();
      await ctrl.updateSettings(ctrl.settings.copyWith(
        schoolTiles: const [SchoolTileId.sections, SchoolTileId.subgroups],
      ));
      await t.pumpWidget(MaterialApp(
        home: SchoolScreen(ctrl: ctrl, onOpenSettings: () {}),
      ));
      await t.pumpAndSettle();
      expect(find.text('КРУЖКИ И СЕКЦИИ'), findsOneWidget);
      expect(find.text('УЧЕБНЫЕ ПОДГРУППЫ'), findsOneWidget);
    });
  });

  group('Dev: Grades averages off by default', () {
    test('fresh defaults, saved explicit values and reset', () {
      const d = AppSettings();
      expect(d.showOverallGpa, isFalse);
      expect(d.showSubjectAverages, isFalse);

      final fromEmpty = AppSettings.fromJson(const {});
      expect(fromEmpty.showOverallGpa, isFalse);
      expect(fromEmpty.showSubjectAverages, isFalse);

      final saved = AppSettings.fromJson(const AppSettings(
        showOverallGpa: true,
        showSubjectAverages: true,
      ).toJson());
      expect(saved.showOverallGpa, isTrue);
      expect(saved.showSubjectAverages, isTrue);

      final reset = const AppSettings(
        showOverallGpa: true,
        showSubjectAverages: true,
      ).resetInterfaceDefaults();
      expect(reset.showOverallGpa, isFalse);
      expect(reset.showSubjectAverages, isFalse);
    });

    testWidgets('marks screen hides averages until enabled', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 1000);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);

      final ctrl = _TestCtrl();
      await ctrl.enterDemoMode();
      await t.pumpWidget(MaterialApp(
        home: MarksScreen(ctrl: ctrl, onOpenSettings: () {}),
      ));
      await t.pumpAndSettle();
      expect(find.text('Общий средний балл'), findsNothing);
      expect(find.text('средний балл'), findsNothing);

      await ctrl.updateSettings(ctrl.settings.copyWith(
        showOverallGpa: true,
        showSubjectAverages: true,
      ));
      await t.pumpWidget(MaterialApp(
        home: MarksScreen(ctrl: ctrl, onOpenSettings: () {}),
      ));
      await t.pumpAndSettle();
      expect(find.text('Общий средний балл'), findsOneWidget);
      expect(find.text('средний балл'), findsWidgets);
    });
  });

  group('Dev: Schedule calm top bar', () {
    test('section spacing persists and is bounded on import', () {
      expect(AppSettings.fromJson({}).sectionSpacing, 16);
      final custom = const AppSettings().copyWith(sectionSpacing: 22);
      expect(AppSettings.fromJson(custom.toJson()).sectionSpacing, 22);
      expect(AppSettings.fromJson({'sectionSpacing': 99}).sectionSpacing, 28);
    });

    testWidgets('cached external date moves pager without global rebuild',
        (t) async {
      final ctrl = _TestCtrl();
      await ctrl.enterDemoMode();
      final monday = MeshDateUtils.mondayOf(ctrl.selectedDate);
      await ctrl.selectDate(monday);
      await t.pumpWidget(MaterialApp(
        home: ScheduleScreen(
          ctrl: ctrl,
          onOpenProfile: () {},
          onOpenSchoolFood: () {},
        ),
      ));
      await t.pumpAndSettle();
      final pager = t.widget<PageView>(find.byType(PageView)).controller!;
      final start = pager.page!;
      var changes = 0;
      ctrl.addListener(() => changes++);
      await ctrl.selectDate(monday.add(const Duration(days: 1)));
      await t.pumpAndSettle();
      expect(pager.page, start + 1);
      expect(changes, 0);
      await t.drag(find.byType(PageView), const Offset(-650, 0));
      await t.pumpAndSettle();
      expect(ctrl.selectedDate, monday.add(const Duration(days: 2)));
      expect(changes, 0);
    });

    testWidgets('360dp + 1.3x font: readable name, minimal actions, menu',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 800);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);

      final ctrl = _TestCtrl();
      await ctrl.enterDemoMode();
      final today = MeshDateUtils.dateOnly(DateTime.now());
      final yesterday = today.subtract(const Duration(days: 1));
      final monday = MeshDateUtils.mondayOf(yesterday);
      await ctrl.selectDate(yesterday);

      await t.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
          ),
          child: child!,
        ),
        home: ListenableBuilder(
          listenable: ctrl,
          builder: (context, _) => ScheduleScreen(
            ctrl: ctrl,
            onOpenProfile: () {},
            onOpenSchoolFood: () {},
          ),
        ),
      ));
      await t.pumpAndSettle();

      final name =
          t.widget<Text>(find.byKey(const ValueKey('schedule_header_name')));
      expect(name.data, isNotNull);
      expect(name.data!.length, greaterThan(1));
      expect(name.data, isNot('Д…'));

      expect(find.byKey(const ValueKey('schedule_today_button')), findsOneWidget);
      expect(find.byTooltip('Добавить своё событие'), findsNothing);
      expect(find.byTooltip('Обновить'), findsNothing);
      expect(find.byKey(const ValueKey('schedule_menu_button')), findsOneWidget);

      // Month switcher is grouped into the same compact week band.
      final band =
          t.getRect(find.byKey(const ValueKey('schedule_week_band')));
      final monthRect =
          t.getRect(find.byKey(const ValueKey('schedule_month_button')));
      expect(monthRect.top, greaterThanOrEqualTo(band.top));
      expect(monthRect.bottom, lessThanOrEqualTo(band.bottom));
      expect((monthRect.center.dy - band.center.dy).abs(), lessThan(8));
      expect(band.height, lessThan(78));
      expect(
        find.text(MeshDateUtils.shortWeekday(monday)),
        findsOneWidget,
      );

      // Returning to today animates the button out and lets the identity
      // block expand smoothly instead of snapping.
      final widthWithToday = t
          .getSize(find.byKey(const ValueKey('schedule_profile_button')))
          .width;
      await t.tap(find.byKey(const ValueKey('schedule_today_button')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      final widthMid = t
          .getSize(find.byKey(const ValueKey('schedule_profile_button')))
          .width;
      await t.pumpAndSettle();
      final widthFinal = t
          .getSize(find.byKey(const ValueKey('schedule_profile_button')))
          .width;
      expect(widthMid, greaterThan(widthWithToday));
      expect(widthMid, lessThan(widthFinal));
      expect(ctrl.selectedDate, today);
      expect(find.byKey(const ValueKey('schedule_today_button')), findsNothing);

      await t.tap(find.byKey(const ValueKey('schedule_menu_button')));
      await t.pumpAndSettle();
      expect(find.text('Добавить событие'), findsOneWidget);
      expect(find.text('Обновить'), findsOneWidget);

      await t.tap(find.text('Добавить событие'));
      await t.pumpAndSettle();
      expect(find.text('Новое событие'), findsOneWidget);
    });
  });

  group('Dev: beta update channel', () {
    test('semver comparison includes prerelease ordering', () {
      expect(
        AppUpdaterService.compareVersions('1.9.0-beta.2', '1.9.0-beta.1'),
        greaterThan(0),
      );
      expect(
        AppUpdaterService.compareVersions('1.9.0', '1.9.0-beta.1'),
        greaterThan(0),
      );
      expect(
        AppUpdaterService.compareVersions('1.8.0', '1.9.0-beta.1'),
        lessThan(0),
      );
      expect(AppUpdaterService.isNewerVersion('1.9.0-beta.1', '1.9.0-beta.2'),
          isTrue);
      expect(AppUpdaterService.isNewerVersion('1.9.0-beta.1', '1.9.0'),
          isTrue);
      expect(AppUpdaterService.isNewerVersion('1.9.0-beta.2', '1.9.0-beta.1'),
          isFalse);
      expect(
        AppUpdaterService.isNewerVersion(
            '1.9.0-beta.1+17', '1.9.0-beta.1+18'),
        isFalse,
      );
    });

    test('beta channel picks highest non-draft release', () async {
      final client = MockClient((request) async {
        expect(request.url.path, contains('/releases'));
        return http.Response(
          jsonEncode([
            {'tag_name': 'v1.8.0', 'prerelease': false, 'draft': false},
            {'tag_name': 'v2.0.0-beta.1', 'prerelease': true, 'draft': false},
            {'tag_name': 'v2.0.0-beta.2', 'prerelease': true, 'draft': false},
            {'tag_name': 'v2.0.0-beta.3', 'prerelease': true, 'draft': true},
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final res = await AppUpdaterService(httpClient: client)
          .checkForUpdates(channel: 'beta');
      expect(res.status, UpdateCheckStatus.updateAvailable);
      expect(res.release?.version, '2.0.0-beta.2');
    });
  });
}

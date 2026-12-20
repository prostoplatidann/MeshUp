import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/native_section.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/core/utils/date_utils.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/native_sections.dart';
import 'package:meshup_app/ui/screens/olympiads_screen.dart' show ContestPortalScreen;
import 'package:meshup_app/ui/screens/rules_registry_screen.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}
  @override
  Future<void> saveSession(AuthSession? s) async {}
}

class _Feeds extends AppController {
  _Feeds(this.data) : super(storage: _Memory());
  final Map<MeshFeed, SectionSnapshot> data;
  @override
  SectionSnapshot? cachedFeed(MeshFeed f, DateTime date, int group, int page) =>
      data[f];
  @override
  Future<void> refreshNativeFeed(
      MeshFeed f, DateTime date, int group, int page) async {}
}

SectionSnapshot _snap(List<SectionRecord> rows) =>
    SectionSnapshot(rows, DateTime.now().millisecondsSinceEpoch);

Future<void> _pump(WidgetTester t, Widget child,
    {required ThemePresetId preset,
    required double width,
    double scale = 1.0}) async {
  t.view.physicalSize = Size(width, 820);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final theme = MeshTheme.buildTheme(AppSettings(themePreset: preset));
  await t.pumpWidget(MaterialApp(
      theme: theme,
      builder: (context, w) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: w!),
      home: child));
  await t.pumpAndSettle();
}

Map<MeshFeed, SectionSnapshot> _calendarData() => {
      MeshFeed.calendar: _snap([
        const SectionRecord('2026–2027',
            day: '2026-09-01', until: '2027-05-31', kind: 'Год'),
        const SectionRecord('1 триместр',
            day: '2026-09-01', until: '2026-11-22', kind: 'Учебный период'),
        const SectionRecord('2 триместр',
            day: '2026-11-23', until: '2027-02-21', kind: 'Учебный период'),
        const SectionRecord('Осенние каникулы',
            day: '2026-10-26', until: '2026-11-01', kind: 'Каникулы'),
        const SectionRecord('Зимние каникулы',
            day: '2026-12-28', until: '2027-01-11', kind: 'Каникулы'),
        const SectionRecord('День народного единства',
            day: '2026-11-04', until: '2026-11-04', kind: 'Праздник'),
        const SectionRecord('Итоговое сочинение',
            day: '2026-12-02', until: '2026-12-02', kind: 'Аттестация'),
        const SectionRecord('Перенос учебного дня',
            day: '2026-12-19', until: '2026-12-19', kind: 'Перенос'),
      ]),
      MeshFeed.holidays: _snap(const []),
      MeshFeed.tests: _snap(const []),
    };

Map<MeshFeed, SectionSnapshot> _finalMarksData() => {
      MeshFeed.finalMarks: _snap(const [
        SectionRecord('Алгебра',
            year: '2025-2026',
            facts: {'1 триместр': '5', '2 триместр': '5', 'Год': '5'}),
        SectionRecord('Физика',
            year: '2025-2026',
            facts: {'1 триместр': '4', '2 триместр': '5', 'Год': '4'}),
        SectionRecord('Химия',
            year: '2025-2026',
            facts: {'1 триместр': '5', '2 триместр': '5', 'Год': '5'}),
        SectionRecord('Проект',
            year: '2025-2026', facts: {'Год': 'зачёт'}),
      ]),
      MeshFeed.markHistory: _snap(const []),
    };

Map<MeshFeed, SectionSnapshot> _ratingData() {
  final now = DateTime.now();
  String day(int ago) =>
      MeshDateUtils.toIsoDate(now.subtract(Duration(days: ago)));
  return {
    MeshFeed.ranking: _snap(const [
      SectionRecord('Место в классе', value: 3),
    ]),
    MeshFeed.subjectRanks: _snap(const [
      SectionRecord('Физика', value: 2),
      SectionRecord('Очень длинное название предмета',
          value: 12, facts: {'Средний балл': '4.2'}),
    ]),
    MeshFeed.rankHistory: _snap([
      SectionRecord('Место', day: day(6), value: 4),
      SectionRecord('Место', day: day(3), value: 2),
      SectionRecord('Место', day: day(0), value: 3),
    ]),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('academic year calendar is warm, readable and adaptive',
      (t) async {
    for (final c in [
      (ThemePresetId.coal, 320.0, 1.3),
      (ThemePresetId.light, 360.0, 1.5),
    ]) {
      await _pump(t, AcademicYearCalendarScreen(_Feeds(_calendarData())),
          preset: c.$1, width: c.$2, scale: c.$3);
      expect(find.textContaining('Учебный год ·'), findsWidgets);
      expect(find.textContaining('До каникул:'), findsOneWidget);
      expect(find.text('Каникулы'), findsOneWidget);
      expect(find.text('Праздник'), findsOneWidget);
      expect(find.text('Аттестация'), findsOneWidget);
      expect(find.text('Учебный день'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('final marks summary and table fit narrow screens',
      (t) async {
    for (final c in [
      (ThemePresetId.coal, 320.0, 1.5),
      (ThemePresetId.light, 390.0, 1.0),
    ]) {
      await _pump(t, FinalMarksScreen(_Feeds(_finalMarksData())),
          preset: c.$1, width: c.$2, scale: c.$3);
      expect(find.text('Средний балл по годовым оценкам'), findsOneWidget);
      expect(find.text('4.67'), findsOneWidget);
      expect(find.text('Распределение годовых оценок'), findsOneWidget);
      expect(
        t.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
            .map((indicator) => indicator.value),
        [1.0, 0.5, 0.0, 0.0, 0.0],
      );
      expect(find.text('зачёт'), findsWidgets);
      expect(find.text('Предмет'), findsOneWidget);
      expect(find.text('Алгебра'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('class rating tiles and rank history render in warm theme',
      (t) async {
    await _pump(t, ClassRatingScreen(_Feeds(_ratingData())),
        preset: ThemePresetId.light, width: 320, scale: 1.5);
    expect(find.text('12 место'), findsOneWidget);
    expect(t.takeException(), isNull);
    final tab = find.text('Динамика за 4 недели');
    await t.ensureVisible(tab);
    await t.pumpAndSettle();
    await t.tap(tab);
    await t.pumpAndSettle();
    expect(find.text('Место в классе'), findsOneWidget);
    expect(find.text('Значения по датам'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await t.ensureVisible(find.text('Значения по датам'));
    await t.pumpAndSettle();
    await t.tap(find.text('Значения по датам'));
    await t.pumpAndSettle();
    expect(find.text('3 место'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('gamification hero, tabs and gifts fit 320dp at 150 percent',
      (t) async {
    final c = AppController(storage: _Memory());
    await c.enterDemoMode();
    await _pump(t, GamificationScreen(c),
        preset: ThemePresetId.light, width: 320, scale: 1.5);
    expect(find.textContaining('★'), findsWidgets);
    expect(find.text('Заработать'), findsOneWidget);
    await t.ensureVisible(find.text('Подарить'));
    await t.pumpAndSettle();
    await t.tap(find.text('Подарить'));
    await t.pumpAndSettle();
    expect(find.textContaining('не хватает'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('rules registry and contest portal use warm cards without overflow',
      (t) async {
    final c = AppController(storage: _Memory());
    await c.enterDemoMode();
    await _pump(t, RulesRegistryScreen(ctrl: c),
        preset: ThemePresetId.coal, width: 320, scale: 1.5);
    expect(find.textContaining('ПЕРЕИМЕНОВАНИЯ'), findsOneWidget);
    expect(find.textContaining('Все сохранённые правила дневника'),
        findsOneWidget);
    expect(t.takeException(), isNull);

    await _pump(t, ContestPortalScreen(ctrl: c),
        preset: ThemePresetId.light, width: 360, scale: 1.3);
    expect(find.text('Каталог и участие'), findsOneWidget);
    expect(find.text('Все олимпиады каталога'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/schedule_day.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/utils/date_utils.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/widgets/lesson_attachment_row.dart';
import 'package:meshup_app/ui/screens/custom_events_screen.dart';
import 'package:meshup_app/ui/screens/homeworks_screen.dart';
import 'package:meshup_app/ui/screens/marks_screen.dart';
import 'package:meshup_app/ui/screens/schedule_screen.dart';
import 'package:meshup_app/ui/screens/settings_screen.dart';
import 'package:meshup_app/ui/screens/settings_v15_pages.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

class _Diary extends AppController {
  _Diary() : super(storage: _Memory());
  String get today => MeshDateUtils.toIsoDate(DateTime.now());
  @override
  List<HomeworkItem> get homeworks => [
        const HomeworkItem(
            id: 'old',
            subjectName: 'История',
            dueDate: '2001-01-01',
            description: 'Прошлое'),
        HomeworkItem(
            id: 'due',
            subjectName: 'Алгебра',
            dueDate: today,
            description: 'Сдано сегодня',
            isDone: true),
        HomeworkItem(
            id: 'next',
            subjectName: 'Чтение',
            dueDate: HomeworkView(DateTime.now()).tomorrow,
            description: 'На будущее'),
      ];
  @override
  List<SubjectMarksSummary> get subjects => [
        SubjectMarksSummary(subjectId: 9, subjectName: 'Алгебра', marks: [
          MarkItem(
              subjectName: 'Алгебра',
              date: today,
              rawValue: '5',
              numericValue: 5)
        ])
      ];
  @override
  List<LessonItem> lessonsForDate(String isoDate) => [
        LessonItem(
            id: '1',
            date: isoDate,
            subjectName: 'Первый по времени',
            startTime: '08:00',
            endTime: '08:45'),
        LessonItem(
            id: '2',
            date: isoDate,
            subjectName: 'Второй по времени',
            startTime: '09:00',
            endTime: '09:45'),
      ];
  @override
  List<String> orderForDay(String iso) =>
      ScheduleDay(lessonsForDate(iso), [], [])
          .entries
          .reversed
          .map((e) => e.key)
          .toList();
}

class _Downloads extends _Diary {
  final pending = Completer<DownloadOutcome>();
  int downloads = 0, shares = 0;
  @override
  Future<DownloadOutcome> downloadAttachment(LessonAttachment attachment,
      {required String subject, required String teacher}) {
    downloads++;
    return pending.future;
  }

  @override
  Future<void> shareLocalFile(String path, String name) async {
    shares++;
  }
}

Color _cardBorder(WidgetTester t, String label) {
  final card = t.widget<Card>(find
      .ancestor(of: find.text(label).first, matching: find.byType(Card))
      .first);
  return (card.shape as RoundedRectangleBorder).side.color;
}

void main() {
  test('hidden is a current-date scope, not undone, archive or search history',
      () {
    final view = HomeworkView(DateTime(2028, 2, 29, 23, 55));
    const rows = [
      HomeworkItem(
          id: '1',
          subjectName: 'Предмет',
          dueDate: '2028-02-28',
          description: 'архив'),
      HomeworkItem(
          id: '2',
          subjectName: 'Предмет',
          dueDate: '2028-02-29',
          description: 'в срок',
          isDone: true),
      HomeworkItem(
          id: '3',
          subjectName: 'Предмет',
          dueDate: '2028-03-01',
          description: 'в срок',
          materials: [CdzMaterial(id: 'm', title: 'Тест')]),
      HomeworkItem(
          id: '4',
          subjectName: 'Предмет',
          dueDate: 'неизвестно',
          description: 'без даты'),
    ];
    for (final filter in HomeworkFilter.values) {
      expect(view.select(rows, HomeworkFilterLayout.hidden, filter),
          [rows[1], rows[2]]);
      expect(view.select(rows, HomeworkFilterLayout.menu, filter),
          view.select(rows, HomeworkFilterLayout.panel, filter));
    }
    expect(view.select(rows, HomeworkFilterLayout.menu, HomeworkFilter.withCdz),
        [rows[2]]);
    expect(
        view.select(rows, HomeworkFilterLayout.panel, HomeworkFilter.tomorrow),
        [rows[2]]);
    expect(
        view.select(rows, HomeworkFilterLayout.hidden, HomeworkFilter.all,
            query: 'архив'),
        isEmpty);
    expect(
        AppSettings.fromJson({'showHomeworkPresets': true})
            .homeworkFilterLayout,
        HomeworkFilterLayout.panel);
  });

  test('Monday lesson 1, one-off exception, disabled and unrelated blocks', () {
    const weekly = BlockFrameRule(FrameTarget.lesson, FrameWhen.weekly,
        weekday: 1, number: 1, color: 0xffabc123);
    const named = BlockFrameRule(FrameTarget.lesson, FrameWhen.weekly,
        weekday: 1, number: 1, title: 'Физика', color: 0xff101010);
    const once = BlockFrameRule(FrameTarget.lesson, FrameWhen.once,
        dateIso: '2026-11-23', number: 1, color: 0xff804080);
    final rules = [once, named, weekly];
    final mon = DateTime(2026, 11, 23);
    BlockFrameRule? match(DateTime d, int n, [String title = 'Алгебра']) =>
        BlockFrameRule.match(rules, FrameTarget.lesson, d,
            now: mon, number: n, title: title);
    expect(match(mon, 1), same(once));
    expect(match(DateTime(2026, 11, 30), 1), same(weekly));
    expect(match(DateTime(2026, 11, 30), 1, ' физика '), same(named));
    expect(match(mon, 2), isNull);
    expect(match(DateTime(2026, 11, 24), 1), isNull);
    expect(
        BlockFrameRule.match(rules, FrameTarget.personalEvent, mon, now: mon),
        isNull);
    expect(
        BlockFrameRule.match(
            [weekly.withEnabled(false)], FrameTarget.lesson, mon,
            now: mon, number: 1),
        isNull);
    expect(
        BlockFrameRule.match(BlockFrameRule.defaults, FrameTarget.marks, null,
            now: mon),
        isNull);
  });

  test('a named timed event does not frame another occurrence on that date',
      () {
    final day = DateTime(2026, 11, 23);
    final rules = AppSettings.fromJson({
      'blockFrameRules': [
        {
          'target': 'personalEvent',
          'when': 'once',
          'date': '2026-11-23',
          'title': 'Репетиция',
          'startTime': '09:30',
          'color': 0x356789
        },
        {
          'target': 'personalEvent',
          'when': 'once',
          'date': '2026-11-23',
          'startTime': '25:99'
        },
      ]
    }).blockFrameRules;
    expect(rules.length, 1);
    BlockFrameRule? match(String time) =>
        BlockFrameRule.match(rules, FrameTarget.personalEvent, day,
            now: day, title: 'Репетиция', startTime: time);
    expect(match('9:30')?.color, 0xff356789);
    expect(match('11:00'), isNull);
  });

  test(
      'migrate once, preserve disabled/empty lists, reject invalid conditions instead of widening them',
      () {
    final legacy = AppSettings.fromJson(
        {'highlightTodayBlocks': false, 'highlightTomorrowHomework': true});
    expect(legacy.blockFrameRules.where((r) => r.enabled), isEmpty);
    final json = legacy.toJson();
    expect(json.containsKey('highlightTodayBlocks'), false);
    expect(json.containsKey('showHomeworkPresets'), false);
    final s = AppSettings.fromJson({
      'blockFrameRules': [
        {'target': 'lesson', 'when': 'once', 'date': '2026-02-31'},
        {'target': 'lesson', 'when': 'weekly', 'weekday': 8},
        {'target': 'homework', 'when': 'today', 'number': 1},
        {'target': 'marks', 'when': 'activeLesson'},
        {'target': 'newKind', 'when': 'today'},
        {'target': 'lesson', 'when': 'daily', 'number': 'bad'},
        {'target': 'personalEvent', 'when': 'daily', 'title': 'Кружок'},
        {
          'target': 'personalEvent',
          'when': 'daily',
          'title': 'кружок',
          'color': 0x123abc
        },
      ]
    });
    expect(s.blockFrameRules.single.color, 0xff123abc);
    final restored =
        AppSettings.fromJson(s.copyWith(blockFrameRules: []).toJson());
    expect(restored.blockFrameRules, isEmpty);
    expect(restored.resetBlockStyleDefaults().blockFrameRules,
        BlockFrameRule.defaults);
  });

  testWidgets(
      'settings owns layout; panel/menu share the selection, hidden has neither and includes completed today',
      (t) async {
    final c = _Diary();
    await t.pumpWidget(MaterialApp(home: ScheduleSettingsPage(ctrl: c)));
    await t.tap(find.text('Панель плашек'));
    await t.pumpAndSettle();
    await t.tap(find.text('Значок фильтра').last);
    await t.pumpAndSettle();
    expect(c.settings.homeworkFilterLayout, HomeworkFilterLayout.menu);
    await t.pumpWidget(MaterialApp(home: HomeworksScreen(ctrl: c)));
    await t.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNothing);
    await t.tap(find.byTooltip('Фильтр заданий: Предстоящие'));
    await t.pumpAndSettle();
    await t.tap(find.text('Все задания'));
    await t.pumpAndSettle();
    expect(find.text('Прошлое'), findsOneWidget);
    await c.updateSettings(
        c.settings.copyWith(homeworkFilterLayout: HomeworkFilterLayout.panel));
    await t.pumpAndSettle();
    expect(
        find.byType(ChoiceChip), findsNWidgets(HomeworkFilter.values.length));
    expect(find.byIcon(Icons.filter_list), findsNothing);
    await c.updateSettings(
        c.settings.copyWith(homeworkFilterLayout: HomeworkFilterLayout.hidden));
    await t.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byIcon(Icons.filter_list), findsNothing);
    expect(find.text('Прошлое'), findsNothing);
    expect(find.text('Сдано сегодня'), findsOneWidget);
    expect(find.text('На будущее'), findsOneWidget);
    expect(find.textContaining('Раньше'), findsNothing);
  });

  testWidgets(
      'grades and homework render independent borders; manual order does not renumber lesson rules',
      (t) async {
    final c = _Diary();
    final now = DateTime.now();
    await c.updateSettings(c.settings.copyWith(
        homeworkFilter: HomeworkFilter.all,
        showLessonTimer: false,
        customBlockBorderColor: AppSettings.borderlessSentinel,
        blockFrameRules: [
          const BlockFrameRule(FrameTarget.marks, FrameWhen.today,
              color: 0xffabc123),
          BlockFrameRule(FrameTarget.lesson, FrameWhen.weekly,
              weekday: now.weekday, number: 1, color: 0xff13ae52),
        ]));
    await t.pumpWidget(
        MaterialApp(home: MarksScreen(ctrl: c, onOpenSettings: () {})));
    await t.tap(find.text('По датам'));
    await t.pumpAndSettle();
    expect(_cardBorder(t, 'Алгебра'), const Color(0xffabc123));
    await t.pumpWidget(MaterialApp(home: HomeworksScreen(ctrl: c)));
    await t.pumpAndSettle();
    expect(_cardBorder(t, 'Алгебра'), BorderSide.none.color);
    await t.pumpWidget(MaterialApp(
        home: ScheduleScreen(
            ctrl: c, onOpenProfile: () {}, onOpenSchoolFood: () {})));
    await t.pumpAndSettle();
    expect(_cardBorder(t, 'Первый по времени'), const Color(0xff13ae52));
    expect(_cardBorder(t, 'Второй по времени'), BorderSide.none.color);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
      'long-press opens a prefilled one-off exception; edit it in place and delete',
      (t) async {
    final c = _Diary();
    await c.updateSettings(c.settings.copyWith(
        homeworkFilterLayout: HomeworkFilterLayout.hidden,
        blockFrameRules: []));
    await t.pumpWidget(MaterialApp(home: HomeworksScreen(ctrl: c)));
    Future<void> open() async {
      await t.longPress(find.text('Алгебра'));
      await t.pumpAndSettle();
      // The long-press menu now lists frame, paint and rename entries.
      await t.tap(find.text('Правило рамки…'));
      await t.pumpAndSettle();
    }

    await open();
    expect(find.text(MeshDateUtils.formatRuDate(c.today)), findsOneWidget);
    final field = find.widgetWithText(TextFormField, 'Цвет рамки');
    final save =
        find.widgetWithText(FilledButton, 'Сохранить правило').hitTestable();
    await t.enterText(field, '#zzzzzz');
    await t.tap(save);
    await t.pumpAndSettle();
    expect(find.text('Пример цвета: #12A4EF'), findsOneWidget);
    expect(c.settings.blockFrameRules, isEmpty);
    await t.enterText(field, '#08559A');
    await t.tap(save);
    await t.pumpAndSettle();
    final r = c.settings.blockFrameRules.single;
    expect(r.target, FrameTarget.homework);
    expect(r.when, FrameWhen.once);
    expect(r.dateIso, c.today);
    expect(_cardBorder(t, 'Алгебра'), const Color(0xff08559a));
    expect(_cardBorder(t, 'Чтение'), isNot(const Color(0xff08559a)));
    await open();
    await t.tap(find.byTooltip('Удалить правило'));
    await t.pumpAndSettle();
    await t.tap(find.text('Удалить'));
    await t.pumpAndSettle();
    expect(c.settings.blockFrameRules, isEmpty);
    expect(_cardBorder(t, 'Алгебра'), isNot(const Color(0xff08559a)));
  });

  testWidgets('editor creates a weekly custom RGB rule and rejects a duplicate',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 1100);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final c = _Diary();
    await c.updateSettings(c.settings.copyWith(blockFrameRules: []));
    await t.pumpWidget(MaterialApp(home: BlockStylingSettingsPage(ctrl: c)));
    Future<void> fill() async {
      await t.tap(find.text('Добавить правило'));
      await t.pumpAndSettle();
      await t.tap(find.text('Один раз — по дате'));
      await t.pumpAndSettle();
      await t.tap(find.text('Каждую неделю').last);
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Номер урока'), '1');
      await t.enterText(
          find.widgetWithText(TextFormField, 'Цвет рамки'), '#12A4EF');
      final save =
          find.widgetWithText(FilledButton, 'Сохранить правило').hitTestable();
      await t.tap(save);
      await t.pumpAndSettle();
    }

    await fill();
    final r = c.settings.blockFrameRules.single;
    expect(r.color, 0xff12a4ef);
    expect(r.weekday, 1);
    expect(r.number, 1);
    await fill();
    expect(find.textContaining('уже есть такое правило'), findsOneWidget);
    expect(c.settings.blockFrameRules.length, 1);
  });

  testWidgets(
      'a single attachment action downloads once; pin stays independent',
      (t) async {
    final c = _Downloads();
    const att = LessonAttachment(id: 'file', name: 'Задачи.pdf', url: '');
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: LessonAttachmentRow(
                ctrl: c,
                attachment: att,
                subject: 'Алгебра',
                teacher: '',
                dateIso: c.today))));
    expect(find.byTooltip('Закрепить для предмета'), findsOneWidget);
    final tile = find.widgetWithText(ListTile, att.name);
    await t.tap(tile);
    await t.tap(tile);
    expect(c.downloads, 1);
    c.pending.complete(const DownloadOutcome(
        formattedName: 'Задачи.pdf',
        displayPath: 'Загрузки/Задачи.pdf',
        opened: false,
        shareFallbackPath: '/tmp/example'));
    await t.pumpAndSettle();
    expect(c.shares, 1);
    expect(find.text('Сохранено: Загрузки/Задачи.pdf'), findsOneWidget);
  });

  testWidgets(
      'settings search navigates to a single owner without a duplicate switch; events have one add button',
      (t) async {
    final c = _Diary();
    await t.pumpWidget(MaterialApp(home: SettingsScreen(ctrl: c)));
    await t.enterText(find.byType(TextField), 'фильтры заданий');
    await t.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    await t.tap(find.text('Расписание, задания и ЦДЗ'));
    await t.pumpAndSettle();
    expect(find.text('Фильтры заданий'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    await t.pumpWidget(MaterialApp(home: CustomEventsScreen(ctrl: c)));
    await t.pumpAndSettle();
    expect(find.text('Добавить событие'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
  });
}

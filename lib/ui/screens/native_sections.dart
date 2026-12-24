import 'dart:async';
import '../../features/frog_guide/target.dart';
import '../../features/frog_guide/companion/lane.dart';
import '../../features/frog_guide/companion/events.dart';
import '../studio/studio_block.dart';
import '../studio/studio_host.dart';
import '../studio/studio_pick.dart';
import '../widgets/class_rank_tiles.dart';
import 'custom_events_screen.dart';
import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/native_section.dart';
import '../../core/services/mesh_api_client.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';

part 'native_section_views.dart';
part 'rank_history.dart';
part 'game_screen.dart';

typedef _FeedTab = ({String label, List<MeshFeed> sources});

String sectionError(Object e) {
  if (e is TimeoutException) return 'МЭШ не ответила вовремя';
  if (e is FormatException || e is TypeError)
    return 'Неожиданный формат ответа МЭШ';
  if (e is MeshApiException)
    return switch (e.statusCode) {
      401 => 'Требуется повторный вход в МЭШ',
      403 => 'Доступ ограничен для этой роли',
      404 => 'Источник недоступен (404)',
      _ => e.message
    };
  return 'Не удалось связаться с МЭШ';
}

String _sourceName(MeshFeed feed) => switch (feed) {
      MeshFeed.ranking => 'Место в классе',
      MeshFeed.subjectRanks => 'Места по предметам',
      MeshFeed.rankHistory => 'История рейтинга',
      MeshFeed.books => 'Книжный фонд',
      MeshFeed.planResources => 'Ресурсы программы',
      MeshFeed.tests => 'График контрольных',
      MeshFeed.dayControls => 'Контрольные на сегодня',
      MeshFeed.exams => 'Государственные экзамены',
      MeshFeed.diagnostics => 'Диагностики',
      MeshFeed.debts => 'Задолженности',
      _ => '',
    };

Future<void> openNativeSection(
        BuildContext context, AppController ctrl, SchoolTileId tile) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        settings: tile == SchoolTileId.yearCalendar ? const RouteSettings(name: FrogRoutes.calendar) : null,
        builder: (_) => ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              if (!ctrl.isAuthenticated)
                return const Scaffold(
                    body: Center(child: Text('Требуется вход в МЭШ')));
              return KeyedSubtree(
                  key: ValueKey(
                      '${ctrl.isDemo}:${ctrl.session?.profileId}:${ctrl.activeChild?.id}:${ctrl.activeChild?.contingentGuid}'),
                  child: switch (tile) {
                    SchoolTileId.classRating => ClassRatingScreen(ctrl),
                    SchoolTileId.finalMarks => FinalMarksScreen(ctrl),
                    SchoolTileId.studentPortfolio =>
                      StudentPortfolioScreen(ctrl),
                    SchoolTileId.testAndExams ||
                    SchoolTileId.academicDebts =>
                      TestsAndExamsScreen(ctrl, tile),
                    SchoolTileId.projectWorks => ProjectWorksScreen(ctrl),
                    SchoolTileId.subjectPrograms => SubjectProgramsScreen(ctrl),
                    SchoolTileId.bookFund => BookFundScreen(ctrl),
                    SchoolTileId.yearCalendar =>
                      AcademicYearCalendarScreen(ctrl),
                    SchoolTileId.schoolNews ||
                    SchoolTileId.schoolEvents =>
                      SchoolNewsEventsScreen(ctrl, tile),
                    SchoolTileId.gamification => GamificationScreen(ctrl),
                    SchoolTileId.meshHelp => MeshHelpScreen(ctrl),
                    _ => throw ArgumentError.value(
                        tile, 'tile', 'Не дополнительный раздел'),
                  });
            })));

class ClassRatingScreen extends _SectionScreen {
  ClassRatingScreen(AppController c)
      : super(c, SchoolTileId.classRating, Icons.leaderboard_outlined, const [
          (label: 'Класс', sources: [MeshFeed.ranking, MeshFeed.subjectRanks]),
          (label: 'Динамика за 4 недели', sources: [MeshFeed.rankHistory])
        ]);
}

class FinalMarksScreen extends _SectionScreen {
  FinalMarksScreen(AppController c)
      : super(c, SchoolTileId.finalMarks, Icons.verified_outlined, const [
          (label: 'Текущий год', sources: [MeshFeed.finalMarks]),
          (label: 'Прошлые годы', sources: [MeshFeed.markHistory])
        ]);
}

class StudentPortfolioScreen extends _SectionScreen {
  StudentPortfolioScreen(AppController c)
      : super(c, SchoolTileId.studentPortfolio,
            Icons.folder_shared_outlined, const [
          (
            label: 'Учёба',
            sources: [
              MeshFeed.portfolioEvents,
              MeshFeed.awards,
              MeshFeed.markHistory
            ]
          ),
          (
            label: 'Наука',
            sources: [
              MeshFeed.activities,
              MeshFeed.portfolioEvents,
              MeshFeed.awards,
              MeshFeed.affiliations
            ]
          ),
          (
            label: 'Олимпиады',
            sources: [MeshFeed.portfolioEvents, MeshFeed.awards]
          ),
          (
            label: 'Спорт и ГТО',
            sources: [
              MeshFeed.sports,
              MeshFeed.portfolioEvents,
              MeshFeed.awards
            ]
          ),
          (
            label: 'Творчество',
            sources: [
              MeshFeed.portfolioEvents,
              MeshFeed.activities,
              MeshFeed.awards
            ]
          ),
          (
            label: 'Культура',
            sources: [MeshFeed.culture, MeshFeed.portfolioEvents]
          ),
          (label: 'Профессия', sources: [MeshFeed.careers]),
          (label: 'Рекомендации', sources: [MeshFeed.recommendations])
        ]);
}

class TestsAndExamsScreen extends _SectionScreen {
  TestsAndExamsScreen(AppController c, SchoolTileId tile)
      : super(
            c,
            tile,
            Icons.assignment_outlined,
            const [
              (
                label: 'Предстоящие',
                sources: [MeshFeed.tests, MeshFeed.dayControls, MeshFeed.exams]
              ),
              (
                label: 'Прошедшие',
                sources: [MeshFeed.tests, MeshFeed.exams, MeshFeed.diagnostics]
              ),
              (label: 'Задолженности', sources: [MeshFeed.debts])
            ],
            initialTab: tile == SchoolTileId.academicDebts ? 2 : 0);
}

class ProjectWorksScreen extends _SectionScreen {
  ProjectWorksScreen(AppController c)
      : super(c, SchoolTileId.projectWorks, Icons.science_outlined, const [
          (label: 'Текущие проекты', sources: [MeshFeed.projects]),
          (label: 'В портфолио', sources: [MeshFeed.portfolioProjects])
        ]);
}

class SubjectProgramsScreen extends _SectionScreen {
  SubjectProgramsScreen(AppController c)
      : super(c, SchoolTileId.subjectPrograms, Icons.menu_book_outlined, const [
          (label: 'Темы уроков', sources: [MeshFeed.programs]),
          (label: 'ЕГЭ и ОГЭ', sources: [MeshFeed.programs]),
          (
            label: 'Пособия и учебники',
            sources: [MeshFeed.planResources, MeshFeed.books]
          )
        ]);
}

class BookFundScreen extends _SectionScreen {
  BookFundScreen(AppController c)
      : super(c, SchoolTileId.bookFund, Icons.local_library_outlined, const [
          (label: 'Выданные учебники', sources: [MeshFeed.books])
        ]);
}

class AcademicYearCalendarScreen extends _SectionScreen {
  AcademicYearCalendarScreen(AppController c)
      : super(c, SchoolTileId.yearCalendar, Icons.date_range, const [
          (
            label: 'Календарь',
            sources: [MeshFeed.calendar, MeshFeed.holidays, MeshFeed.tests]
          ),
          (label: 'Периоды и каникулы', sources: [MeshFeed.calendar])
        ]);
}

class SchoolNewsEventsScreen extends _SectionScreen {
  SchoolNewsEventsScreen(AppController c, SchoolTileId t)
      : super(
            c,
            t,
            Icons.newspaper_outlined,
            const [
              (label: 'Публикации', sources: [MeshFeed.news]),
              (label: 'Каналы', sources: [MeshFeed.channels]),
              (label: 'Афиша', sources: [MeshFeed.events])
            ],
            initialTab: t == SchoolTileId.schoolEvents ? 2 : 0);
}

class MeshHelpScreen extends _SectionScreen {
  MeshHelpScreen(AppController c)
      : super(c, SchoolTileId.meshHelp, Icons.help_outline, const [
          (label: 'Вопросы и инструкции', sources: [MeshFeed.help])
        ]);
}

abstract class _SectionScreen extends StatefulWidget {
  final AppController ctrl;
  final SchoolTileId tile;
  final IconData icon;
  final List<_FeedTab> tabs;
  final int initialTab;
  const _SectionScreen(this.ctrl, this.tile, this.icon, this.tabs,
      {this.initialTab = 0});
  @override
  State<_SectionScreen> createState() => _SectionState();
}

class _SectionState extends State<_SectionScreen> {
  late int tab = widget.initialTab,
      groupId = widget.ctrl.activeChild?.groups.firstOrNull?.id ?? 0;
  int generation = 0, page = 1;
  bool busy = false;
  String query = '', year = '', group = '', phase = '';
  final search = TextEditingController();
  final errors = <MeshFeed, String>{};
  DateTime date = DateTime.now();
  AppController get ctrl => widget.ctrl;
  List<MeshFeed> get feeds => widget.tabs[tab].sources;
  bool _byGroup(MeshFeed f) =>
      f == MeshFeed.programs || f == MeshFeed.planResources;
  SectionSnapshot? snapshot(MeshFeed f, [int p = 1]) =>
      ctrl.cachedFeed(f, date, _byGroup(f) ? groupId : 0, p);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool force = false, bool more = false}) async {
    final run = ++generation;
    if (!more) page = 1;
    setState(() {
      busy = true;
      errors.clear();
    });
    await Future.wait(feeds.map((f) async {
      final cached = snapshot(f, page);
      if (!force &&
          cached != null &&
          DateTime.now().millisecondsSinceEpoch - cached.savedAt < 60000)
        return;
      try {
        await ctrl.refreshNativeFeed(f, date, _byGroup(f) ? groupId : 0, page);
      } catch (e) {
        if (mounted && run == generation) errors[f] = sectionError(e);
      }
    }));
    if (mounted && run == generation) setState(() => busy = false);
  }

  void choose(int i) {
    setState(() {
      tab = i;
      year = '';
      group = '';
      phase = '';
      query = '';
      search.clear();
    });
    load();
  }

  bool relevant(MeshFeed f, SectionRecord r) {
    if (widget.tile == SchoolTileId.studentPortfolio &&
        {
          MeshFeed.portfolioEvents,
          MeshFeed.activities,
          MeshFeed.awards,
          MeshFeed.affiliations
        }.contains(f)) {
      String norm(String s) => s.toLowerCase().replaceAll('ё', 'е');
      final label = norm(widget.tabs[tab].label).split(' ').first,
          kind = norm(r.kind);
      return kind.contains(label) ||
          tab == 2 && norm(r.title).contains('олимпиад') ||
          f == MeshFeed.affiliations && kind.isEmpty;
    }
    final today = MeshDateUtils.toIsoDate(date);
    if (f == MeshFeed.exams && r.day.isNotEmpty)
      return (tab == 0) == (r.day.compareTo(today) >= 0);
    if (f == MeshFeed.tests &&
        widget.tile != SchoolTileId.yearCalendar &&
        r.day.isNotEmpty)
      return tab == 0
          ? r.day.compareTo(today) >= 0 && (r.facts['Оценка'] ?? '').isEmpty
          : r.day.compareTo(today) < 0 || (r.facts['Оценка'] ?? '').isNotEmpty;
    if (f == MeshFeed.programs)
      return (tab != 1 ||
              r.facts.containsKey('ЕГЭ') ||
              r.facts.containsKey('ОГЭ')) &&
          (phase.isEmpty ||
              r.day.isNotEmpty &&
                  (phase == 'Пройденные') == (r.day.compareTo(today) < 0));
    return true;
  }

  List<SectionRecord> localRows() {
    final today = MeshDateUtils.toIsoDate(date);
    if (feeds.contains(MeshFeed.tests) &&
        widget.tile != SchoolTileId.yearCalendar) {
      return [
        for (final e in ctrl.customEvents)
          if (e.enabled && e.isExam)
            SectionRecord(e.title,
                day: e.dateIso,
                kind: 'Личное событие',
                reference: e.id,
                description: e.note,
                facts: {
                  'Время': e.timeRangeLabel,
                  if (e.place.isNotEmpty) 'Место': e.place
                }),
        for (final l in ctrl.cachedLessons)
          if (_isTest(l.courseLessonType) ||
              l.marks.any((m) => m.isControlWork))
            SectionRecord(
                l.lessonTopic.isNotEmpty ? l.lessonTopic : 'Проверочная работа',
                day: l.date,
                group: l.subjectName,
                facts: {
                  if (l.marks.isNotEmpty)
                    'Оценка': l.marks.map((m) => m.rawValue).join(', ')
                }),
        if (tab == 1)
          for (final s in ctrl.subjects)
            for (final m in s.marks)
              if (m.isControlWork)
                SectionRecord(
                    m.controlFormName.isEmpty
                        ? 'Контрольная работа'
                        : m.controlFormName,
                    day: nativeDate(m.date),
                    group: s.subjectName,
                    facts: {'Оценка': m.rawValue})
      ];
    }
    if (feeds.contains(MeshFeed.finalMarks) &&
        snapshot(MeshFeed.finalMarks) == null) {
      return [
        for (final s in ctrl.subjects)
          SectionRecord(s.subjectName,
              year: MeshDateUtils.academicYearForIso(today),
              facts: {
                for (final p in s.periods) p.title: p.fixedValue ?? '',
                'Год': s.yearMark ?? ''
              })
      ];
    }
    return [];
  }

  bool _isTest(String raw) => RegExp(
          'TEST|CONTROL|DIAGNOST|LABORATORY|EXAM|контрольн|проверочн|лабораторн|зач[её]т|диагностич',
          caseSensitive: false)
      .hasMatch(raw);

  @override
  Widget build(BuildContext context) {
    final tile = widget.tile, cs = Theme.of(context).colorScheme;
    final eventNames = {
      for (final r in snapshot(MeshFeed.portfolioEvents)?.records ??
          const <SectionRecord>[])
        if (r.reference.isNotEmpty) r.reference: r.title
    };
    final all = <SectionRecord>[
      for (final f in feeds)
        for (var p = 1; p <= page; p++)
          for (final r in snapshot(f, p)?.records ?? const <SectionRecord>[])
            if (relevant(f, r))
              if (f != MeshFeed.awards)
                r
              else
                ...[describeAward(r, eventNames)].nonNulls,
      for (final r in localRows())
        if (!feeds.contains(MeshFeed.tests) || relevant(MeshFeed.tests, r)) r
    ];
    final years = all
        .map((r) => r.academicYear)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    final groups = all
        .map((r) => r.group)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final effectiveYear = year.isNotEmpty
        ? year
        : tile == SchoolTileId.finalMarks
            ? years.firstOrNull ?? ''
            : '';
    final seen = <String>{};
    final rows = all
        .where((r) =>
            (effectiveYear.isEmpty || r.academicYear == effectiveYear) &&
            (group.isEmpty || r.group == group) &&
            '${r.title} ${r.group} ${r.kind} ${r.description} ${r.facts.values.join(' ')}'
                .toLowerCase()
                .contains(query.trim().toLowerCase()) &&
            seen.add(
                '${r.title}|${r.group}|${r.year}|${r.kind}|${r.day}|${r.facts}|${r.reference}'))
        .toList();
    if (tile == SchoolTileId.testAndExams ||
        tile == SchoolTileId.academicDebts ||
        feeds.contains(MeshFeed.events))
      rows.sort(
          (a, b) => tab == 1 ? b.day.compareTo(a.day) : a.day.compareTo(b.day));
    final rankSubjects = tile == SchoolTileId.classRating && tab == 0
        ? rows.where((row) =>
            snapshot(MeshFeed.subjectRanks)?.records.contains(row) ?? false).toList()
        : const <SectionRecord>[];
    final calendar = tile == SchoolTileId.yearCalendar && tab == 0;
    final pager =
        feeds.length == 1 && feeds.first == MeshFeed.news && !ctrl.isDemo;
    final partial =
        feeds.any((f) => !errors.containsKey(f) && snapshot(f) != null);
    final stale = [
      for (final f in errors.keys)
        if (snapshot(f) != null) snapshot(f)!.savedAt
    ]..sort();
    final emptyBooks = tile == SchoolTileId.bookFund &&
        errors.isEmpty &&
        feeds.every((f) => snapshot(f) != null);
    final isExamTab = (tile == SchoolTileId.testAndExams ||
            tile == SchoolTileId.academicDebts) &&
        tab != 2;
    final pageWidget = Scaffold(
        appBar: AppBar(title: ChromeTitle(ctrl, 'section-${tile.name}', tile == SchoolTileId.yearCalendar ? 'Календарь' : tile.title), actions: [
          if(calendar && query.isEmpty) FrogMomentLane(ctrl:ctrl,place:FrogPlace.calendar,calendarDate:date,calendarLoading:busy,calendarError:errors.isNotEmpty,preferBody:true),
          IconButton(
              tooltip: 'Обновить',
              icon: const Icon(Icons.refresh),
              onPressed: busy ? null : () => load(force: true))
        ]),
        body: StudioHost(ctrl:ctrl,area:'section.${tile.name}.$tab',local:[for(final (i,t) in widget.tabs.indexed)if(i!=tab)StudioAction('tab.$i',t.label,()=>choose(i),priority:(i-tab).abs()==1?93:75)],child:RefreshIndicator(
            onRefresh: () => load(force: true),
            child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Row(children: [
                    Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: cs.secondary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                                color: cs.secondary.withValues(alpha: 0.28))),
                        child: Icon(widget.icon, size: 21, color: cs.secondary)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(ctrl.isDemo ? 'ДЕМОНСТРАЦИЯ' : 'МОЙ ДНЕВНИК',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                  color: cs.secondary)),
                          const SizedBox(height: 2),
                          StudioChromeText(ctrl, 'section-subtitle',
                              tile.name, tile.subtitle,
                              style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2)),
                        ])),
                  ]),
                  const SizedBox(height: 12),
                  if (widget.tabs.length > 1)
                    SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                                color: cs.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                    color: cs.outlineVariant.withValues(alpha: 0.5))),
                            child: Row(children: [
                              for (final (i, t) in widget.tabs.indexed)
                                Padding(
                                    padding: const EdgeInsets.only(right: 2),
                                    child: Material(
                                        color: tab == i
                                            ? cs.primary.withValues(alpha: 0.16)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(999),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                            onTap: () => choose(i),
                                            child: Padding(
                                                padding: const EdgeInsets
                                                    .symmetric(
                                                    horizontal: 13, vertical: 8),
                                                child: StudioChromeText(
                                                    ctrl, 'section-tab',
                                                    '${tile.name}/$i', t.label,
                                                    style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight: tab == i
                                                            ? FontWeight.w800
                                                            : FontWeight.w600,
                                                        color: tab == i
                                                            ? cs.primary
                                                            : cs.onSurfaceVariant))))),
                                )
                            ]))),
                  if (isExamTab)
                    Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                            padding: const EdgeInsets.only(top: 2, bottom: 2),
                            child: _SoftAction(
                                icon: Icons.event_available_rounded,
                                label: 'Добавить свой экзамен или событие',
                                color: cs.tertiary,
                                onTap: () => showCustomEventEditorSheet(
                                    context, ctrl,
                                    exam: true,
                                    initialDate: DateTime.now())))),
                  if (!calendar &&
                      !feeds.contains(MeshFeed.rankHistory) &&
                      (tile != SchoolTileId.classRating ||
                          (snapshot(MeshFeed.subjectRanks)?.records.isNotEmpty ??
                              false)))
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: TextField(
                            controller: search,
                            onChanged: (s) => setState(() => query = s),
                            decoration: InputDecoration(
                                labelText: tile == SchoolTileId.classRating
                                    ? 'Найти предмет'
                                    : 'Поиск в разделе',
                                prefixIcon: const Icon(Icons.search_rounded),
                                isDense: true))),
                  Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (tile == SchoolTileId.classRating)
                      ActionChip(
                          avatar: const Icon(Icons.calendar_month, size: 16),
                          shape: const StadiumBorder(),
                          side: BorderSide(
                              color: cs.outlineVariant.withValues(alpha: 0.7)),
                          backgroundColor: cs.surfaceContainerLow,
                          label: Text(MeshDateUtils.formatRuDate(
                              MeshDateUtils.toIsoDate(date))),
                          onPressed: () async {
                            final d = await showDatePicker(
                                context: context,
                                initialDate: date,
                                firstDate: DateTime(2014),
                                lastDate: DateTime.now());
                            if (d != null && mounted) {
                              date = d;
                              load();
                            }
                          }),
                    if (!calendar &&
                        years.isNotEmpty &&
                        (tile == SchoolTileId.finalMarks ||
                            tile == SchoolTileId.studentPortfolio))
                      _Picker('Учебный год', effectiveYear, years,
                          (v) => setState(() => year = v),
                          allowAll: tile != SchoolTileId.finalMarks),
                    if (!calendar && groups.isNotEmpty && !feeds.any(_byGroup))
                      _Picker(
                          feeds.contains(MeshFeed.news)
                              ? 'Канал'
                              : 'Категория / предмет',
                          group,
                          groups,
                          (v) => setState(() => group = v)),
                    if (feeds.any(_byGroup)) ...[
                      PopupMenuButton<int>(
                          tooltip: 'Учебная группа',
                          itemBuilder: (_) => [
                                for (final g in ctrl.activeChild?.groups ?? [])
                                  PopupMenuItem(
                                      value: g.id, child: Text(g.name))
                              ],
                          onSelected: (v) {
                            groupId = v;
                            load();
                          },
                          child: Container(
                              padding: const EdgeInsets.fromLTRB(11, 7, 8, 7),
                              decoration: BoxDecoration(
                                  color: cs.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                      color: cs.outlineVariant
                                          .withValues(alpha: 0.7))),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.school_outlined,
                                        size: 14, color: cs.onSurfaceVariant),
                                    const SizedBox(width: 6),
                                    ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(maxWidth: 190),
                                        child: Text(
                                            ctrl.activeChild?.groups
                                                    .where(
                                                        (g) => g.id == groupId)
                                                    .firstOrNull
                                                    ?.name ??
                                                'Выберите предмет',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700))),
                                    const SizedBox(width: 3),
                                    Icon(Icons.expand_more_rounded,
                                        size: 16, color: cs.onSurfaceVariant),
                                  ]))),
                      if (feeds.contains(MeshFeed.programs))
                        _Picker(
                            'Период',
                            phase,
                            const ['Пройденные', 'Предстоящие'],
                            (v) => setState(() => phase = v))
                    ],
                  ]),
                  if (busy)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                                minHeight: 3,
                                backgroundColor: cs.surfaceContainerLow,
                                color: cs.primary))),
                  if (errors.isNotEmpty)
                    Container(
                        margin: const EdgeInsets.only(top: 4, bottom: 6),
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                            color: cs.error.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: cs.error.withValues(alpha: 0.30))),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                  width: 32,
                                  height: 32,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      color: cs.error.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10)),
                                  child: Icon(Icons.cloud_off_rounded,
                                      size: 17, color: cs.error)),
                              const SizedBox(width: 11),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(
                                        partial
                                            ? 'Часть источников недоступна'
                                            : 'Источник недоступен',
                                        style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text([
                                      for (final e in errors.entries)
                                        [_sourceName(e.key), e.value]
                                            .where((s) => s.isNotEmpty)
                                            .join(': '),
                                      if (stale.isNotEmpty)
                                        'Сохранённые данные: ${MeshDateUtils.formatActualAsOf(DateTime.fromMillisecondsSinceEpoch(stale.first))}',
                                    ].toSet().join('\n'),
                                        style: TextStyle(
                                            fontSize: 12,
                                            height: 1.35,
                                            color: cs.onSurfaceVariant)),
                                  ])),
                            ])),
                  const SizedBox(height: 8),
                  if (calendar && query.isEmpty) const FrogCaption(place:FrogPlace.calendar),
                  if (calendar && rows.any((r) => r.kind == 'Год'))
                    _YearView(rows)
                  else if (tile == SchoolTileId.finalMarks && rows.isNotEmpty)
                    _FinalTable(rows)
                  else if (tile == SchoolTileId.classRating &&
                      tab == 1 &&
                      (rows.isNotEmpty || (!busy && errors.isEmpty)))
                    _RankHistory(rows, date)
                  else if (tile == SchoolTileId.classRating && tab == 0) ...[
                    if (snapshot(MeshFeed.ranking)?.records.firstOrNull
                        case final summary?)
                      ClassRankSummary(summary),
                    if (rankSubjects.isNotEmpty) ...[
                      Padding(
                          padding: const EdgeInsets.only(top: 18, bottom: 8),
                          child: Text('Места по предметам',
                              style: Theme.of(context).textTheme.titleMedium)),
                      ClassRankTiles(rankSubjects, compact: true),
                    ] else if (query.trim().isNotEmpty)
                      const ListTile(title: Text('Предметы не найдены')),
                  ] else
                    for (final r in rows)
                      _RecordCard(r,
                          icon: widget.icon,
                          ctrl: ctrl,
                          edit: r.kind == 'Личное событие'
                              ? () => showCustomEventEditorSheet(context, ctrl,
                                  existing: ctrl.customEvents
                                      .firstWhere((e) => e.id == r.reference))
                              : null),
                  if (!busy &&
                      rows.isEmpty &&
                      (tile != SchoolTileId.classRating ||
                          (tab == 0 && query.trim().isEmpty)) &&
                      errors.isEmpty &&
                      feeds.every((f) => snapshot(f) != null))
                    Container(
                        margin: const EdgeInsets.only(top: 14),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 28),
                        decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color:
                                    cs.outlineVariant.withValues(alpha: 0.55))),
                        child: Column(children: [
                          Container(
                              width: 56,
                              height: 56,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: cs.surfaceContainerHigh
                                      .withValues(alpha: 0.65),
                                  shape: BoxShape.circle),
                              child: Icon(widget.icon,
                                  size: 26,
                                  color: cs.onSurfaceVariant
                                      .withValues(alpha: 0.7))),
                          const SizedBox(height: 12),
                          Text(
                              query.isNotEmpty || group.isNotEmpty
                                  ? 'Ничего не найдено'
                                  : emptyBooks
                                      ? 'В МЭШ пока нет записей о выданных книгах'
                                      : '${widget.tabs[tab].label}: записей пока нет',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35))
                        ])),
                  if (pager &&
                      !busy &&
                      errors.isEmpty &&
                      (snapshot(feeds.first, page)?.records.length ?? 0) >= 30)
                    TextButton(
                        onPressed: () {
                          page++;
                          load(more: true);
                        },
                        child: const Text('Загрузить ещё')),
                  NativeWebFallbackFooter(ctrl: ctrl, url: tile.meshWebUrl!),
                ]))));
    if (!calendar || query.isNotEmpty) return pageWidget;
    return FrogRoamingBody(ctrl: ctrl, place: FrogPlace.calendar,
      calendarDate: date, calendarLoading: busy,
      calendarError: errors.isNotEmpty, child: pageWidget);
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/native_section.dart';
import '../../core/services/mesh_api_client.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';

part 'native_section_views.dart';

typedef _FeedTab = ({String label, List<MeshFeed> sources});

Future<void> openNativeSection(
        BuildContext context, AppController ctrl, SchoolTileId tile,
        {int initialTab = 0}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              if (!ctrl.isAuthenticated)
                return const Scaffold(
                    body: Center(child: Text('Требуется вход в МЭШ')));
              return KeyedSubtree(
                  key: ValueKey(
                      '${ctrl.session?.profileId}:${ctrl.activeChild?.id}'),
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
                    SchoolTileId.meshLibrary =>
                      MeshLibraryScreen(ctrl, initialTab: initialTab),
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
                sources: [MeshFeed.tests, MeshFeed.dayControls]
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

class MeshLibraryScreen extends _SectionScreen {
  MeshLibraryScreen(AppController c, {int initialTab = 0})
      : super(
            c,
            SchoolTileId.meshLibrary,
            Icons.auto_stories_outlined,
            const [
              (label: 'К урокам сегодня', sources: [MeshFeed.lessonMaterials]),
              (label: 'Каталог', sources: [MeshFeed.materials]),
              (label: 'Подборки', sources: [MeshFeed.compilations]),
              (label: 'Курсы', sources: [MeshFeed.courses]),
              (label: 'Тетради', sources: [MeshFeed.workbooks]),
              (label: 'История', sources: [MeshFeed.history])
            ],
            initialTab: initialTab);
}

class GamificationScreen extends _SectionScreen {
  GamificationScreen(AppController c)
      : super(c, SchoolTileId.gamification, Icons.diamond_outlined, const [
          (
            label: 'Баланс и место',
            sources: [MeshFeed.gameProfile, MeshFeed.gameRank]
          ),
          (label: 'Челленджи', sources: [MeshFeed.challenges]),
          (label: 'Награды', sources: [MeshFeed.prizes])
        ]);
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
        if (mounted && run == generation)
          errors[f] = e is MeshApiException && e.statusCode == 403
              ? 'Доступ ограничен для этой роли'
              : 'Не удалось обновить данные';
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
    final all = <SectionRecord>[
      for (final f in feeds)
        for (var p = 1; p <= page; p++)
          for (final r in snapshot(f, p)?.records ?? const <SectionRecord>[])
            if (relevant(f, r)) r,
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
            seen.add('${r.title}|${r.group}|${r.year}|${r.day}|${r.facts}'))
        .toList();
    if (tile == SchoolTileId.testAndExams ||
        tile == SchoolTileId.academicDebts ||
        feeds.contains(MeshFeed.events))
      rows.sort(
          (a, b) => tab == 1 ? b.day.compareTo(a.day) : a.day.compareTo(b.day));
    final last = feeds
        .map((f) => snapshot(f)?.savedAt)
        .whereType<int>()
        .toList()
      ..sort();
    final calendar = tile == SchoolTileId.yearCalendar && tab == 0;
    final todayLessons = feeds.contains(MeshFeed.lessonMaterials)
        ? ctrl.lessonsForDate(MeshDateUtils.toIsoDate(date))
        : null;
    final pager = feeds.length == 1 &&
        {
          MeshFeed.materials,
          MeshFeed.courses,
          MeshFeed.history,
          MeshFeed.news,
          MeshFeed.prizes,
          MeshFeed.challenges
        }.contains(feeds.first) &&
        !ctrl.isDemo;
    return Scaffold(
        appBar: AppBar(title: Text(tile.title), actions: [
          IconButton(
              tooltip: 'Обновить',
              icon: const Icon(Icons.refresh),
              onPressed: busy ? null : () => load(force: true))
        ]),
        body: RefreshIndicator(
            onRefresh: () => load(force: true),
            child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Text(ctrl.isDemo ? 'ДЕМОНСТРАЦИЯ' : 'МОЙ ДНЕВНИК',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: cs.primary, letterSpacing: 1.5)),
                  const SizedBox(height: 4),
                  Text(tile.subtitle,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  if (widget.tabs.length > 1)
                    SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final (i, t) in widget.tabs.indexed)
                            Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                    label: Text(t.label),
                                    selected: tab == i,
                                    onSelected: (_) => choose(i)))
                        ])),
                  if (!calendar)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: TextField(
                            controller: search,
                            onChanged: (s) => setState(() => query = s),
                            decoration: const InputDecoration(
                                labelText: 'Поиск в разделе',
                                prefixIcon: Icon(Icons.search),
                                isDense: true))),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    if (tile == SchoolTileId.classRating)
                      ActionChip(
                          avatar: const Icon(Icons.calendar_month, size: 16),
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
                          child: Chip(
                              label: Text(ctrl.activeChild?.groups
                                      .where((g) => g.id == groupId)
                                      .firstOrNull
                                      ?.name ??
                                  'Выберите предмет'),
                              avatar:
                                  const Icon(Icons.school_outlined, size: 15))),
                      if (feeds.contains(MeshFeed.programs))
                        _Picker(
                            'Период',
                            phase,
                            const ['Пройденные', 'Предстоящие'],
                            (v) => setState(() => phase = v))
                    ],
                  ]),
                  if (busy) const LinearProgressIndicator(minHeight: 2),
                  if (errors.isNotEmpty)
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.cloud_off_outlined),
                        title: Text(errors.values.toSet().join(' · ')),
                        subtitle: last.isEmpty
                            ? null
                            : Text(
                                'Сохранённые данные: ${MeshDateUtils.formatActualAsOf(DateTime.fromMillisecondsSinceEpoch(last.first))}'),
                        trailing: IconButton(
                            tooltip: 'Повторить',
                            icon: const Icon(Icons.refresh),
                            onPressed: () => load(force: true))),
                  if (todayLessons != null)
                    for (final l in todayLessons)
                      for (final m in l.materials)
                        if ('${l.subjectName} ${m.title}'
                                .toLowerCase()
                                .contains(query.toLowerCase()) &&
                            (group.isEmpty || group == l.subjectName))
                          Card(
                              child: ListTile(
                                  leading:
                                      const Icon(Icons.play_lesson_outlined),
                                  title: Text(m.title),
                                  subtitle: Text(l.subjectName),
                                  onTap: () => openCdzMaterial(context, ctrl,
                                      material: m, lessonToRefreshLrs: l))),
                  if (calendar && rows.any((r) => r.kind == 'Год'))
                    _YearView(rows)
                  else if (tile == SchoolTileId.finalMarks && rows.isNotEmpty)
                    _FinalTable(rows)
                  else if (tile == SchoolTileId.classRating && rows.isNotEmpty)
                    _RankView(rows)
                  else
                    for (final r in rows)
                      _RecordCard(r, icon: widget.icon, ctrl: ctrl),
                  if (!busy &&
                      rows.isEmpty &&
                      !(todayLessons?.any((l) => l.materials.isNotEmpty) ??
                          false) &&
                      errors.length < feeds.length)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Column(children: [
                          Icon(widget.icon, size: 32, color: cs.outline),
                          const SizedBox(height: 10),
                          Text(
                              query.isNotEmpty || group.isNotEmpty
                                  ? 'Ничего не найдено'
                                  : '${widget.tabs[tab].label}: записей пока нет',
                              textAlign: TextAlign.center)
                        ])),
                  if (pager &&
                      !busy &&
                      errors.isEmpty &&
                      (snapshot(feeds.first, page)?.records.length ?? 0) >=
                          (feeds.first == MeshFeed.prizes ||
                                  feeds.first == MeshFeed.challenges
                              ? 50
                              : 30))
                    TextButton(
                        onPressed: () {
                          page++;
                          load(more: true);
                        },
                        child: const Text('Загрузить ещё')),
                  NativeWebFallbackFooter(ctrl: ctrl, url: tile.meshWebUrl!),
                ])));
  }
}

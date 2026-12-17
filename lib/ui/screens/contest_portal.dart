part of 'olympiads_screen.dart';

/// The five portal views share the same catalog, dictionary labels and cached
/// results. Changing a filter is local; requesting the next page is explicit.
class ContestPortalScreen extends StatefulWidget {
  final AppController ctrl;
  const ContestPortalScreen({super.key, required this.ctrl});
  @override
  State<ContestPortalScreen> createState() => _ContestPortalState();
}

class _ContestPortalState extends State<ContestPortalScreen> {
  static const sections = [
    'Доступные сейчас',
    'Мои олимпиады и регистрации',
    'Предстоящие',
    'Результаты и архив',
    'Все олимпиады каталога'
  ];
  int view = 4;
  final search = TextEditingController();
  final filters = <String, String>{};
  bool checking = false, incomplete = false;
  final checked = <String>{};
  Future<void> checkRegistrations({bool force = false}) async {
    final ctrl = widget.ctrl;
    if (view != 1 || checking || ctrl.isDemo) return;
    if (force) checked.clear();
    final rows = ctrl.olympiads.catalogContests
        .where((c) => !checked.contains(c.contestId))
        .toList();
    if (rows.isEmpty) return;
    setState(() => checking = true);
    final ok = await ctrl.refreshContestRegistrations(rows);
    if (!mounted) return;
    setState(() {
      if (ok) checked.addAll(rows.map((r) => r.contestId));
      incomplete = !ok;
      checking = false;
    });
  }

  Future<void> refresh() async {
    await widget.ctrl.refreshOlympiads();
    if (mounted) await checkRegistrations(force: true);
  }

  Future<void> more() async {
    await widget.ctrl.loadMoreOlympiadCatalog();
    if (mounted) await checkRegistrations();
  }

  @override
  void initState() {
    super.initState();
    if (widget.ctrl.olympiads.syncedAtMs == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) refresh();
      });
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final ctrl = widget.ctrl,
            snap = ctrl.olympiads,
            dict = snap.dictionaries;
        final results = {
          for (final r in snap.buildUnifiedResults())
            r.contestId.isEmpty ? r.key : r.contestId: r
        };
        final catalog = {
          for (final r in results.entries)
            r.key: r.value.contest ??
                OlympiadContestItem(
                    contestId: r.key,
                    contestName: r.value.title,
                    startAt: r.value.dateIso,
                    source:
                        r.value.contestId.isEmpty ? 'portfolio' : 'constuweb',
                    statusCode: r.value.statusCode,
                    isMyContest: true),
          for (final d in snap.cachedDetails.values)
            for (final c in d.registrations) c.contestId: c,
          for (final c in snap.allMeshContests) c.contestId: c
        };
        final registered = {
          for (final c in snap.myContests) c.contestId,
          ...results.keys,
          for (final d in snap.cachedDetails.values) ...[
            if (d.participant?.didParticipate == true) d.contestId,
            for (final c in d.registrations) c.contestId
          ]
        };
        Map<String, List<String>> facets(OlympiadContestItem c) {
          final detail = snap.cachedDetails[c.contestId],
              r = results[c.contestId];
          final org = detail?.organizer ?? '';
          final parallels = dict.formatParallels(c.parallelIds);
          final titleClass =
              RegExp(r'(\d{1,2})\s*(?:кл\.|класс)', caseSensitive: false)
                  .firstMatch(c.contestName);
          return {
            'Предмет': [...c.subjectNames(dict), if (r != null) r.subject],
            'Этап': [c.stageLabel(dict), if (r != null) r.stage],
            'Класс': [
              for (final id in c.parallelIds) dict.parallelLabel(id),
              if (parallels.isEmpty && titleClass != null)
                dict.parallelLabel(titleClass[1]!)
            ],
            'Организатор': [
              if (org.isNotEmpty)
                org
              else if (r?.portfolioEvent?.organizators.isNotEmpty == true)
                r!.portfolioEvent!.organizators,
              c.organizerLabel
            ],
            'Статус': [c.statusLabel(), if (r != null) r.statusLabel],
            'Учебный год': [c.academicYear, if (r != null) r.academicYear],
          };
        }

        final options = <String, Set<String>>{
          'Предмет': {...dict.subjects.values},
          'Этап': {...dict.stages.values},
          'Класс': {...dict.parallels.values},
          'Организатор': {},
          'Статус': {},
          'Учебный год': {for (final y in dict.years) y.displayName}
        };
        final shown = <OlympiadContestItem>[];
        final q = search.text.trim().toLowerCase().replaceAll('ё', 'е');
        for (final c in catalog.values) {
          final f = facets(c);
          for (final e in f.entries) {
            options[e.key]!.addAll(e.value.where((s) => s.isNotEmpty));
          }
          final state = c.liveState();
          if (view == 0 &&
                  !OlympiadParsing.isTourActive(
                      startAt: c.startAt,
                      finishAt: c.finishAt,
                      statusCode: c.statusCode,
                      passingState: snap.cachedDetails[c.contestId]?.participant
                              ?.passingState ??
                          '') ||
              view == 1 &&
                  !registered.contains(c.contestId) &&
                  !c.isMyContest ||
              view == 2 && state != OlympiadLiveState.upcoming ||
              view == 3 &&
                  state != OlympiadLiveState.finished &&
                  !results.containsKey(c.contestId)) continue;
          if (filters.entries.any((e) => !f[e.key]!.contains(e.value)))
            continue;
          if (!'${c.contestName} ${f.values.expand((v) => v).join(' ')}'
              .toLowerCase()
              .replaceAll('ё', 'е')
              .contains(q)) continue;
          shown.add(c);
        }
        shown.sort((a, b) => view == 2 || view == 0
            ? a.startAt.compareTo(b.startAt)
            : b.startAt.compareTo(a.startAt));
        final cs = Theme.of(context).colorScheme;
        return Scaffold(
            appBar: AppBar(title: ChromeTitle(ctrl, 'portal', 'Портал олимпиад МЭШ')),
            body: RefreshIndicator(
                onRefresh: refresh,
                child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    itemCount: shown.length + 2,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        final tabItems = [
                          for (final (j, label) in sections.indexed)
                            Padding(
                                padding: const EdgeInsets.only(right: 2),
                                child: Material(
                                    color: j == view
                                        ? cs.primary.withValues(alpha: 0.16)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                        onTap: () {
                                          setState(() => view = j);
                                          checkRegistrations();
                                        },
                                        child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 13, vertical: 8),
                                            child: Text(label,
                                                style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: j == view
                                                        ? FontWeight.w800
                                                        : FontWeight.w600,
                                                    color: j == view
                                                        ? cs.primary
                                                        : cs.onSurfaceVariant))))))
                        ];
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Container(
                                    width: 42,
                                    height: 42,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                        color:
                                            cs.secondary.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(13),
                                        border: Border.all(
                                            color: cs.secondary
                                                .withValues(alpha: 0.28))),
                                    child: Icon(Icons.emoji_events_outlined,
                                        size: 21, color: cs.secondary)),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      const Text('Каталог и участие',
                                          style: TextStyle(
                                              fontSize: 19,
                                              fontWeight: FontWeight.w800,
                                              height: 1.2)),
                                      const SizedBox(height: 2),
                                      Text(
                                          'Найдено: ${shown.length} · портал олимпиад МЭШ',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: cs.onSurfaceVariant)),
                                    ])),
                              ]),
                              const SizedBox(height: 12),
                              SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                          color: cs.surfaceContainerLow,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                              color: cs.outlineVariant
                                                  .withValues(alpha: 0.5))),
                                      child: Row(children: tabItems))),
                              const SizedBox(height: 10),
                              TextField(
                                  controller: search,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                      prefixIcon: Icon(Icons.search_rounded),
                                      labelText: 'Название или предмет',
                                      isDense: true)),
                              const SizedBox(height: 6),
                              Wrap(spacing: 7, runSpacing: 6, children: [
                                for (final e in options.entries)
                                  PopupMenuButton<String>(
                                      tooltip: e.key,
                                      onSelected: (v) => setState(() {
                                            if (v.isEmpty) {
                                              filters.remove(e.key);
                                            } else {
                                              filters[e.key] = v;
                                            }
                                          }),
                                      itemBuilder: (_) => [
                                            const PopupMenuItem(
                                                value: '', child: Text('Все')),
                                            for (final v
                                                in e.value.toList()..sort())
                                              PopupMenuItem(
                                                  value: v, child: Text(v))
                                          ],
                                      child: Container(
                                          padding: const EdgeInsets.fromLTRB(
                                              11, 7, 8, 7),
                                          decoration: BoxDecoration(
                                              color: filters.containsKey(e.key)
                                                  ? cs.primary
                                                      .withValues(alpha: 0.14)
                                                  : cs.surfaceContainerLow,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                  color: filters
                                                          .containsKey(e.key)
                                                      ? cs.primary
                                                          .withValues(alpha: 0.45)
                                                      : cs.outlineVariant
                                                          .withValues(alpha: 0.7))),
                                          child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                            maxWidth: 170),
                                                    child: Text(
                                                        filters[e.key] ?? e.key,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: filters
                                                                    .containsKey(
                                                                        e.key)
                                                                ? cs.primary
                                                                : cs.onSurface))),
                                                const SizedBox(width: 3),
                                                Icon(Icons.expand_more_rounded,
                                                    size: 16,
                                                    color: filters
                                                            .containsKey(e.key)
                                                        ? cs.primary
                                                        : cs.onSurfaceVariant),
                                              ]))),
                                if (filters.isNotEmpty || q.isNotEmpty)
                                  TextButton(
                                      onPressed: () => setState(() {
                                            filters.clear();
                                            search.clear();
                                          }),
                                      child: const Text('Сбросить'))
                              ]),
                              if (view == 1 && incomplete)
                                Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: TextButton.icon(
                                        onPressed: checking
                                            ? null
                                            : () =>
                                                checkRegistrations(force: true),
                                        icon: const Icon(
                                            Icons.sync_problem_rounded,
                                            size: 17),
                                        label: const Text(
                                            'Не все регистрации получены · повторить'))),
                              if (ctrl.isOlympiadsLoading || checking)
                                Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: ClipRRect(
                                        borderRadius: BorderRadius.circular(999),
                                        child: LinearProgressIndicator(
                                            minHeight: 3,
                                            backgroundColor:
                                                cs.surfaceContainerLow,
                                            color: cs.primary))),
                              if (ctrl.isOfflineBanner ||
                                  ctrl.olympiadsError != null)
                                Container(
                                    margin: const EdgeInsets.only(top: 8),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                        color: cs.secondary
                                            .withValues(alpha: 0.10),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                            color: cs.secondary
                                                .withValues(alpha: 0.30))),
                                    child: Row(children: [
                                      Icon(Icons.cloud_off_rounded,
                                          size: 18, color: cs.secondary),
                                      const SizedBox(width: 10),
                                      Expanded(
                                          child: Text(
                                              ctrl.olympiadsError ??
                                                  'Без сети · сохранённый каталог',
                                              style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.3))),
                                    ])),
                              if (shown.isEmpty &&
                                  !ctrl.isOlympiadsLoading &&
                                  !checking)
                                Container(
                                    margin: const EdgeInsets.only(top: 12),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 18, vertical: 24),
                                    decoration: BoxDecoration(
                                        color: cs.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                            color: cs.outlineVariant
                                                .withValues(alpha: 0.55))),
                                    child: Column(children: [
                                      Container(
                                          width: 52,
                                          height: 52,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              color: cs.surfaceContainerHigh
                                                  .withValues(alpha: 0.65),
                                              shape: BoxShape.circle),
                                          child: Icon(
                                              Icons.school_outlined,
                                              size: 25,
                                              color: cs.onSurfaceVariant
                                                  .withValues(alpha: 0.7))),
                                      const SizedBox(height: 10),
                                      const Text(
                                          'В этом разделе пока нет олимпиад с такими условиями.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              height: 1.35)),
                                    ])),
                            ]);
                      }
                      if (i > shown.length)
                        return Column(children: [
                          if (ctrl.canLoadMoreOlympiadCatalog)
                            Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: SizedBox(
                                    width: double.infinity,
                                    child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                            minimumSize:
                                                const Size.fromHeight(46),
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14))),
                                        onPressed: checking ||
                                                ctrl.isLoadingMoreCatalog
                                            ? null
                                            : more,
                                        child: Text(
                                            'Загрузить ещё · ${snap.catalogContests.length} из ${snap.catalogTotal}')))),
                          NativeWebFallbackFooter(
                              ctrl: ctrl,
                              url: 'https://school.mos.ru/contests',
                              label: 'Открыть на портале МЭШ (веб-версия)')
                        ]);
                      final c = shown[i - 1], r = results[c.contestId];
                      final meta = [
                        c.statusLabel(),
                        c.primarySubject(dict),
                        c.dateRangeLabel,
                        if (r?.scoreLabel.isNotEmpty == true)
                          '${r!.scoreLabel} баллов'
                      ].where((s) => s.isNotEmpty).join(' · ');
                      return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Card(
                              margin: EdgeInsets.zero,
                              color: cs.surfaceContainerLow,
                              clipBehavior: Clip.antiAlias,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  side: BorderSide(
                                      color: cs.outlineVariant
                                          .withValues(alpha: 0.55))),
                              child: InkWell(
                                  onTap: () => showOlympiadDetailSheet(
                                      context, ctrl,
                                      contest: c,
                                      unifiedResult: r,
                                      resultPage: view == 3),
                                  child: Padding(
                                      padding: const EdgeInsets.all(13),
                                      child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                                width: 38,
                                                height: 38,
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(
                                                    color: cs.primary
                                                        .withValues(
                                                            alpha: 0.13),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12)),
                                                child: Icon(
                                                    view == 3
                                                        ? Icons
                                                            .emoji_events_rounded
                                                        : Icons.school_outlined,
                                                    size: 20,
                                                    color: cs.primary)),
                                            const SizedBox(width: 12),
                                            Expanded(
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                  Text(c.contestName,
                                                      style: const TextStyle(
                                                          fontSize: 14.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          height: 1.25)),
                                                  if (meta.isNotEmpty) ...[
                                                    const SizedBox(height: 5),
                                                    Text(meta,
                                                        style: TextStyle(
                                                            fontSize: 12,
                                                            height: 1.35,
                                                            color: cs
                                                                .onSurfaceVariant)),
                                                  ],
                                                ])),
                                            const SizedBox(width: 6),
                                            Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 6),
                                                child: Icon(
                                                    Icons.chevron_right_rounded,
                                                    size: 20,
                                                    color: cs.onSurfaceVariant)),
                                          ])))));
                    })));
      });
}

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
                      if (i == 0)
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Каталог и участие',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall),
                              const SizedBox(height: 8),
                              Wrap(spacing: 6, children: [
                                for (final (j, label) in sections.indexed)
                                  ChoiceChip(
                                      label: Text(label),
                                      selected: j == view,
                                      onSelected: (_) {
                                        setState(() => view = j);
                                        checkRegistrations();
                                      })
                              ]),
                              const SizedBox(height: 10),
                              TextField(
                                  controller: search,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                      prefixIcon: Icon(Icons.search),
                                      labelText: 'Название или предмет')),
                              Wrap(spacing: 6, children: [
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
                                      child: Chip(
                                          label: Text(filters[e.key] ?? e.key),
                                          avatar: const Icon(Icons.expand_more,
                                              size: 16))),
                                if (filters.isNotEmpty || q.isNotEmpty)
                                  TextButton(
                                      onPressed: () => setState(() {
                                            filters.clear();
                                            search.clear();
                                          }),
                                      child: const Text('Сбросить'))
                              ]),
                              if (view == 1 && incomplete)
                                TextButton(
                                    onPressed: checking
                                        ? null
                                        : () => checkRegistrations(force: true),
                                    child: const Text(
                                        'Не все регистрации получены · повторить')),
                              if (ctrl.isOlympiadsLoading || checking)
                                const LinearProgressIndicator(),
                              if (ctrl.isOfflineBanner ||
                                  ctrl.olympiadsError != null)
                                Text(ctrl.olympiadsError ??
                                    'Без сети · сохранённый каталог'),
                              if (shown.isEmpty &&
                                  !ctrl.isOlympiadsLoading &&
                                  !checking)
                                const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 24),
                                    child: Text(
                                        'В этом разделе пока нет олимпиад с такими условиями.')),
                            ]);
                      if (i > shown.length)
                        return Column(children: [
                          if (ctrl.canLoadMoreOlympiadCatalog)
                            OutlinedButton(
                                onPressed: checking || ctrl.isLoadingMoreCatalog
                                    ? null
                                    : more,
                                child: Text(
                                    'Загрузить ещё · ${snap.catalogContests.length} из ${snap.catalogTotal}')),
                          NativeWebFallbackFooter(
                              ctrl: ctrl,
                              url: 'https://school.mos.ru/contests',
                              label: 'Открыть на портале МЭШ (веб-версия)')
                        ]);
                      final c = shown[i - 1], r = results[c.contestId];
                      return Card(
                          child: ListTile(
                              contentPadding: const EdgeInsets.all(14),
                              leading: Icon(
                                  view == 3
                                      ? Icons.emoji_events_outlined
                                      : Icons.school_outlined,
                                  color: cs.primary),
                              title: Text(c.contestName),
                              subtitle: Text([
                                c.statusLabel(),
                                c.primarySubject(dict),
                                c.dateRangeLabel,
                                if (r?.scoreLabel.isNotEmpty == true)
                                  '${r!.scoreLabel} баллов'
                              ].where((s) => s.isNotEmpty).join(' · ')),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => showOlympiadDetailSheet(
                                  context, ctrl,
                                  contest: c,
                                  unifiedResult: r,
                                  resultPage: view == 3)));
                    })));
      });
}

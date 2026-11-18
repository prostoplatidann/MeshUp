import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/virtual_marks_math.dart';
import '../../state/app_controller.dart';
import '../widgets/mark_badge.dart';
import '../widgets/mark_detail_sheet.dart';

enum _MarksTabMode { bySubject, byDate }

class MarksScreen extends StatefulWidget {
  final AppController ctrl;
  final VoidCallback onOpenSettings;

  const MarksScreen({
    super.key,
    required this.ctrl,
    required this.onOpenSettings,
  });

  @override
  State<MarksScreen> createState() => _MarksScreenState();
}

class _MarksScreenState extends State<MarksScreen> {
  static const String _periodCurrent = '__current__';
  static const String _periodAll = '__all__';

  _MarksTabMode _mode = _MarksTabMode.bySubject;
  String _selectedPeriodKey = _periodCurrent;
  final Set<int> _expandedCalculatorSubjects = {};
  int _selectedVirtualWeight = 1; // Strictly integer 1..5 (no 1.5!)

  List<String> _collectPeriodTitles(List<SubjectMarksSummary> subjects) {
    final ordered = <String, String>{};
    for (final s in subjects) {
      for (final p in s.periods) {
        if (p.title.isEmpty) continue;
        final existing = ordered[p.title];
        if (existing == null ||
            (p.startIso.isNotEmpty && p.startIso.compareTo(existing) < 0)) {
          ordered[p.title] = p.startIso;
        }
      }
    }
    final entries = ordered.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return entries.map((e) => e.key).toList();
  }

  /// Resolves the chronological marks list + period metadata for [subj] under [_selectedPeriodKey].
  ({
    List<MarkItem> marks,
    String subtitle,
    double serverAvg,
    String? fixedMark,
    String trend,
  }) _resolveSubjectView(SubjectMarksSummary subj) {
    if (_selectedPeriodKey == _periodAll) {
      final all = subj.allChronologicalMarks;
      return (
        marks: all,
        subtitle: 'За весь год',
        serverAvg: subj.serverAverage,
        fixedMark: subj.yearMark ?? subj.finalMark,
        trend: subj.dynamicTrend,
      );
    }

    if (_selectedPeriodKey != _periodCurrent && subj.periods.isNotEmpty) {
      for (final p in subj.periods) {
        if (p.title == _selectedPeriodKey) {
          final sorted = List<MarkItem>.from(p.marks)
            ..sort(MarkItem.compareChronological);
          return (
            marks: sorted,
            subtitle: p.title,
            serverAvg: p.average,
            fixedMark: p.fixedValue,
            trend: p.dynamicTrend,
          );
        }
      }
      return (
        marks: const <MarkItem>[],
        subtitle: _selectedPeriodKey,
        serverAvg: 0.0,
        fixedMark: null,
        trend: '',
      );
    }

    final current = subj.activePeriod();
    final raw = (current != null && current.marks.isNotEmpty)
        ? current.marks
        : subj.marks;
    final sorted = List<MarkItem>.from(raw)..sort(MarkItem.compareChronological);
    return (
      marks: sorted,
      subtitle: current?.title ?? '',
      serverAvg: current != null && current.average > 0
          ? current.average
          : subj.serverAverage,
      fixedMark: current?.fixedValue ?? subj.finalMark,
      trend: current?.dynamicTrend.isNotEmpty == true
          ? current!.dynamicTrend
          : subj.dynamicTrend,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    final subjects = List<SubjectMarksSummary>.from(ctrl.subjects)
      ..sort((a, b) => a.subjectName.compareTo(b.subjectName));

    final periodTitles = _collectPeriodTitles(subjects);
    if (_selectedPeriodKey != _periodCurrent &&
        _selectedPeriodKey != _periodAll &&
        !periodTitles.contains(_selectedPeriodKey)) {
      _selectedPeriodKey = _periodCurrent;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Оценки',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (ctrl.hasAnyVirtualMarks)
            TextButton(
              onPressed: ctrl.clearAllVirtualMarks,
              child: const Text('Сбросить вирт.'),
            ),
          IconButton(
            tooltip: s.colorizeMarks
                ? 'Выключить цветную подсветку оценок'
                : 'Включить цветную подсветку оценок',
            icon: Icon(
              s.colorizeMarks
                  ? Icons.palette_rounded
                  : Icons.palette_outlined,
              color: s.colorizeMarks ? cs.primary : cs.onSurfaceVariant,
            ),
            onPressed: () {
              final next = !s.colorizeMarks;
              ctrl.updateSettings(s.copyWith(colorizeMarks: next));
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    duration: const Duration(seconds: 2),
                    content: Text(
                      next
                          ? 'Цветная подсветка оценок включена'
                          : 'Подсветка оценок выключена (как в оригинальном МЭШ)',
                    ),
                  ),
                );
            },
          ),
          IconButton(
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Official «Дневник МЭШ» dual-mode switch: По предметам | По датам
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: cs.outline, width: 1)),
            ),
            child: SegmentedButton<_MarksTabMode>(
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
              ),
              segments: const [
                ButtonSegment(
                  value: _MarksTabMode.bySubject,
                  label: Text('По предметам'),
                ),
                ButtonSegment(
                  value: _MarksTabMode.byDate,
                  label: Text('По датам'),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (sel) {
                if (sel.isNotEmpty) setState(() => _mode = sel.first);
              },
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ctrl.refreshAll(),
              child: _mode == _MarksTabMode.bySubject
                  ? _buildBySubjectList(context, subjects, periodTitles)
                  : _buildByDateList(context, subjects),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBySubjectList(
    BuildContext context,
    List<SubjectMarksSummary> subjects,
    List<String> periodTitles,
  ) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    final pad = s.compactCards ? 11.0 : 14.0;

    final resolvedList =
        subjects.map((subj) => (subj: subj, view: _resolveSubjectView(subj))).toList();

    final allReal = resolvedList.expand((e) => e.view.marks).toList();
    final allVirtual =
        subjects.expand((subj) => ctrl.virtualMarksFor(subj.subjectId)).toList();

    final baseOverall = VirtualMarksMath.computeStats(
      allReal,
      weighted: s.showWeightedGpa,
    );
    final liveOverall = VirtualMarksMath.computeStats(
      allReal,
      virtualMarks: allVirtual,
      weighted: s.showWeightedGpa,
    );
    final overallDisplay = liveOverall.average > 0
        ? liveOverall.average
        : _fallbackOverall(resolvedList.map((e) => e.view.serverAvg).toList());

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
      children: [
        if (periodTitles.length > 1) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                _periodChip(_periodCurrent, 'Текущий'),
                ...periodTitles.map(
                  (t) => Padding(
                    padding: const EdgeInsets.only(left: 7),
                    child: _periodChip(t, t),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 7),
                  child: _periodChip(_periodAll, 'Весь год'),
                ),
              ],
            ),
          ),
        ],

        // Overall GPA summary card
        Card(
          child: Padding(
            padding: EdgeInsets.all(pad),
            child: Row(
              children: [
                AveragePillBadge(
                  average: overallDisplay,
                  colorizeAverages: s.colorizeAverages,
                  large: true,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Средний балл',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          MeshDateUtils.pluralMarks(baseOverall.countedCount),
                          s.showWeightedGpa ? 'с весом' : 'без веса',
                          if (allVirtual.isNotEmpty && baseOverall.average > 0)
                            'было ${baseOverall.average.toStringAsFixed(2)}',
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 6,
                        children: [
                          FilterChip(
                            visualDensity: VisualDensity.compact,
                            selected: s.showWeightedGpa,
                            label: const Text(
                              'С весом',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            onSelected: (v) => ctrl.updateSettings(
                              s.copyWith(showWeightedGpa: v),
                            ),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(Icons.tune_rounded, size: 14),
                            label: Text(
                              'Цель ${s.targetGpa.toStringAsFixed(2)}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            onPressed: widget.onOpenSettings,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        if (resolvedList.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: [
                Icon(
                  Icons.star_border_rounded,
                  size: 52,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Оценок пока нет',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          )
        else
          ...resolvedList.map((entry) {
            final subj = entry.subj;
            final view = entry.view;
            final chronoMarks = view.marks;
            final vList = ctrl.virtualMarksFor(subj.subjectId);

            final realStats = VirtualMarksMath.computeStats(
              chronoMarks,
              weighted: s.showWeightedGpa,
            );
            final virtStats = VirtualMarksMath.computeStats(
              chronoMarks,
              virtualMarks: vList,
              weighted: s.showWeightedGpa,
            );

            final baseAvg = realStats.average > 0
                ? realStats.average
                : view.serverAvg;
            final currAvg = vList.isNotEmpty ? virtStats.average : baseAvg;
            final delta =
                vList.isNotEmpty && baseAvg > 0 ? currAvg - baseAvg : 0.0;
            final activeStats = vList.isNotEmpty ? virtStats : realStats;
            final fivesNeeded = VirtualMarksMath.fivesNeededForTarget(
              activeStats,
              s.targetGpa,
            );
            final calcOpen =
                _expandedCalculatorSubjects.contains(subj.subjectId);

            return Padding(
              padding: EdgeInsets.only(bottom: s.compactCards ? 8 : 10),
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Subject header row (tap title to open full subject period & chronological view)
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () =>
                                  _showSubjectDetailSheet(context, subj),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    subj.subjectName,
                                    style: TextStyle(
                                      fontSize: s.compactCards ? 15 : 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (view.subtitle.isNotEmpty ||
                                      view.fixedMark != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        if (view.subtitle.isNotEmpty)
                                          view.subtitle,
                                        if (chronoMarks.isNotEmpty)
                                          MeshDateUtils.pluralMarks(
                                              chronoMarks.length),
                                        if (view.fixedMark != null)
                                          'Итог: ${view.fixedMark}',
                                      ].join(' · '),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (vList.isNotEmpty && baseAvg > 0) ...[
                            Text(
                              baseAvg.toStringAsFixed(2),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: cs.onSurfaceVariant,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 13,
                              color: cs.secondary,
                            ),
                            const SizedBox(width: 4),
                          ],
                          AveragePillBadge(
                            average: currAvg,
                            fallbackText: view.fixedMark,
                            dynamicTrend:
                                vList.isEmpty ? view.trend : '',
                            colorizeAverages: s.colorizeAverages,
                          ),
                          if (s.virtualMarksEnabled) ...[
                            const SizedBox(width: 2),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Виртуальные оценки',
                              icon: Icon(
                                calcOpen
                                    ? Icons.expand_less_rounded
                                    : Icons.add_circle_outline_rounded,
                                size: 21,
                                color: calcOpen || vList.isNotEmpty
                                    ? cs.secondary
                                    : cs.onSurfaceVariant,
                              ),
                              onPressed: () {
                                setState(() {
                                  if (calcOpen) {
                                    _expandedCalculatorSubjects
                                        .remove(subj.subjectId);
                                  } else {
                                    _expandedCalculatorSubjects
                                        .add(subj.subjectId);
                                  }
                                });
                              },
                            ),
                          ],
                        ],
                      ),

                      if (delta.abs() >= 0.01) ...[
                        const SizedBox(height: 4),
                        Text(
                          'С виртуальными: ${delta > 0 ? '+' : ''}${delta.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: delta >= 0 ? MeshTheme.markFive : cs.error,
                          ),
                        ),
                      ],

                      // Strict chronological left-to-right marks row (oldest -> newest)
                      if (chronoMarks.isNotEmpty || vList.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ...chronoMarks.map(
                              (m) => MarkTileBadge(
                                mark: m,
                                settings: s,
                                size: s.compactCards ? 34 : 38,
                                onTap: () =>
                                    showMarkDetailSheet(context, ctrl, m),
                              ),
                            ),
                            ...List.generate(vList.length, (i) {
                              return VirtualMarkTileBadge(
                                entry: vList[i],
                                showUnitWeight: s.showUnitWeight,
                                size: s.compactCards ? 34 : 38,
                                onRemove: () => ctrl.removeVirtualMarkAt(
                                  subj.subjectId,
                                  i,
                                ),
                              );
                            }),
                          ],
                        ),
                      ],

                      // Official MESH-style goal progress bar below marks
                      if (s.showGoalProgress &&
                          currAvg > 0 &&
                          activeStats.countedCount > 0) ...[
                        const SizedBox(height: 10),
                        _GoalProgressRow(
                          currentAvg: currAvg,
                          targetGpa: s.targetGpa,
                          fivesNeeded: fivesNeeded,
                          colorize: s.colorizeAverages,
                        ),
                      ],

                      // Inline virtual marks calculator (integer weights 1..5 ONLY — never 1.5!)
                      if (calcOpen && s.virtualMarksEnabled) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: cs.outline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'Виртуальная оценка (вес ×$_selectedVirtualWeight)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (vList.isNotEmpty)
                                    InkWell(
                                      onTap: () =>
                                          ctrl.clearVirtualMarksForSubject(
                                        subj.subjectId,
                                      ),
                                      child: Text(
                                        'Сбросить',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: cs.primary,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [2, 3, 4, 5].map((val) {
                                  return Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      child: FilledButton.tonal(
                                        style: FilledButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                        onPressed: () => ctrl.addVirtualMark(
                                          subj.subjectId,
                                          val,
                                          weight: _selectedVirtualWeight,
                                        ),
                                        child: Text(
                                          '+$val',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Text(
                                    'Вес:',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: VirtualMarksMath
                                            .availableWeights
                                            .map((w) {
                                          final selected =
                                              _selectedVirtualWeight == w;
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              right: 6,
                                            ),
                                            child: ChoiceChip(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              label: Text(
                                                '×$w',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              selected: selected,
                                              onSelected: (_) => setState(
                                                () =>
                                                    _selectedVirtualWeight = w,
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  /// «По датам» feed matching official «Дневник МЭШ»: marks grouped by lesson date.
  Widget _buildByDateList(
    BuildContext context,
    List<SubjectMarksSummary> subjects,
  ) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final s = ctrl.settings;

    final all = subjects.expand((subj) => subj.allChronologicalMarks).toList();
    if (all.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 64),
        children: [
          Icon(
            Icons.history_rounded,
            size: 50,
            color: cs.onSurfaceVariant.withValues(alpha: 0.55),
          ),
          const SizedBox(height: 12),
          const Text(
            'История оценок пуста',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
          ),
        ],
      );
    }

    final byDate = <String, List<MarkItem>>{};
    for (final m in all) {
      final key = m.date.isNotEmpty
          ? MeshDateUtils.normalizeIsoDate(m.date)
          : 'Без даты';
      byDate.putIfAbsent(key, () => []).add(m);
    }
    for (final list in byDate.values) {
      list.sort(MarkItem.compareChronological);
    }
    // Newest day at top for convenient recent-grade check
    final days = byDate.keys.toList()..sort((a, b) => b.compareTo(a));

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      itemCount: days.length,
      itemBuilder: (ctx, idx) {
        final dayIso = days[idx];
        final dayMarks = byDate[dayIso]!;
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  dayIso == 'Без даты'
                      ? dayIso
                      : MeshDateUtils.formatIsoDayHeader(dayIso),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              Card(
                child: Column(
                  children: List.generate(dayMarks.length, (i) {
                    final m = dayMarks[i];
                    return Column(
                      children: [
                        if (i > 0) Divider(height: 1, color: cs.outlineVariant),
                        ListTile(
                          dense: s.compactCards,
                          onTap: () => showMarkDetailSheet(context, ctrl, m),
                          title: Text(
                            m.subjectName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                          subtitle: m.controlFormName.isNotEmpty ||
                                  m.comment.isNotEmpty
                              ? Text(
                                  [
                                    if (m.controlFormName.isNotEmpty)
                                      m.controlFormName,
                                    if (m.comment.isNotEmpty) m.comment,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                )
                              : null,
                          trailing: MarkTileBadge(
                            mark: m,
                            settings: s,
                            size: 38,
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showSubjectDetailSheet(BuildContext context, SubjectMarksSummary subj) {
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final periods = subj.periods.isNotEmpty
            ? subj.periods
            : [
                SubjectPeriodInfo(
                  title: 'Оценки по предмету',
                  average: subj.serverAverage,
                  fixedValue: subj.finalMark,
                  marks: List<MarkItem>.from(subj.marks)
                    ..sort(MarkItem.compareChronological),
                ),
              ];

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: cs.outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  subj.subjectName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (subj.yearMark != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Годовая оценка: ${subj.yearMark}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: cs.primary,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ...periods.map((p) {
                  final sorted = List<MarkItem>.from(p.marks)
                    ..sort(MarkItem.compareChronological);
                  final stats = VirtualMarksMath.computeStats(
                    sorted,
                    weighted: s.showWeightedGpa,
                  );
                  final avg = stats.average > 0 ? stats.average : p.average;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: cs.outline),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.title.isNotEmpty ? p.title : 'Период',
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (p.dateRangeLabel.isNotEmpty)
                                      Text(
                                        p.dateRangeLabel,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (p.fixedValue != null) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: MeshTheme.markFive
                                        .withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Text(
                                    'Итог ${p.fixedValue}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: MeshTheme.markFive,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              AveragePillBadge(
                                average: avg,
                                dynamicTrend: p.dynamicTrend,
                                colorizeAverages: s.colorizeAverages,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (sorted.isEmpty)
                            Text(
                              'Оценок в этом периоде нет',
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                              ),
                            )
                          else
                            ...sorted.map(
                              (m) => Padding(
                                padding: const EdgeInsets.only(top: 7),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () =>
                                      showMarkDetailSheet(context, ctrl, m),
                                  child: Row(
                                    children: [
                                      MarkTileBadge(
                                        mark: m,
                                        settings: s,
                                        size: 36,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              m.controlFormName.isNotEmpty
                                                  ? m.controlFormName
                                                  : 'Оценка за урок',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            Text(
                                              [
                                                if (m.date.isNotEmpty)
                                                  MeshDateUtils.formatRuDate(
                                                      m.date),
                                                'вес ×${m.weight}',
                                                if (m.comment.isNotEmpty)
                                                  m.comment,
                                              ].join(' · '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 18,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            );
          },
        );
      },
    );
  }

  Widget _periodChip(String key, String label) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      selected: _selectedPeriodKey == key,
      onSelected: (_) => setState(() => _selectedPeriodKey = key),
    );
  }

  double _fallbackOverall(List<double> serverAvgs) {
    final valid = serverAvgs.where((a) => a > 0).toList();
    if (valid.isEmpty) return 0.0;
    return VirtualMarksMath.round2(
      valid.reduce((a, b) => a + b) / valid.length,
    );
  }
}

class _GoalProgressRow extends StatelessWidget {
  final double currentAvg;
  final double targetGpa;
  final int? fivesNeeded;
  final bool colorize;

  const _GoalProgressRow({
    required this.currentAvg,
    required this.targetGpa,
    required this.fivesNeeded,
    required this.colorize,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reached = fivesNeeded == 0 || currentAvg >= targetGpa - 1e-9;
    final progress =
        VirtualMarksMath.progressTowardsTarget(currentAvg, targetGpa);
    final barColor = colorize
        ? (reached ? MeshTheme.markFive : cs.primary)
        : cs.onSurfaceVariant;

    String caption;
    if (reached) {
      caption = 'цель достигнута';
    } else if (fivesNeeded != null && fivesNeeded! > 0) {
      caption =
          'ещё ${MeshDateUtils.pluralFives(fivesNeeded!)} (×1) до ${targetGpa.toStringAsFixed(2)}';
    } else {
      caption = 'цель ${targetGpa.toStringAsFixed(2)}';
    }

    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: cs.surfaceContainerHigh,
              color: barColor,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          caption,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: reached ? FontWeight.w600 : FontWeight.w500,
            color: reached && colorize
                ? MeshTheme.markFive
                : cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'native_sections.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/virtual_marks_math.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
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
  bool _filterDatesByWeek = false;
  DateTime _dateWeekMonday = MeshDateUtils.mondayOf(DateTime.now());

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
    bool isYearFinal,
    String trend,
  }) _resolveSubjectView(SubjectMarksSummary subj) {
    if (_selectedPeriodKey == _periodAll) {
      final all = subj.allChronologicalMarks;
      final yearVal = (subj.yearMark != null && subj.yearMark!.trim().isNotEmpty)
          ? subj.yearMark!.trim()
          : null;
      return (
        marks: all,
        subtitle: 'За весь год',
        serverAvg: subj.serverAverage,
        fixedMark: yearVal,
        isYearFinal: yearVal != null,
        trend: subj.dynamicTrend,
      );
    }

    if (_selectedPeriodKey != _periodCurrent && subj.periods.isNotEmpty) {
      for (final p in subj.periods) {
        if (p.title == _selectedPeriodKey) {
          final sorted = List<MarkItem>.from(p.marks)
            ..sort(MarkItem.compareChronological);
          final fixed = (p.fixedValue != null && p.fixedValue!.trim().isNotEmpty)
              ? p.fixedValue!.trim()
              : null;
          return (
            marks: sorted,
            subtitle: p.title,
            serverAvg: p.average,
            fixedMark: fixed,
            isYearFinal: false,
            trend: p.dynamicTrend,
          );
        }
      }
      return (
        marks: const <MarkItem>[],
        subtitle: _selectedPeriodKey,
        serverAvg: 0.0,
        fixedMark: null,
        isYearFinal: false,
        trend: '',
      );
    }

    // Active period: strictly isolate this period's own marks, GPA & final mark
    // so a newly started trimester cleanly shows «нет оценок» until marks arrive.
    if (subj.periods.isNotEmpty) {
      final current = subj.activePeriod()!;
      final sorted = List<MarkItem>.from(current.marks)
        ..sort(MarkItem.compareChronological);
      final fixed =
          (current.fixedValue != null && current.fixedValue!.trim().isNotEmpty)
              ? current.fixedValue!.trim()
              : null;
      return (
        marks: sorted,
        subtitle: current.title,
        serverAvg: sorted.isNotEmpty ? current.average : 0.0,
        fixedMark: fixed,
        isYearFinal: false,
        trend: current.dynamicTrend,
      );
    }

    final sorted = List<MarkItem>.from(subj.marks)
      ..sort(MarkItem.compareChronological);
    final fixed = (subj.finalMark != null && subj.finalMark!.trim().isNotEmpty)
        ? subj.finalMark!.trim()
        : null;
    return (
      marks: sorted,
      subtitle: '',
      serverAvg: subj.serverAverage,
      fixedMark: fixed,
      isYearFinal: false,
      trend: subj.dynamicTrend,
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

        // Optional MESH extras (disabled by default) + Final Marks summary banner
        if (s.isMeshExtraEnabled(MeshExtraShortcut.marksWorkbooks)) ...[
          _MarksShortcutCard(
            icon: Icons.auto_stories_rounded,
            title: 'Электронные тетради',
            subtitle: 'Курсы и рабочие тетради Библиотеки МЭШ',
            onTap: () => openNativeSection(
                context, ctrl, SchoolTileId.meshLibrary,
                initialTab: 4),
          ),
          const SizedBox(height: 8),
        ],
        if (s.isMeshExtraEnabled(MeshExtraShortcut.marksRating)) ...[
          _MarksShortcutCard(
            icon: Icons.leaderboard_rounded,
            title: 'Рейтинг в классе',
            subtitle: 'Общий рейтинг и место по предметам',
            onTap: () =>
                openNativeSection(context, ctrl, SchoolTileId.classRating),
          ),
          const SizedBox(height: 8),
        ],
        if (s.isMeshExtraEnabled(MeshExtraShortcut.marksExamsDebts)) ...[
          _MarksShortcutCard(
            icon: Icons.assignment_turned_in_outlined,
            title: 'Контрольные, экзамены и навыки',
            subtitle: 'График контрольных, диагностик и освоенных умений',
            onTap: () =>
                openNativeSection(context, ctrl, SchoolTileId.testAndExams),
          ),
          const SizedBox(height: 8),
        ],
        if (s.showFinalMarksBanner && resolvedList.isNotEmpty) ...[
          _MarksShortcutCard(
            icon: Icons.verified_outlined,
            title: 'Итоговые оценки',
            subtitle: subjects.any((x) => x.hasAnyFinalMark)
                ? 'Выставленные триместровые и годовые оценки'
                : 'Сводная таблица по учебным периодам',
            onTap: () =>
                openNativeSection(context, ctrl, SchoolTileId.finalMarks),
          ),
          const SizedBox(height: 10),
        ],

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
            final hasFinalMark =
                view.fixedMark != null && view.fixedMark!.trim().isNotEmpty;
            final showFinalRight =
                hasFinalMark && s.preferFinalMarkInSubjectCard && vList.isEmpty;
            final hasNoMarksYet =
                !hasFinalMark &&
                vList.isEmpty &&
                realStats.countedCount == 0 &&
                chronoMarks.isEmpty;

            // Attestation status (only for active/single periods without a posted final mark)
            final AttestationStatus? attStatus = (s.showAttestationCounter &&
                    !hasFinalMark &&
                    _selectedPeriodKey != _periodAll)
                ? s.evaluateAttestation(
                    subjectName: subj.subjectName,
                    gradedMarksCount: realStats.countedCount,
                    weeklyHours: ctrl.estimateWeeklyHours(subj.subjectName),
                  )
                : null;
            final showAttBadge = attStatus != null &&
                attStatus.shouldDisplay(displayMode: s.attestationDisplayMode);

            return Padding(
              padding: EdgeInsets.only(bottom: s.compactCards ? 8 : 10),
              child: Card(
                shape: MeshTheme.blockShape(s),
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Subject header row (tap title to open full subject period & chronological view)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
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
                                      hasNoMarksYet ||
                                      (hasFinalMark &&
                                          !showFinalRight) ||
                                      (showFinalRight &&
                                          s.showGpaSubtextWhenFinalPosted &&
                                          baseAvg > 0)) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        if (view.subtitle.isNotEmpty)
                                          view.subtitle,
                                        if (hasNoMarksYet)
                                          'В этом периоде оценок пока нет'
                                        else if (chronoMarks.isNotEmpty)
                                          MeshDateUtils.pluralMarks(
                                            chronoMarks.length,
                                          ),
                                        if (showFinalRight &&
                                            s.showGpaSubtextWhenFinalPosted &&
                                            baseAvg > 0)
                                          'ср. ${baseAvg.toStringAsFixed(2)}',
                                        if (hasFinalMark && !showFinalRight)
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
                          const SizedBox(width: 8),
                          if (showFinalRight)
                            _PostedFinalMarkBadge(
                              value: view.fixedMark!,
                              label: view.isYearFinal
                                  ? 'год.оценка'
                                  : 'итог.оценка',
                              colorize: s.colorizeMarks,
                            )
                          else if (hasNoMarksYet)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '—',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  'нет оценок',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            )
                          else ...[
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
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                AveragePillBadge(
                                  average: currAvg,
                                  dynamicTrend:
                                      vList.isEmpty ? view.trend : '',
                                  colorizeAverages: s.colorizeAverages,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'средний балл',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (s.virtualMarksEnabled && !showFinalRight) ...[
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

                      // Attestation remaining marks counter (tappable to customize norm for this subject)
                      if (showAttBadge) ...[
                        const SizedBox(height: 9),
                        _AttestationBadgeRow(
                          status: attStatus,
                          displayMode: s.attestationDisplayMode,
                          onTap: () => _promptSubjectAttestationNorm(
                            context,
                            subj.subjectName,
                            attStatus,
                          ),
                        ),
                      ],

                      // Official MESH-style goal progress bar below marks (hidden once final mark is posted)
                      if (s.showGoalProgress &&
                          !hasFinalMark &&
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
        NativeWebFallbackFooter(
            ctrl: ctrl, url: 'https://school.mos.ru/diary/marks/current-marks'),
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
          NativeWebFallbackFooter(
              ctrl: ctrl,
              url: 'https://school.mos.ru/diary/marks/current-marks'),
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
    final now = DateTime.now();
    final todayIso = MeshDateUtils.toIsoDate(now);
    final yesterdayIso =
        MeshDateUtils.toIsoDate(now.subtract(const Duration(days: 1)));
    final currentWeekMon = MeshDateUtils.mondayOf(now);
    final weekEnd = _dateWeekMonday.add(const Duration(days: 6));
    final weekStartIso = MeshDateUtils.toIsoDate(_dateWeekMonday);
    final weekEndIso = MeshDateUtils.toIsoDate(weekEnd);

    // Newest day at top for convenient recent-grade check
    final allDays = byDate.keys.toList()..sort((a, b) => b.compareTo(a));
    final days = _filterDatesByWeek
        ? allDays
            .where(
              (iso) =>
                  iso != 'Без даты' &&
                  iso.compareTo(weekStartIso) >= 0 &&
                  iso.compareTo(weekEndIso) <= 0,
            )
            .toList()
        : allDays;

    final rangeLabel =
        '${MeshDateUtils.formatDayMonthShort(weekStartIso)} – ${MeshDateUtils.formatDayMonthShort(weekEndIso)}';
    final frameColor = MeshTheme.todayBorderFor(s);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
      children: [
        // Week / All switcher bar inspired by official MESH «По дате»
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              if (_filterDatesByWeek) ...[
                Expanded(
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.chevron_left_rounded, size: 20),
                          onPressed: () => setState(
                            () => _dateWeekMonday = _dateWeekMonday
                                .subtract(const Duration(days: 7)),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            rangeLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          icon:
                              const Icon(Icons.chevron_right_rounded, size: 20),
                          onPressed: () => setState(
                            () => _dateWeekMonday =
                                _dateWeekMonday.add(const Duration(days: 7)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_dateWeekMonday != currentWeekMon) ...[
                  const SizedBox(width: 8),
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: const Text(
                      'Сегодня',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () =>
                        setState(() => _dateWeekMonday = currentWeekMon),
                  ),
                ],
                const SizedBox(width: 8),
              ] else ...[
                Text(
                  'Все оценки по дням',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
              ],
              FilterChip(
                visualDensity: VisualDensity.compact,
                selected: _filterDatesByWeek,
                label: Text(
                  _filterDatesByWeek ? 'Все дни' : 'По неделям',
                  style: const TextStyle(fontSize: 12),
                ),
                onSelected: (v) => setState(() {
                  _filterDatesByWeek = v;
                  if (v) _dateWeekMonday = currentWeekMon;
                }),
              ),
            ],
          ),
        ),

        if (days.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 42),
            child: Column(
              children: [
                Icon(
                  Icons.event_busy_rounded,
                  size: 44,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                ),
                const SizedBox(height: 10),
                Text(
                  'За неделю $rangeLabel оценок нет',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else
          ...days.map((dayIso) {
            final dayMarks = byDate[dayIso]!;
            final isToday = dayIso == todayIso;
            final isYesterday = dayIso == yesterdayIso;
            final isFramed = isToday && s.highlightTodayBlocks;
            final dt = DateTime.tryParse(dayIso);
            final leftTitle = dt != null
                ? MeshDateUtils.dayMonthGenitive(dt).toUpperCase()
                : dayIso.toUpperCase();
            final rightTitle = isToday
                ? 'сегодня'
                : (isYesterday
                    ? 'вчера'
                    : (dt != null
                        ? MeshDateUtils.fullWeekday(dt).toLowerCase()
                        : ''));

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                clipBehavior: Clip.antiAlias,
                shape: MeshTheme.blockShape(s, highlighted: isToday),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 13, 16, 10),
                      child: Row(
                        children: [
                          Text(
                            leftTitle,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: isFramed
                                  ? frameColor
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          if (rightTitle.isNotEmpty)
                            Text(
                              rightTitle,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: isFramed
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isFramed
                                    ? frameColor
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    ...List.generate(dayMarks.length, (i) {
                      final m = dayMarks[i];
                      return Column(
                        children: [
                          if (i > 0)
                            Divider(
                              height: 1,
                              indent: 16,
                              endIndent: 16,
                              color: cs.outlineVariant,
                            ),
                          ListTile(
                            dense: s.compactCards,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                            onTap: () => showMarkDetailSheet(context, ctrl, m),
                            title: Text(
                              m.subjectName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            subtitle: m.controlFormName.isNotEmpty ||
                                    m.comment.isNotEmpty
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      [
                                        if (m.controlFormName.isNotEmpty)
                                          m.controlFormName,
                                        if (m.comment.isNotEmpty) m.comment,
                                      ].join(' · '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  )
                                : null,
                            trailing: MarkTileBadge(
                              mark: m,
                              settings: s,
                              size: 40,
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            );
          }),
        NativeWebFallbackFooter(
            ctrl: ctrl, url: 'https://school.mos.ru/diary/marks/current-marks'),
      ],
    );
  }

  Future<void> _promptSubjectAttestationNorm(
    BuildContext context,
    String subjectName,
    AttestationStatus currentStatus,
  ) async {
    final ctrl = widget.ctrl;
    final currentOverride = ctrl.settings.attestationOverrideFor(subjectName);
    int? chosen = currentOverride;
    final applied = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final cs = Theme.of(ctx).colorScheme;
          return AlertDialog(
            title: Text('Норма аттестации · $subjectName'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Укажите, сколько оценок нужно для аттестации по этому предмету '
                  '(например: 2 при уроке раз в 2 недели, 3 при 1 ч/нед., 5 для профильного).',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    ChoiceChip(
                      label: const Text('Авто'),
                      selected: chosen == null,
                      onSelected: (_) => setDlg(() => chosen = null),
                    ),
                    for (final n in [2, 3, 4, 5, 6, 7])
                      ChoiceChip(
                        label: Text('$n'),
                        selected: chosen == n,
                        onSelected: (_) => setDlg(() => chosen = n),
                      ),
                  ],
                ),
                if (chosen == 2) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Минимум 2 оценки, рекомендуемый запас — 3.',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Сохранить'),
              ),
            ],
          );
        },
      ),
    );
    if (applied == true) {
      await ctrl.setSubjectAttestationOverride(subjectName, chosen);
    }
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        subj.subjectName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.fact_check_outlined, size: 15),
                      label: Text(
                        s.attestationOverrideFor(subj.subjectName) != null
                            ? 'Норма: ${s.attestationOverrideFor(subj.subjectName)}'
                            : 'Норма аттест.',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        final st = s.evaluateAttestation(
                          subjectName: subj.subjectName,
                          gradedMarksCount: 0,
                          weeklyHours:
                              ctrl.estimateWeeklyHours(subj.subjectName),
                        );
                        _promptSubjectAttestationNorm(
                          context,
                          subj.subjectName,
                          st,
                        );
                      },
                    ),
                  ],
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

/// Official MESH-style posted final mark display: `✓ 5` + `итог.оценка`.
class _PostedFinalMarkBadge extends StatelessWidget {
  final String value;
  final String label;
  final bool colorize;

  const _PostedFinalMarkBadge({
    required this.value,
    this.label = 'итог.оценка',
    required this.colorize,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final parsed = int.tryParse(value.trim());
    Color checkColor = MeshTheme.markFive;
    if (colorize && parsed != null) {
      if (parsed == 3) checkColor = MeshTheme.markThree;
      if (parsed == 2) checkColor = MeshTheme.markTwo;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_rounded,
              size: 16,
              color: checkColor,
            ),
            const SizedBox(width: 5),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _AttestationBadgeRow extends StatelessWidget {
  final AttestationStatus status;
  final String displayMode;
  final VoidCallback onTap;

  const _AttestationBadgeRow({
    required this.status,
    required this.displayMode,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color tint = !status.hasMetMinimum
        ? MeshTheme.markThree
        : (!status.hasMetRecommended ? cs.primary : MeshTheme.markFive);
    final IconData icon = !status.hasMetMinimum
        ? Icons.hourglass_bottom_rounded
        : (!status.hasMetRecommended
            ? Icons.info_outline_rounded
            : Icons.check_circle_outline_rounded);

    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: tint.withValues(alpha: 0.30)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: tint),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                [
                  status.shortBadgeText(displayMode: displayMode),
                  if (status.workloadHint.isNotEmpty) status.workloadHint,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: tint,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.tune_rounded,
              size: 12,
              color: tint.withValues(alpha: 0.8),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarksShortcutCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MarksShortcutCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: cs.primary),
        ),
        title: Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
        onTap: onTap,
      ),
    );
  }
}

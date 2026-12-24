import '../../features/frog_guide/target.dart';
import '../../features/frog_guide/companion/events.dart';
import '../../features/frog_guide/companion/lane.dart';
import 'package:flutter/material.dart';
import '../../features/marks/goal_math.dart';
import '../../features/marks/subject_goal_editor.dart';
import '../../features/marks/subject_goal_row.dart';
import '../../features/marks/subject_indicators.dart';
import '../studio/studio_host.dart';
import '../studio/studio_block.dart';
import '../studio/studio_pick.dart';
import 'marks_shortcuts.dart';
import 'frame_rules_editor.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/virtual_marks_math.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/mark_badge.dart';
import '../widgets/subject_norm_editor.dart';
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
      final yearVal =
          (subj.yearMark != null && subj.yearMark!.trim().isNotEmpty)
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
          final fixed =
              (p.fixedValue != null && p.fixedValue!.trim().isNotEmpty)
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
        title: ChromeTitle(ctrl, 'marks', 'Оценки',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        actions: [
          if(!ctrl.hasAnyVirtualMarks || MediaQuery.sizeOf(context).width>=410)
            FrogMomentLane(ctrl:ctrl,place:FrogPlace.grades,preferBody:true),
          if (ctrl.hasAnyVirtualMarks)
            TextButton(
              onPressed: ctrl.clearAllVirtualMarks,
              child: const Text('Сбросить вирт.'),
            ),
          IconButton(
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
          ),
        ],
      ),
      body: StudioHost(
          ctrl: ctrl,
          area: 'marks.${_mode.name}',
          onUnboundSwipe: (side) => setState(() => _mode =
              side == SwipeSide.left
                  ? _MarksTabMode.byDate
                  : _MarksTabMode.bySubject),
          local: [
            if (_mode == _MarksTabMode.bySubject)
              StudioAction('tab.byDate', 'По датам',
                  () => setState(() => _mode = _MarksTabMode.byDate),
                  priority: 98)
            else
              StudioAction('tab.bySubject', 'По предметам',
                  () => setState(() => _mode = _MarksTabMode.bySubject),
                  priority: 98)
          ],
          child: Column(
            children: [
              const FrogCaption(place:FrogPlace.grades),
              // Quiet tonal dual-mode switch: По предметам | По датам
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                color: cs.surface,
                child: SegmentedButton<_MarksTabMode>(
                  showSelectedIcon: false,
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
                  child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: KeyedSubtree(
                          key: ValueKey(_mode),
                          child: _mode == _MarksTabMode.bySubject
                              ? _buildBySubjectList(
                                  context, subjects, periodTitles)
                              : _buildByDateList(context, subjects))),
                ),
              ),
            ],
          )),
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

    final resolvedList = subjects
        .map((subj) => (subj: subj, view: _resolveSubjectView(subj)))
        .toList();

    final allReal = resolvedList.expand((e) => e.view.marks).toList();
    final allVirtual = subjects
        .expand((subj) => ctrl.virtualMarksFor(subj.subjectId))
        .toList();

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
    final overallGoal = s.overallGoal;
    final overallGoalStatus =
        SubjectGoalMath.evaluate(liveOverall, overallGoal);
    final overallGoalLabel =
        SubjectGoalMath.goalLabel(overallGoal, overall: true);

    return FrogScrollRail('marks.',builder:(scroll)=>ListView(controller:scroll,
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
        if (s.showOverallGpa) ...[
          StudioBlock(
              id: 'overall',
              role: 'overall',
              label: 'Общий средний балл',
              open: widget.onOpenSettings,
              builder: (bg) => Card(
                    color: bg,
                    child: Padding(
                      padding: EdgeInsets.all(pad),
                      child: Row(
                        children: [
                          FrogTarget('marks.average', child: AveragePillBadge(
                            average: overallDisplay,
                            colorizeAverages: s.colorizeAverages,
                            large: true,
                          )),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const StudioText(
                                  'title',
                                  'Общий средний балл',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                StudioText(
                                  'count',
                                  [
                                    MeshDateUtils.pluralMarks(
                                        baseOverall.countedCount),
                                    s.showWeightedGpa ? 'с весом' : 'без веса',
                                    if (allVirtual.isNotEmpty &&
                                        baseOverall.average > 0)
                                      'было ${baseOverall.average.toStringAsFixed(2)}',
                                  ].join(' · '),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (overallGoalStatus != null &&
                                    s.showGoalProgress)
                                  SubjectGoalRow(
                                    status: overallGoalStatus,
                                    label: overallGoalLabel,
                                    colorize: s.colorizeAverages,
                                    onEdit: _editOverallGoal,
                                  )
                                else
                                  Wrap(
                                    spacing: 7,
                                    runSpacing: 6,
                                    children: [
                                      ActionChip(
                                        key:
                                            const ValueKey('overall-goal-chip'),
                                        visualDensity: VisualDensity.compact,
                                        avatar: const Icon(Icons.flag_outlined,
                                            size: 14),
                                        label: Text(
                                          overallGoalLabel,
                                          style:
                                              const TextStyle(fontSize: 11.5),
                                        ),
                                        onPressed: _editOverallGoal,
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )),
          const SizedBox(height: 10),
        ],
        ...marksShortcutCards(context, ctrl),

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

            final baseAvg =
                realStats.average > 0 ? realStats.average : view.serverAvg;
            final currAvg = vList.isNotEmpty ? virtStats.average : baseAvg;
            final delta =
                vList.isNotEmpty && baseAvg > 0 ? currAvg - baseAvg : 0.0;
            final activeStats = vList.isNotEmpty ? virtStats : realStats;
            final subjectGoal = s.goalForSubject(subj.subjectName);
            final hasOwnGoal = s.hasSubjectGoal(subj.subjectName);
            final goalStatus =
                SubjectGoalMath.evaluate(activeStats, subjectGoal);
            final calcOpen =
                _expandedCalculatorSubjects.contains(subj.subjectId);
            final hasFinalMark =
                view.fixedMark != null && view.fixedMark!.trim().isNotEmpty;
            final showFinalRight =
                hasFinalMark && s.preferFinalMarkInSubjectCard && vList.isEmpty;
            final hasNoMarksYet = !hasFinalMark &&
                vList.isEmpty &&
                realStats.countedCount == 0 &&
                chronoMarks.isEmpty;

            return Padding(
              padding: EdgeInsets.only(bottom: s.compactCards ? 8 : 10),
              child: StudioBlock(
                  id: 'subject-${subj.subjectId}',
                  role: 'subject',
                  subject: subj.subjectName,
                  label: subj.subjectName,
                  open: () => _showSubjectDetailSheet(context, subj),
                  builder: (bg) => Card(
                        color: bg,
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
                                      onTap: () => _showSubjectDetailSheet(
                                          context, subj),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          StudioText(
                                            'title',
                                            subj.subjectName,
                                            lesson: true,
                                            style: TextStyle(
                                              fontSize:
                                                  s.compactCards ? 15 : 16,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          if (view.subtitle.isNotEmpty ||
                                              hasNoMarksYet ||
                                              (hasFinalMark &&
                                                  !showFinalRight) ||
                                              (showFinalRight &&
                                                  s.showSubjectAverages &&
                                                  s.showGpaSubtextWhenFinalPosted &&
                                                  baseAvg > 0)) ...[
                                            const SizedBox(height: 2),
                                            StudioText(
                                              'summary',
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
                                                    s.showSubjectAverages &&
                                                    s.showGpaSubtextWhenFinalPosted &&
                                                    baseAvg > 0)
                                                  'ср. ${baseAvg.toStringAsFixed(2)}',
                                                if (hasFinalMark &&
                                                    !showFinalRight)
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
                                    PostedFinalMarkBadge(
                                      value: view.fixedMark!,
                                      label: view.isYearFinal
                                          ? 'год.оценка'
                                          : 'итог.оценка',
                                      colorize: s.colorizeMarks,
                                    )
                                  else if (hasNoMarksYet)
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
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
                                  else if (s.showSubjectAverages) ...[
                                    if (vList.isNotEmpty && baseAvg > 0) ...[
                                      Text(
                                        baseAvg.toStringAsFixed(2),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: cs.onSurfaceVariant,
                                          decoration:
                                              TextDecoration.lineThrough,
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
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
                                  if (s.virtualMarksEnabled &&
                                      !showFinalRight) ...[
                                    const SizedBox(width: 2),
                                    FrogTarget('marks.calculator',child:IconButton(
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
                                            FrogScope.act(context,'calculator.open');
                                          }
                                        });
                                      },
                                    )),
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
                                    color: delta >= 0
                                        ? MeshTheme.markFive
                                        : cs.error,
                                  ),
                                ),
                              ],

                              // Strict chronological left-to-right marks row (oldest -> newest)
                              if (chronoMarks.isNotEmpty ||
                                  vList.isNotEmpty) ...[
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
                                        onTap: () => showMarkDetailSheet(
                                            context, ctrl, m),
                                      ),
                                    ),
                                    ...List.generate(vList.length, (i) {
                                      return VirtualMarkTileBadge(
                                        entry: vList[i],
                                        showUnitWeight: s.showUnitWeight,
                                        size: s.compactCards ? 34 : 38,
                                        onRemove: () =>
                                            ctrl.removeVirtualMarkAt(
                                          subj.subjectId,
                                          i,
                                        ),
                                      );
                                    }),
                                  ],
                                ),
                              ],

                              // Subject/general goal progress below marks (hidden once final mark is posted)
                              if (s.showGoalProgress &&
                                  !hasFinalMark &&
                                  currAvg > 0 &&
                                  goalStatus != null) ...[
                                const SizedBox(height: 10),
                                SubjectGoalRow(
                                  status: goalStatus,
                                  label: SubjectGoalMath.goalLabel(
                                    subjectGoal,
                                    overall: !hasOwnGoal,
                                  ),
                                  colorize: s.colorizeAverages,
                                  onEdit: () => _editSubjectGoal(subj),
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
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(child:FrogTarget('marks.virtual', child: Text(
                                            'Виртуальная оценка (вес ×$_selectedVirtualWeight)',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ))),
                                          if (vList.isNotEmpty)
                                            InkWell(
                                              onTap: () => ctrl
                                                  .clearVirtualMarksForSubject(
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
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 3,
                                              ),
                                              child: FilledButton.tonal(
                                                style: FilledButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    vertical: 8,
                                                  ),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                ),
                                                onPressed: () {
                                                  if(ctrl.settings.frogLife.virtualMarks&&ctrl.settings.frogLife.respondsValue(val))
                                                    FrogScope.react(context,FrogPlace.grades,FrogCue.virtualMarkOpened);
                                                  ctrl.addVirtualMark(
                                                  subj.subjectId,
                                                  val,
                                                  weight:
                                                      _selectedVirtualWeight,
                                                );},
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
                                                      _selectedVirtualWeight ==
                                                          w;
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      right: 6,
                                                    ),
                                                    child: ChoiceChip(
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                      label: Text(
                                                        '×$w',
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      selected: selected,
                                                      onSelected: (_) =>
                                                          setState(
                                                        () =>
                                                            _selectedVirtualWeight =
                                                                w,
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
                      )),
            );
          }),
        NativeWebFallbackFooter(
            ctrl: ctrl, url: 'https://school.mos.ru/diary/marks/current-marks'),
      ],
    ));
  }

  /// Week / All switcher bar inspired by official MESH «По дате».
  ///
  /// On narrow screens or with enlarged text the controls wrap onto two rows:
  /// the week navigator keeps the full range readable on its own row, and
  /// «Сегодня» / «Все дни» move below. The bar never clips or ellipsizes the
  /// range label and uses a minimum height instead of a fixed one.
  Widget _buildDateFilterPanel(
    BuildContext context,
    ColorScheme cs,
    String rangeLabel,
    DateTime currentWeekMon,
  ) {
    final isWeek = _filterDatesByWeek;
    final showToday = isWeek && _dateWeekMonday != currentWeekMon;
    final scaler = MediaQuery.textScalerOf(context);
    const rangeStyle = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700);
    const todayStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w700);
    const chipStyle = TextStyle(fontSize: 12);
    final labelStyle = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: cs.onSurfaceVariant,
    );

    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    // Generous button/chip paddings so the single-row estimate never
    // underestimates the real widget widths.
    const gap = 8.0;
    const navButton = 40.0;
    final navMinWidth = navButton * 2 + measure(rangeLabel, rangeStyle) + 12;
    final todayWidth = measure('Сегодня', todayStyle) + 56;
    final filterLabel = isWeek ? 'Все дни' : 'По неделям';
    final filterWidth = measure(filterLabel, chipStyle) + 56 + (isWeek ? 22 : 0);
    final allLabelWidth = measure('Все оценки по дням', labelStyle);

    final filterChip = FilterChip(
      key: const ValueKey('marks_date_filter_chip'),
      visualDensity: VisualDensity.compact,
      selected: isWeek,
      label: Text(filterLabel, style: chipStyle),
      onSelected: (v) => setState(() {
        _filterDatesByWeek = v;
        if (v) _dateWeekMonday = currentWeekMon;
      }),
    );

    final weekNav = Container(
      key: const ValueKey('marks_week_navigator'),
      constraints: const BoxConstraints(minHeight: 36),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Предыдущая неделя',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
            onPressed: () => setState(
              () => _dateWeekMonday =
                  _dateWeekMonday.subtract(const Duration(days: 7)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
              child: Text(
                rangeLabel,
                textAlign: TextAlign.center,
                softWrap: true,
                style: rangeStyle,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Следующая неделя',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
            onPressed: () => setState(
              () => _dateWeekMonday =
                  _dateWeekMonday.add(const Duration(days: 7)),
            ),
          ),
        ],
      ),
    );

    final todayChip = ActionChip(
      key: const ValueKey('marks_date_today_chip'),
      visualDensity: VisualDensity.compact,
      label: const Text('Сегодня', style: todayStyle),
      onPressed: () => setState(() => _dateWeekMonday = currentWeekMon),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LayoutBuilder(
        builder: (context, box) {
          final avail = box.maxWidth;
          if (isWeek) {
            final needed = navMinWidth +
                gap +
                filterWidth +
                (showToday ? gap + todayWidth : 0);
            if (avail >= needed) {
              return Row(
                children: [
                  Expanded(child: weekNav),
                  if (showToday) ...[
                    const SizedBox(width: gap),
                    todayChip,
                  ],
                  const SizedBox(width: gap),
                  filterChip,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                weekNav,
                const SizedBox(height: gap),
                if (showToday)
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: gap,
                    runSpacing: gap,
                    children: [todayChip, filterChip],
                  )
                else
                  Align(alignment: Alignment.centerRight, child: filterChip),
              ],
            );
          }

          if (avail >= allLabelWidth + gap + filterWidth) {
            return Row(
              children: [
                Expanded(
                  child: Text(
                    'Все оценки по дням',
                    softWrap: true,
                    style: labelStyle,
                  ),
                ),
                const SizedBox(width: gap),
                filterChip,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Все оценки по дням', softWrap: true, style: labelStyle),
              const SizedBox(height: gap),
              Align(alignment: Alignment.centerRight, child: filterChip),
            ],
          );
        },
      ),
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
          ...marksShortcutCards(context, ctrl),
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

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
      children: [
        ...marksShortcutCards(context, ctrl),
        _buildDateFilterPanel(context, cs, rangeLabel, currentWeekMon),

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
            final dt = MeshDateUtils.strictIsoDay(dayIso);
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
              child: FrameCell(
                  ctrl: ctrl,
                  target: FrameTarget.marks,
                  day: dt,
                  now: now,
                  builder: (frame) => StudioBlock(
                      id: 'day-${InteractionStyle.elementKey(dayIso)}',
                      role: 'day',
                      family: 'marks/day',
                      day: dayIso,
                      label: leftTitle,
                      builder: (bg) => Card(
                            color: bg,
                            clipBehavior: Clip.antiAlias,
                            shape: MeshTheme.blockShape(s, frame: frame),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 13, 16, 10),
                                  child: Row(
                                    children: [
                                      StudioText(
                                        'date',
                                        leftTitle,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.5,
                                          color: frame != null
                                              ? cs.onSurface
                                              : cs.onSurfaceVariant,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (rightTitle.isNotEmpty)
                                        StudioText(
                                          'weekday',
                                          rightTitle,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: frame != null
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: frame != null
                                                ? cs.onSurface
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
                                            const EdgeInsets.symmetric(
                                                horizontal: 16, vertical: 2),
                                        onTap: () => showMarkDetailSheet(
                                            context, ctrl, m),
                                        title: Text(
                                          m.subjectName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                        subtitle: m.controlFormName
                                                    .isNotEmpty ||
                                                m.comment.isNotEmpty
                                            ? Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 2),
                                                child: Text(
                                                  [
                                                    if (m.controlFormName
                                                        .isNotEmpty)
                                                      m.controlFormName,
                                                    if (m.comment.isNotEmpty)
                                                      m.comment,
                                                  ].join(' · '),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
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
                          ))),
            );
          }),
        NativeWebFallbackFooter(
            ctrl: ctrl, url: 'https://school.mos.ru/diary/marks/current-marks'),
      ],
    );
  }

  void _showSubjectDetailSheet(BuildContext context, SubjectMarksSummary subj) {
    FrogScope.react(context,FrogPlace.grades,FrogCue.subjectOpened);
    final ctrl = widget.ctrl;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return AnimatedBuilder(
          animation: ctrl,
          builder: (ctx, _) {
            final s = ctrl.settings;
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
            final view = _resolveSubjectView(subj);
            final vList = ctrl.virtualMarksFor(subj.subjectId);
            final selectedStats = VirtualMarksMath.computeStats(
              view.marks,
              virtualMarks: vList,
              weighted: s.showWeightedGpa,
            );
            final subjectGoal = s.goalForSubject(subj.subjectName);
            final hasOwnGoal = s.hasSubjectGoal(subj.subjectName);
            final goalLabel = SubjectGoalMath.goalLabel(
              subjectGoal,
              overall: !hasOwnGoal,
            );
            final goalStatus =
                SubjectGoalMath.evaluate(selectedStats, subjectGoal);

            final hasFinalMark = view.fixedMark?.trim().isNotEmpty ?? false;
            final realStats = VirtualMarksMath.computeStats(
              view.marks,
              weighted: s.showWeightedGpa,
            );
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
                          avatar:
                              const Icon(Icons.fact_check_outlined, size: 15),
                          label: Text(
                            s.attestationOverrideFor(subj.subjectName) != null
                                ? 'Норма: ${s.attestationOverrideFor(subj.subjectName)}'
                                : 'Норма аттест.',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            editSubjectNorm(context, subj.subjectName, ctrl);
                          },
                        ),
                      ],
                    ),
                    if (showAttBadge) ...[
                      const SizedBox(height: 9),
                      AttestationBadgeRow(
                        status: attStatus,
                        displayMode: s.attestationDisplayMode,
                        onTap: () => editSubjectNorm(ctx, subj.subjectName, ctrl),
                      ),
                    ],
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
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Выбранный период: '
                            '${view.subtitle.isNotEmpty ? view.subtitle : 'текущий'}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (goalStatus != null && s.showGoalProgress)
                            SubjectGoalRow(
                              status: goalStatus,
                              label: goalLabel,
                              colorize: s.colorizeAverages,
                              onEdit: () => _editSubjectGoal(subj),
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ActionChip(
                                  key: const ValueKey('detail-goal-chip'),
                                  visualDensity: VisualDensity.compact,
                                  avatar:
                                      const Icon(Icons.flag_outlined, size: 15),
                                  label: Text(
                                    goalLabel,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  onPressed: () => _editSubjectGoal(subj),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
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
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.title.isNotEmpty
                                              ? p.title
                                              : 'Период',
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
                                  if (s.showSubjectAverages)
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
                                                      MeshDateUtils
                                                          .formatRuDate(m.date),
                                                    'вес ×${m.weight}',
                                                    if (m.comment.isNotEmpty)
                                                      m.comment,
                                                  ].join(' · '),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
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
      },
    );
  }

  Future<void> _editOverallGoal() async {
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    final result = await showGoalEditorSheet(
      context,
      title: 'Общая цель',
      subtitle: 'Средний балл по всем предметам за выбранный период',
      initial: s.overallGoal,
    );
    final goal = result?.goal;
    if (goal == null) return;
    await ctrl.updateSettings(
      ctrl.settings
          .copyWith(overallGoalGrade: goal.grade, targetGpa: goal.threshold),
    );
  }

  Future<void> _editSubjectGoal(SubjectMarksSummary subj) async {
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    final hasOwnGoal = s.hasSubjectGoal(subj.subjectName);
    final result = await showGoalEditorSheet(
      context,
      title: 'Цель по предмету',
      subtitle: subj.subjectName,
      initial: s.goalForSubject(subj.subjectName),
      allowInherit: hasOwnGoal,
      inheritLabel: 'Использовать общую цель',
    );
    if (result == null) return;
    if (result.useGeneral) {
      await ctrl
          .updateSettings(ctrl.settings.withoutSubjectGoal(subj.subjectName));
      return;
    }
    final goal = result.goal;
    if (goal == null) return;
    await ctrl
        .updateSettings(ctrl.settings.withSubjectGoal(subj.subjectName, goal));
  }

  Widget _periodChip(String key, String label) {
    final cs = Theme.of(context).colorScheme;
    final selected = _selectedPeriodKey == key;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      showCheckmark: false,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? cs.primary : cs.onSurfaceVariant,
        ),
      ),
      selected: selected,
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

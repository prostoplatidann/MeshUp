import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/utils/virtual_marks_math.dart';
import '../../state/app_controller.dart';
import '../widgets/mark_detail_sheet.dart';

class MarksScreen extends StatefulWidget {
  final AppController ctrl;

  const MarksScreen({super.key, required this.ctrl});

  @override
  State<MarksScreen> createState() => _MarksScreenState();
}

class _MarksScreenState extends State<MarksScreen> {
  final Set<int> _expandedCalculatorSubjects = {};
  double _selectedVirtualWeight = 1.0;

  Color _avgColor(ColorScheme cs, double avg) {
    if (avg <= 0) return cs.onSurfaceVariant;
    if (avg >= 4.5) return const Color(0xFF10B981);
    if (avg >= 3.5) return cs.primary;
    if (avg >= 2.5) return Colors.amber;
    return cs.error;
  }

  Color _markColor(ColorScheme cs, MarkItem m) {
    if (m.isPoint) return m.isPointExpired ? cs.error : Colors.amber;
    switch (m.numericValue) {
      case 5:
        return const Color(0xFF10B981);
      case 4:
        return cs.primary;
      case 3:
        return Colors.amber;
      case 2:
        return cs.error;
      default:
        return cs.secondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final settings = ctrl.settings;
    final subjects = List<SubjectMarksSummary>.from(ctrl.subjects)
      ..sort((a, b) => a.subjectName.compareTo(b.subjectName));

    final allRealMarks = subjects.expand((s) => s.marks).toList();
    final allVirtual = subjects
        .expand((s) => ctrl.virtualMarksFor(s.subjectId))
        .toList();

    final baseOverall = VirtualMarksMath.computeStats(
      allRealMarks,
      weighted: settings.showWeightedGpa,
    );
    final liveOverall = VirtualMarksMath.computeStats(
      allRealMarks,
      virtualMarks: allVirtual,
      weighted: settings.showWeightedGpa,
    );

    final overallDisplay = liveOverall.average > 0
        ? liveOverall.average
        : _fallbackOverall(subjects);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Оценки',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (ctrl.hasAnyVirtualMarks)
            TextButton.icon(
              onPressed: () => ctrl.clearAllVirtualMarks(),
              icon: const Icon(Icons.cleaning_services_rounded, size: 17),
              label: const Text('Сбросить вирт.'),
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ctrl.refreshAll(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _avgColor(cs, overallDisplay).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: _avgColor(cs, overallDisplay).withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        overallDisplay > 0 ? overallDisplay.toStringAsFixed(2) : '—',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _avgColor(cs, overallDisplay),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Общий средний балл',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              settings.showWeightedGpa ? 'Взвешенный' : 'Без весов',
                              'Оценок: ${baseOverall.countedCount}',
                              if (allVirtual.isNotEmpty && baseOverall.average > 0)
                                'было ${baseOverall.average.toStringAsFixed(2)}',
                            ].join(' · '),
                            style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilterChip(
                                selected: settings.showWeightedGpa,
                                label: const Text('Учитывать вес', style: TextStyle(fontSize: 12)),
                                onSelected: (v) => ctrl.updateSettings(
                                  settings.copyWith(showWeightedGpa: v),
                                ),
                              ),
                              if (settings.virtualMarksEnabled)
                                Chip(
                                  label: Text(
                                    'Цель: ${settings.targetGpa.toStringAsFixed(2)}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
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
            const SizedBox(height: 12),
            if (subjects.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  children: [
                    Icon(
                      Icons.grade_outlined,
                      size: 52,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Оценок пока нет',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              )
            else
              ...subjects.map((subj) {
                final vList = ctrl.virtualMarksFor(subj.subjectId);
                final realStats = VirtualMarksMath.computeStats(
                  subj.marks,
                  weighted: settings.showWeightedGpa,
                );
                final virtStats = VirtualMarksMath.computeStats(
                  subj.marks,
                  virtualMarks: vList,
                  weighted: settings.showWeightedGpa,
                );

                final baseAvg = realStats.average > 0 ? realStats.average : subj.serverAverage;
                final currAvg = vList.isNotEmpty
                    ? virtStats.average
                    : (realStats.average > 0 ? realStats.average : subj.serverAverage);
                final delta = vList.isNotEmpty && baseAvg > 0 ? currAvg - baseAvg : 0.0;
                final fivesNeeded = settings.virtualMarksEnabled
                    ? VirtualMarksMath.fivesNeededForTarget(
                        vList.isNotEmpty ? virtStats : realStats,
                        settings.targetGpa,
                      )
                    : null;
                final calcOpen = _expandedCalculatorSubjects.contains(subj.subjectId);

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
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
                                      subj.subjectName,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (subj.finalMark != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          'Итоговая: ${subj.finalMark}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: cs.primary,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (vList.isNotEmpty && baseAvg > 0) ...[
                                Text(
                                  baseAvg.toStringAsFixed(2),
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: cs.onSurfaceVariant,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(Icons.arrow_forward_rounded, size: 14, color: cs.primary),
                                const SizedBox(width: 4),
                              ],
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: _avgColor(cs, currAvg).withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  currAvg > 0 ? currAvg.toStringAsFixed(2) : (subj.finalMark ?? '—'),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: _avgColor(cs, currAvg),
                                  ),
                                ),
                              ),
                              if (settings.virtualMarksEnabled) ...[
                                const SizedBox(width: 4),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Калькулятор виртуальных оценок',
                                  icon: Icon(
                                    calcOpen
                                        ? Icons.calculate_rounded
                                        : Icons.add_circle_outline_rounded,
                                    color: calcOpen || vList.isNotEmpty
                                        ? cs.primary
                                        : cs.onSurfaceVariant,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      if (calcOpen) {
                                        _expandedCalculatorSubjects.remove(subj.subjectId);
                                      } else {
                                        _expandedCalculatorSubjects.add(subj.subjectId);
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
                              'Изменение: ${delta > 0 ? '+' : ''}${delta.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: delta >= 0 ? const Color(0xFF10B981) : cs.error,
                              ),
                            ),
                          ],
                          if (fivesNeeded != null && fivesNeeded > 0 && currAvg > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              'До ${settings.targetGpa.toStringAsFixed(2)} нужно пятёрок (×1): $fivesNeeded',
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                          ],
                          if (subj.marks.isNotEmpty || vList.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ...subj.marks.map((m) {
                                  final c = _markColor(cs, m);
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => showMarkDetailSheet(context, ctrl, m),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: c.withValues(alpha: 0.38)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            m.displayText,
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w800,
                                              color: c,
                                            ),
                                          ),
                                          if (m.weight != 1.0 && settings.showWeightedGpa)
                                            Padding(
                                              padding: const EdgeInsets.only(left: 2, bottom: 1),
                                              child: Text(
                                                '${m.weight % 1 == 0 ? m.weight.toInt() : m.weight}',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: c.withValues(alpha: 0.85),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                                ...List.generate(vList.length, (i) {
                                  final vm = vList[i];
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => ctrl.removeVirtualMarkAt(subj.subjectId, i),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cs.secondary.withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: cs.secondary.withValues(alpha: 0.65),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${vm.value}',
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w800,
                                              color: cs.secondary,
                                            ),
                                          ),
                                          if (vm.weight != 1.0)
                                            Text(
                                              '×${vm.weight % 1 == 0 ? vm.weight.toInt() : vm.weight}',
                                              style: TextStyle(fontSize: 10, color: cs.secondary),
                                            ),
                                          const SizedBox(width: 3),
                                          Icon(Icons.close_rounded, size: 12, color: cs.secondary),
                                        ],
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ],
                          if (calcOpen && settings.virtualMarksEnabled) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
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
                                        'Добавить виртуальную оценку',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                      const Spacer(),
                                      if (vList.isNotEmpty)
                                        GestureDetector(
                                          onTap: () =>
                                              ctrl.clearVirtualMarksForSubject(subj.subjectId),
                                          child: Text(
                                            'Очистить',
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
                                          padding: const EdgeInsets.symmetric(horizontal: 3),
                                          child: FilledButton.tonal(
                                            style: FilledButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(vertical: 8),
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(10),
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
                                  Wrap(
                                    spacing: 6,
                                    children: [1.0, 1.5, 2.0].map((w) {
                                      return ChoiceChip(
                                        label: Text(
                                          'Вес ×${w % 1 == 0 ? w.toInt() : w}',
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        selected: _selectedVirtualWeight == w,
                                        onSelected: (_) =>
                                            setState(() => _selectedVirtualWeight = w),
                                      );
                                    }).toList(),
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
        ),
      ),
    );
  }

  double _fallbackOverall(List<SubjectMarksSummary> subjects) {
    final valid = subjects.map((s) => s.serverAverage).where((a) => a > 0).toList();
    if (valid.isEmpty) return 0.0;
    return VirtualMarksMath.round2(valid.reduce((a, b) => a + b) / valid.length);
  }
}

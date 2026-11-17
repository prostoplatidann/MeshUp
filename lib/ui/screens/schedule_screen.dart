import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/mesh_models.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/clickable_homework_text.dart';
import '../widgets/lesson_detail_sheet.dart';
import '../widgets/mark_detail_sheet.dart';

class ScheduleScreen extends StatelessWidget {
  final AppController ctrl;

  const ScheduleScreen({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final selected = ctrl.selectedDate;
    final monday = MeshDateUtils.mondayOf(selected);
    final selectedIso = ctrl.selectedDateIso;
    final lessons = ctrl.lessonsForDate(selectedIso);
    final meals = ctrl.mealsForDate(selectedIso);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              MeshDateUtils.formatDayHeader(selected),
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            if (ctrl.profile?.activeChild != null)
              Text(
                '${ctrl.profile!.activeChild!.shortName} · ${ctrl.profile!.activeChild!.className}',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
          ],
        ),
        actions: [
          if (selectedIso != MeshDateUtils.toIsoDate(DateTime.now()))
            TextButton(
              onPressed: () => ctrl.selectDate(DateTime.now()),
              child: const Text('Сегодня'),
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Обновить',
            onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
          ),
        ],
      ),
      body: Column(
        children: [
          _WeekStrip(
            monday: monday,
            selected: selected,
            onSelectDate: ctrl.selectDate,
            onShiftWeek: (deltaDays) => ctrl.selectDate(selected.add(Duration(days: deltaDays))),
          ),
          if (ctrl.isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ctrl.refreshAll(),
              child: lessons.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(32),
                      children: [
                        const SizedBox(height: 60),
                        Icon(
                          Icons.weekend_outlined,
                          size: 54,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'На этот день уроков нет',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Потяните вниз для обновления или выберите другой день недели.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13.5, color: cs.onSurfaceVariant),
                        ),
                      ],
                    )
                  : _ScheduleTimeline(
                      ctrl: ctrl,
                      lessons: lessons,
                      meals: meals,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  final DateTime monday;
  final DateTime selected;
  final ValueChanged<DateTime> onSelectDate;
  final ValueChanged<int> onShiftWeek;

  const _WeekStrip({
    required this.monday,
    required this.selected,
    required this.onSelectDate,
    required this.onShiftWeek,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final todayIso = MeshDateUtils.toIsoDate(DateTime.now());
    final selectedIso = MeshDateUtils.toIsoDate(selected);

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () => onShiftWeek(-7),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(7, (idx) {
                final day = monday.add(Duration(days: idx));
                final iso = MeshDateUtils.toIsoDate(day);
                final isSelected = iso == selectedIso;
                final isToday = iso == todayIso;

                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onSelectDate(day),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? cs.primary
                              : (isToday ? cs.primaryContainer : Colors.transparent),
                          borderRadius: BorderRadius.circular(12),
                          border: isToday && !isSelected
                              ? Border.all(color: cs.primary.withValues(alpha: 0.5))
                              : null,
                        ),
                        child: Column(
                          children: [
                            Text(
                              MeshDateUtils.shortWeekday(day),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isSelected ? cs.onPrimary : cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${day.day}',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: isSelected ? cs.onPrimary : cs.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: () => onShiftWeek(7),
          ),
        ],
      ),
    );
  }
}

class _ScheduleTimeline extends StatelessWidget {
  final AppController ctrl;
  final List<LessonItem> lessons;
  final List<MealComplex> meals;

  const _ScheduleTimeline({
    required this.ctrl,
    required this.lessons,
    required this.meals,
  });

  List<MealComplex> _mealsForBreak(int breakNumber) {
    final food = ctrl.settings.food;
    if (!food.enabled || meals.isEmpty) return const [];
    final out = <MealComplex>[];
    if (food.breakfastBreak == breakNumber) {
      final matches = meals.where((m) => m.kind == 'breakfast');
      out.addAll(matches.isNotEmpty ? matches : [meals.first]);
    }
    if (food.lunchBreak == breakNumber) {
      final matches = meals.where((m) => m.kind == 'lunch');
      if (matches.isNotEmpty) {
        out.addAll(matches);
      } else if (meals.length > 1) {
        out.add(meals[1]);
      }
    }
    if (food.snackBreak == breakNumber) {
      final matches = meals.where((m) => m.kind == 'snack');
      out.addAll(matches);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < lessons.length; i++) {
      final lesson = lessons[i];
      items.add(
        _LessonCard(
          ctrl: ctrl,
          indexNumber: i + 1,
          lesson: lesson,
        ),
      );
      if (i < lessons.length - 1) {
        final next = lessons[i + 1];
        final breakNumber = i + 1;
        final endMin = MeshDateUtils.minutesFromHhMm(lesson.endTime);
        final startMin = MeshDateUtils.minutesFromHhMm(next.startTime);
        final diffMin = (endMin != null && startMin != null && startMin > endMin)
            ? startMin - endMin
            : null;
        final breakMeals = _mealsForBreak(breakNumber);

        if (breakMeals.isNotEmpty) {
          items.add(
            _FoodBreakCard(
              breakNumber: breakNumber,
              minutes: diffMin,
              complexes: breakMeals,
            ),
          );
        } else {
          items.add(const SizedBox(height: 10));
        }
      }
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: items,
    );
  }
}

class _LessonCard extends StatelessWidget {
  final AppController ctrl;
  final int indexNumber;
  final LessonItem lesson;

  const _LessonCard({
    required this.ctrl,
    required this.indexNumber,
    required this.lesson,
  });

  Future<void> _copyTeacher(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: lesson.teacherName));
    if (!context.mounted) return;
    final staffUrl = ctrl.settings.schoolStaffUrl.trim();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          staffUrl.isNotEmpty
              ? 'Скопировано: ${lesson.teacherName} · открываю сайт школы'
              : 'Скопировано: ${lesson.teacherName}',
        ),
      ),
    );
    if (staffUrl.isNotEmpty) {
      await launchExternalUrl(context, staffUrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final settings = ctrl.settings;
    final tests = lesson.testMaterials;
    final secondaries = lesson.secondaryMaterials;

    final teacherDisplay = settings.teacherFullFormat
        ? lesson.teacherName
        : MeshUpFilenameFormatter.formatTeacher(lesson.teacherName, 'short');

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showLessonDetailSheet(context, ctrl, lesson),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: lesson number, time, room, marks
              Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: lesson.isCanceled
                          ? cs.error.withValues(alpha: 0.16)
                          : cs.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$indexNumber',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: lesson.isCanceled ? cs.error : cs.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (lesson.startTime.isNotEmpty)
                    Text(
                      '${lesson.startTime}–${lesson.endTime}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  if (lesson.room.isNotEmpty) ...[
                    Text(' · ', style: TextStyle(color: cs.onSurfaceVariant)),
                    Text(
                      lesson.room,
                      style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                  const Spacer(),
                  if (lesson.isCanceled)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: cs.error.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Отменён',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.error,
                        ),
                      ),
                    ),
                  if (lesson.homeworkDone)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: const Color(0xFF10B981),
                      ),
                    ),
                  ...lesson.marks.map(
                    (m) => Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => showMarkDetailSheet(context, ctrl, m),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: _markBadgeColor(cs, m).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _markBadgeColor(cs, m).withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            m.displayText,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: _markBadgeColor(cs, m),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                lesson.subjectName,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  decoration: lesson.isCanceled ? TextDecoration.lineThrough : null,
                ),
              ),
              if (settings.showTeacher && lesson.teacherName.isNotEmpty) ...[
                const SizedBox(height: 6),
                if (lesson.isReplacement)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _copyTeacher(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.swap_horiz_rounded, size: 15, color: Colors.amber),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Замена · $teacherDisplay',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.amber,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            settings.schoolStaffUrl.trim().isNotEmpty
                                ? Icons.open_in_new_rounded
                                : Icons.copy_rounded,
                            size: 13,
                            color: Colors.amber,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Text(
                    teacherDisplay,
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
              ],
              if (lesson.homeworkText.isNotEmpty) ...[
                const SizedBox(height: 10),
                ClickableHomeworkText(
                  text: lesson.homeworkText,
                  enableLinks: settings.directHomeworkLinks,
                  maxLines: 3,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    color: cs.onSurface.withValues(alpha: 0.9),
                  ),
                ),
              ],
              if (settings.showCdzButtons && (tests.isNotEmpty || secondaries.isNotEmpty)) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...tests.map((mat) {
                      final lrs = lesson.lrsResults[mat.lookupKey] ?? lesson.lrsResults[mat.id];
                      return _InlineCdzPill(
                        material: mat,
                        lrs: settings.showCdzResults ? lrs : null,
                        isTest: true,
                        onTap: () => openCdzMaterial(
                          context,
                          ctrl,
                          material: mat,
                          homeworkEntryId: lesson.homeworkEntryId,
                          lessonToRefreshLrs: lesson,
                        ),
                      );
                    }),
                    ...secondaries.map(
                      (mat) => _InlineCdzPill(
                        material: mat,
                        isTest: false,
                        onTap: () => openCdzMaterial(
                          context,
                          ctrl,
                          material: mat,
                          homeworkEntryId: lesson.homeworkEntryId,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (lesson.attachments.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.attach_file_rounded, size: 15, color: cs.primary),
                    const SizedBox(width: 4),
                    Text(
                      'Вложений: ${lesson.attachments.length} · нажмите, чтобы скачать',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Color _markBadgeColor(ColorScheme cs, MarkItem m) {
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
}

class _InlineCdzPill extends StatelessWidget {
  final CdzMaterial material;
  final LrsResult? lrs;
  final bool isTest;
  final VoidCallback onTap;

  const _InlineCdzPill({
    required this.material,
    this.lrs,
    required this.isTest,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = isTest ? cs.secondary : cs.onSurfaceVariant;
    final hasScore = lrs != null && lrs!.isCompleted;
    Color? scoreColor;
    if (lrs != null) {
      final p = lrs!.percent;
      if (!lrs!.isCompleted) {
        scoreColor = Colors.amber;
      } else if (p != null && p >= 75) {
        scoreColor = const Color(0xFF10B981);
      } else if (p != null && p >= 50) {
        scoreColor = Colors.amber;
      } else {
        scoreColor = cs.error;
      }
    }

    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: isTest ? 0.14 : 0.10),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: tint.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isTest
                  ? (hasScore ? Icons.replay_rounded : Icons.play_arrow_rounded)
                  : Icons.menu_book_rounded,
              size: 16,
              color: isTest ? cs.secondary : cs.primary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                material.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isTest ? cs.onSurface : cs.onSurfaceVariant,
                ),
              ),
            ),
            if (lrs != null && scoreColor != null) ...[
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: scoreColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  lrs!.badgeText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: scoreColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FoodBreakCard extends StatefulWidget {
  final int breakNumber;
  final int? minutes;
  final List<MealComplex> complexes;

  const _FoodBreakCard({
    required this.breakNumber,
    this.minutes,
    required this.complexes,
  });

  @override
  State<_FoodBreakCard> createState() => _FoodBreakCardState();
}

class _FoodBreakCardState extends State<_FoodBreakCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final first = widget.complexes.first;
    final label = [
      'Перемена ${widget.breakNumber}',
      if (widget.minutes != null) '${widget.minutes} мин',
      first.name,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.restaurant_rounded,
                    size: 17,
                    color: Color(0xFF10B981),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ),
                  if (first.priceRub > 0)
                    Text(
                      '${first.priceRub.toStringAsFixed(0)} ₽',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
              if (_expanded) ...[
                const SizedBox(height: 8),
                ...widget.complexes.map((c) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.complexes.length > 1)
                          Text(
                            '${c.name}${c.calories > 0 ? ' · ${c.calories} ккал' : ''}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ...c.dishes.map(
                          (d) => Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '• ${d.name}',
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                if (d.weightGram > 0 || d.calories > 0)
                                  Text(
                                    [
                                      if (d.weightGram > 0) '${d.weightGram} г',
                                      if (d.calories > 0) '${d.calories} ккал',
                                    ].join(' · '),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

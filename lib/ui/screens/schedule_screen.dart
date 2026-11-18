import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/clickable_homework_text.dart';
import '../widgets/lesson_detail_sheet.dart';
import '../widgets/mark_badge.dart';
import '../widgets/mark_detail_sheet.dart';

class ScheduleScreen extends StatefulWidget {
  final AppController ctrl;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenSchoolFood;

  const ScheduleScreen({
    super.key,
    required this.ctrl,
    required this.onOpenProfile,
    required this.onOpenSchoolFood,
  });

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  static const int _initialPage = 500;
  late final DateTime _anchorToday;
  late final PageController _pageCtrl;
  bool _syncingPage = false;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _anchorToday = MeshDateUtils.dateOnly(DateTime.now());
    final offset = widget.ctrl.selectedDate.difference(_anchorToday).inDays;
    _pageCtrl = PageController(initialPage: _initialPage + offset);
    // Refresh live lesson countdown once per minute
    _clockTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (mounted && widget.ctrl.settings.showLessonTimer) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  DateTime _dateForPage(int page) =>
      _anchorToday.add(Duration(days: page - _initialPage));

  void _jumpToDate(DateTime target) {
    final clean = MeshDateUtils.dateOnly(target);
    final targetPage = _initialPage + clean.difference(_anchorToday).inDays;
    _syncingPage = true;
    widget.ctrl.selectDate(clean);
    if (_pageCtrl.hasClients) {
      _pageCtrl.jumpToPage(targetPage);
    }
    _syncingPage = false;
  }

  Future<void> _pickCalendarDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.ctrl.selectedDate,
      firstDate: DateTime(_anchorToday.year - 2, 8, 1),
      lastDate: DateTime(_anchorToday.year + 2, 7, 31),
    );
    if (picked != null && mounted) {
      _jumpToDate(picked);
    }
  }

  void _handleAvatarTap() {
    final prof = widget.ctrl.profile;
    if (prof != null && prof.children.length > 1) {
      showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Выберите ученика',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              ...List.generate(prof.children.length, (i) {
                final ch = prof.children[i];
                final selected = i == prof.selectedChildIndex;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor:
                        Theme.of(ctx).colorScheme.primaryContainer,
                    child: Text(
                      ch.initials,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                    ),
                  ),
                  title: Text(
                    ch.fullName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: ch.className.isNotEmpty ? Text(ch.className) : null,
                  trailing: selected
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: Theme.of(ctx).colorScheme.primary,
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.ctrl.selectChild(i);
                  },
                );
              }),
            ],
          ),
        ),
      );
      return;
    }
    widget.onOpenProfile();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final selected = ctrl.selectedDate;
    final today = MeshDateUtils.dateOnly(DateTime.now());
    final isToday = selected == today;
    final monday = MeshDateUtils.mondayOf(selected);
    final initials = ctrl.profile?.initials ?? 'М';

    return Scaffold(
      backgroundColor: cs.surface,
      body: Column(
        children: [
          // Official «Дневник МЭШ»-style unified header + 7-day week strip
          Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: cs.outline, width: 1)),
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
                    child: Row(
                      children: [
                        InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _handleAvatarTap,
                          child: Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              initials,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: cs.primary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'День',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (!isToday) ...[
                          const SizedBox(width: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _jumpToDate(today),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: cs.primaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Сегодня',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: cs.primary,
                                ),
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: _pickCalendarDate,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  MeshDateUtils.monthName(selected),
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: cs.primary,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                  color: cs.primary,
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Обновить',
                          icon: ctrl.isLoading
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: cs.primary,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 21),
                          onPressed:
                              ctrl.isLoading ? null : () => ctrl.refreshAll(),
                        ),
                      ],
                    ),
                  ),
                  // 7-day strip with horizontal swipe to shift week
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragEnd: (details) {
                      final vx = details.primaryVelocity ?? 0;
                      if (vx.abs() < 180) return;
                      final delta = vx < 0 ? 7 : -7;
                      _jumpToDate(selected.add(Duration(days: delta)));
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
                      child: Row(
                        children: List.generate(7, (i) {
                          final day = monday.add(Duration(days: i));
                          final active = day == selected;
                          final dayIsToday = day == today;
                          final dayIso = MeshDateUtils.toIsoDate(day);
                          final hasLessons =
                              ctrl.lessonsForDate(dayIso).isNotEmpty;

                          return Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _jumpToDate(day),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      MeshDateUtils.shortWeekday(day),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: active
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: active
                                            ? cs.primary
                                            : (i >= 5
                                                ? cs.onSurfaceVariant
                                                    .withValues(alpha: 0.7)
                                                : cs.onSurfaceVariant),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Container(
                                      width: 34,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: active
                                            ? cs.primary
                                            : Colors.transparent,
                                        shape: BoxShape.circle,
                                        border: !active && dayIsToday
                                            ? Border.all(
                                                color: cs.primary,
                                                width: 1.4,
                                              )
                                            : null,
                                      ),
                                      child: Text(
                                        '${day.day}',
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight:
                                              active || dayIsToday
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                          color: active
                                              ? Colors.white
                                              : (dayIsToday
                                                  ? cs.primary
                                                  : cs.onSurface),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      width: 4,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: hasLessons && !active
                                            ? cs.primary.withValues(alpha: 0.5)
                                            : Colors.transparent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageCtrl,
              onPageChanged: (page) {
                if (_syncingPage) return;
                ctrl.selectDate(_dateForPage(page));
              },
              itemBuilder: (context, page) {
                final day = _dateForPage(page);
                return _DayScheduleList(
                  ctrl: ctrl,
                  date: day,
                  onShiftWeek: (days) =>
                      _jumpToDate(day.add(Duration(days: days))),
                  onOpenSchoolFood: widget.onOpenSchoolFood,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DayScheduleList extends StatelessWidget {
  final AppController ctrl;
  final DateTime date;
  final ValueChanged<int> onShiftWeek;
  final VoidCallback onOpenSchoolFood;

  const _DayScheduleList({
    required this.ctrl,
    required this.date,
    required this.onShiftWeek,
    required this.onOpenSchoolFood,
  });

  List<MealComplex> _mealsForBreak(int breakNum, List<MealComplex> dayMeals) {
    final food = ctrl.settings.food;
    if (!food.enabled || dayMeals.isEmpty) return const [];

    final wantedKinds = <String>{};
    if (food.breakfastBreak == breakNum) wantedKinds.add('breakfast');
    if (food.lunchBreak == breakNum) wantedKinds.add('lunch');
    if (food.snackBreak == breakNum) wantedKinds.add('snack');
    if (wantedKinds.isEmpty) return const [];

    return dayMeals.where((c) => wantedKinds.contains(c.kind)).toList();
  }

  /// Returns live status text for a lesson on today's schedule, or null otherwise.
  ({String text, double? progress})? _liveTimerFor(
    LessonItem lesson,
    LessonItem? prevLesson,
    DateTime now,
  ) {
    if (!ctrl.settings.showLessonTimer || lesson.isCanceled) return null;
    if (MeshDateUtils.dateOnly(now) != MeshDateUtils.dateOnly(date)) {
      return null;
    }
    final startM = MeshDateUtils.minutesFromHhMm(lesson.startTime);
    final endM = MeshDateUtils.minutesFromHhMm(lesson.endTime);
    if (startM == null || endM == null || endM <= startM) return null;

    final nowM = now.hour * 60 + now.minute;
    if (nowM >= startM && nowM < endM) {
      final left = endM - nowM;
      final prog = ((nowM - startM) / (endM - startM)).clamp(0.02, 0.99);
      return (
        text: 'Идёт урок · осталось $left мин',
        progress: prog,
      );
    }

    final prevEnd = prevLesson != null
        ? MeshDateUtils.minutesFromHhMm(prevLesson.endTime)
        : null;
    final untilStart = startM - nowM;
    if (untilStart > 0 &&
        untilStart <= 45 &&
        (prevEnd == null || nowM >= prevEnd)) {
      return (
        text: 'Урок начнётся через $untilStart мин',
        progress: null,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = ctrl.settings;
    final iso = MeshDateUtils.toIsoDate(date);
    final lessons = ctrl.lessonsForDate(iso);
    final dayMeals = ctrl.mealsForDate(iso);
    final loadingWeek = ctrl.isWeekLoading(date) || ctrl.isLoading;
    final schedErr = ctrl.scheduleError;
    final now = DateTime.now();

    final countText = lessons.isEmpty
        ? MeshDateUtils.formatDayHeader(date)
        : '${MeshDateUtils.pluralLessons(lessons.length)}, ${MeshDateUtils.dayMonthGenitive(date)}';

    final headerRow = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              countText,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onShiftWeek(-7),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.chevron_left_rounded,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 2),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onShiftWeek(7),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );

    if (lessons.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ctrl.loadWeek(date, force: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
          children: [
            headerRow,
            const SizedBox(height: 44),
            if (loadingWeek) ...[
              const Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(height: 14),
              Text(
                'Загружаем расписание...',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
              ),
            ] else if (schedErr != null) ...[
              Icon(
                Icons.sync_problem_rounded,
                size: 48,
                color: cs.onSurfaceVariant.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 12),
              Text(
                schedErr,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              Center(
                child: FilledButton.tonalIcon(
                  onPressed: () => ctrl.loadWeek(date, force: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Повторить загрузку'),
                ),
              ),
            ] else ...[
              Icon(
                Icons.wb_sunny_outlined,
                size: 50,
                color: cs.onSurfaceVariant.withValues(alpha: 0.55),
              ),
              const SizedBox(height: 12),
              const Text(
                'Уроков нет',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Можно отдохнуть или проверить задания на другие дни',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      );
    }

    final children = <Widget>[headerRow];
    final cardGap = s.compactCards ? 7.0 : 10.0;

    for (var i = 0; i < lessons.length; i++) {
      final lesson = lessons[i];
      final prev = i > 0 ? lessons[i - 1] : null;
      final live = _liveTimerFor(lesson, prev, now);

      children.add(
        _LessonCard(
          ctrl: ctrl,
          indexNumber: i + 1,
          lesson: lesson,
          liveStatus: live,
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
        final breakMeals = _mealsForBreak(breakNumber, dayMeals);

        if (breakMeals.isNotEmpty) {
          children.add(
            _FoodBreakCard(
              breakNumber: breakNumber,
              startTime: lesson.endTime,
              endTime: next.startTime,
              minutes: diffMin,
              complexes: breakMeals,
              onOpenFullMenu: onOpenSchoolFood,
            ),
          );
        } else if (s.showBreaks && diffMin != null && diffMin > 0) {
          children.add(
            _BreakDividerRow(
              minutes: diffMin,
              startTime: lesson.endTime,
              endTime: next.startTime,
              compact: s.compactCards,
            ),
          );
        } else {
          children.add(SizedBox(height: cardGap));
        }
      }
    }

    return RefreshIndicator(
      onRefresh: () => ctrl.loadWeek(date, force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          14,
          s.compactCards ? 8 : 12,
          14,
          28,
        ),
        children: children,
      ),
    );
  }
}

/// Calm single-line break row matching official «Дневник МЭШ»:
/// `Перемена 10 минут                     09:45–09:55`
class _BreakDividerRow extends StatelessWidget {
  final int minutes;
  final String startTime;
  final String endTime;
  final bool compact;

  const _BreakDividerRow({
    required this.minutes,
    required this.startTime,
    required this.endTime,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final muted =
        Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.8);
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: compact ? 5 : 8,
      ),
      child: Row(
        children: [
          Icon(Icons.directions_walk_rounded, size: 14, color: muted),
          const SizedBox(width: 6),
          Text(
            'Перемена ${MeshDateUtils.pluralMinutes(minutes)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
          const Spacer(),
          if (startTime.isNotEmpty && endTime.isNotEmpty)
            Text(
              '$startTime–$endTime',
              style: TextStyle(fontSize: 12, color: muted),
            ),
        ],
      ),
    );
  }
}

class _LessonCard extends StatelessWidget {
  final AppController ctrl;
  final int indexNumber;
  final LessonItem lesson;
  final ({String text, double? progress})? liveStatus;

  const _LessonCard({
    required this.ctrl,
    required this.indexNumber,
    required this.lesson,
    this.liveStatus,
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
    final AppSettings s = ctrl.settings;
    final tests = lesson.testMaterials;
    final secondaries = lesson.secondaryMaterials;
    final controlLabel = lesson.controlBadgeLabel;
    final sourceLabel = lesson.sourceBadgeLabel;
    final pad = s.compactCards ? 11.0 : 14.0;
    final radius = s.cardRadius.clamp(10.0, 26.0);

    final teacherDisplay = lesson.teacherName.isEmpty
        ? ''
        : MeshUpFilenameFormatter.formatTeacher(
            lesson.teacherName,
            s.teacherFormat,
          );

    final showCdzRow =
        s.showCdzButtons && (tests.isNotEmpty || secondaries.isNotEmpty);
    final showCountersFallback = !showCdzRow &&
        (lesson.hwCountExecute > 0 || lesson.hwCountLearn > 0);
    final hasHomeworkSection = s.showHomeworkOnCard &&
        (lesson.homeworkText.isNotEmpty ||
            showCdzRow ||
            showCountersFallback ||
            lesson.attachments.isNotEmpty);

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(
          color: liveStatus != null
              ? cs.primary.withValues(alpha: 0.65)
              : cs.outline,
          width: liveStatus != null ? 1.3 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: () => showLessonDetailSheet(context, ctrl, lesson),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.all(pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top meta row like official «Дневник МЭШ»: `1 урок  09:00–09:45   каб. 24`
                  Row(
                    children: [
                      Text(
                        lesson.isExtracurricular
                            ? (sourceLabel ?? 'Занятие')
                            : '$indexNumber урок',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: lesson.isCanceled
                              ? cs.error
                              : cs.onSurfaceVariant,
                        ),
                      ),
                      if (lesson.startTime.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Text(
                          '${lesson.startTime}–${lesson.endTime}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (lesson.linkToJoin.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.videocam_outlined,
                          size: 15,
                          color: cs.primary,
                        ),
                      ],
                      const Spacer(),
                      if (lesson.isCanceled)
                        _MiniTag(label: 'Отменён', color: cs.error)
                      else if (lesson.isMissed)
                        const _MiniTag(
                          label: 'Пропуск',
                          color: MeshTheme.markThree,
                        )
                      else if (lesson.room.isNotEmpty)
                        Flexible(
                          child: Text(
                            lesson.room,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: s.compactCards ? 5 : 7),

                  // Subject title + right-side mark tile(s) (exact official MESH placement)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              lesson.subjectName,
                              style: TextStyle(
                                fontSize: s.compactCards ? 15.5 : 16.5,
                                fontWeight: FontWeight.w800,
                                height: 1.22,
                                decoration: lesson.isCanceled
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: lesson.isCanceled
                                    ? cs.onSurfaceVariant
                                    : cs.onSurface,
                              ),
                            ),
                            if (controlLabel != null) ...[
                              const SizedBox(height: 5),
                              _MiniTag(label: controlLabel, color: cs.error),
                            ],
                            if (s.showTeacher && teacherDisplay.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              if (lesson.isReplacement)
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => _copyTeacher(context),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: MeshTheme.markThree
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: MeshTheme.markThree
                                            .withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.swap_horiz_rounded,
                                          size: 14,
                                          color: MeshTheme.markThree,
                                        ),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            'Замена · $teacherDisplay',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: MeshTheme.markThree,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          s.schoolStaffUrl.trim().isNotEmpty
                                              ? Icons.open_in_new_rounded
                                              : Icons.copy_rounded,
                                          size: 12,
                                          color: MeshTheme.markThree,
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                Text(
                                  teacherDisplay,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                      if (lesson.marks.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: lesson.marks
                              .map(
                                (m) => Padding(
                                  padding: const EdgeInsets.only(left: 5),
                                  child: MarkTileBadge(
                                    mark: m,
                                    settings: s,
                                    size: 36,
                                    onTap: () =>
                                        showMarkDetailSheet(context, ctrl, m),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),

                  if (s.showLessonTopicOnCard &&
                      lesson.lessonTopic.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      lesson.lessonTopic,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontStyle: FontStyle.italic,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],

                  // Inline Домашнее задание section (familiar official MESH card block + МЭШап ЦДЗ)
                  if (hasHomeworkSection) ...[
                    SizedBox(height: s.compactCards ? 8 : 10),
                    Divider(height: 1, color: cs.outlineVariant),
                    SizedBox(height: s.compactCards ? 7 : 9),
                    Row(
                      children: [
                        Text(
                          'Домашнее задание',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        if (lesson.homeworkDone) ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 14,
                            color: MeshTheme.markFive,
                          ),
                          const SizedBox(width: 3),
                          const Text(
                            'Выполнено',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: MeshTheme.markFive,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (lesson.homeworkText.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      ClickableHomeworkText(
                        text: lesson.homeworkText,
                        enableLinks: s.directHomeworkLinks,
                        maxLines: s.compactCards ? 2 : 3,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.34,
                          color: cs.onSurface.withValues(alpha: 0.92),
                        ),
                      ),
                    ],
                    if (showCountersFallback) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        children: [
                          if (lesson.hwCountExecute > 0)
                            Text(
                              '${lesson.hwCountExecute} для выполнения',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: MeshTheme.markThree,
                              ),
                            ),
                          if (lesson.hwCountLearn > 0)
                            Text(
                              '${lesson.hwCountLearn} для изучения',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: cs.secondary,
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (showCdzRow) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          ...tests.map((mat) {
                            final lrs = lesson.lrsResults[mat.lookupKey] ??
                                lesson.lrsResults[mat.id];
                            return _InlineCdzPill(
                              material: mat,
                              lrs: s.showCdzResults ? lrs : null,
                              isTest: true,
                              onTap: () => openCdzMaterial(
                                context,
                                ctrl,
                                material: mat,
                                homeworkEntryId:
                                    mat.homeworkEntryId ?? lesson.homeworkEntryId,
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
                                homeworkEntryId:
                                    mat.homeworkEntryId ?? lesson.homeworkEntryId,
                                lessonToRefreshLrs: lesson,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (lesson.attachments.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          Icon(
                            Icons.attach_file_rounded,
                            size: 15,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              lesson.attachments.length == 1
                                  ? lesson.attachments.first.name
                                  : 'Файлов прикреплено: ${lesson.attachments.length}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cs.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ],
              ),
            ),

            // Official MESH-style active/upcoming lesson banner at card bottom
            if (liveStatus != null) ...[
              if (liveStatus!.progress != null)
                LinearProgressIndicator(
                  value: liveStatus!.progress,
                  minHeight: 2.5,
                  backgroundColor: cs.primary.withValues(alpha: 0.12),
                  color: cs.primary,
                ),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                color: cs.primaryContainer,
                child: Row(
                  children: [
                    Icon(
                      liveStatus!.progress != null
                          ? Icons.timelapse_rounded
                          : Icons.play_circle_fill_rounded,
                      size: 15,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      liveStatus!.text,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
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
    final tint = isTest ? cs.primary : cs.secondary;
    final done = lrs?.isCompleted == true;

    Color scoreTint = MeshTheme.markThree;
    final pct = lrs?.percent;
    if (done && pct != null) {
      if (pct >= 75) {
        scoreTint = MeshTheme.markFive;
      } else if (pct >= 50) {
        scoreTint = MeshTheme.markThree;
      } else {
        scoreTint = MeshTheme.markTwo;
      }
    }

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tint.withValues(alpha: 0.34)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isTest
                  ? (done ? Icons.replay_rounded : Icons.play_arrow_rounded)
                  : Icons.menu_book_rounded,
              size: 15,
              color: tint,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                isTest
                    ? (done ? material.title : 'Пройти: ${material.title}')
                    : material.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: tint,
                ),
              ),
            ),
            if (lrs != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: scoreTint.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  lrs!.badgeText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: scoreTint,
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
  final String startTime;
  final String endTime;
  final int? minutes;
  final List<MealComplex> complexes;
  final VoidCallback onOpenFullMenu;

  const _FoodBreakCard({
    required this.breakNumber,
    required this.startTime,
    required this.endTime,
    this.minutes,
    required this.complexes,
    required this.onOpenFullMenu,
  });

  @override
  State<_FoodBreakCard> createState() => _FoodBreakCardState();
}

class _FoodBreakCardState extends State<_FoodBreakCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const foodTint = MeshTheme.markFive;
    final first = widget.complexes.first;
    final summary = first.dishes.map((d) => d.name).take(2).join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: foodTint.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: foodTint.withValues(alpha: 0.30)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.restaurant_rounded,
                    size: 16,
                    color: foodTint,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      [
                        widget.complexes.map((c) => c.kindTitle).join(' + '),
                        if (widget.minutes != null)
                          'перемена ${widget.minutes} мин',
                      ].join(' · '),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: foodTint,
                      ),
                    ),
                  ),
                  if (first.priceRub > 0)
                    Text(
                      '${first.priceRub.toStringAsFixed(0)} ₽',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
              if (!_expanded && summary.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
              if (_expanded) ...[
                const SizedBox(height: 8),
                ...widget.complexes.map(
                  (cx) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.complexes.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              cx.name,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ...cx.dishes.map(
                          (d) => Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '• ',
                                  style:
                                      TextStyle(color: cs.onSurfaceVariant),
                                ),
                                Expanded(
                                  child: Text(
                                    d.name,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                if (d.displayWeight.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: Text(
                                      d.displayWeight,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: widget.onOpenFullMenu,
                    child: const Text(
                      'Всё меню и баланс →',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

import '../../features/frog_guide/companion/world.dart';
import '../../features/frog_guide/target.dart';
import '../../features/frog_guide/companion/events.dart';
import '../../features/frog_guide/companion/lane.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../studio/studio_host.dart';
import '../studio/studio_block.dart';
import 'native_sections.dart';
import 'frame_rules_editor.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/custom_event.dart';
import '../../core/models/mesh_models.dart';
import '../../core/models/schedule_day.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/clickable_homework_text.dart';
import '../widgets/lesson_detail_sheet.dart';
import '../widgets/mark_badge.dart';
import '../widgets/mark_detail_sheet.dart';
import '../widgets/pinned_materials_widgets.dart';
import 'custom_events_screen.dart';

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
  static const int _initialPage = 4096;
  late final DateTime _anchorToday;
  late final PageController _pageCtrl;
  bool _syncingPage = false;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _anchorToday = MeshDateUtils.dateOnly(DateTime.now());
    final offset = _offset(widget.ctrl.selectedDate);
    _pageCtrl = PageController(initialPage: _initialPage + offset);
    widget.ctrl.dateChanges.addListener(_syncExternalDate);
    // Refresh live lesson countdown once per minute
    _clockTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    widget.ctrl.dateChanges.removeListener(_syncExternalDate);
    _clockTimer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  int _offset(DateTime d) => DateTime.utc(d.year,d.month,d.day).difference(DateTime.utc(_anchorToday.year,_anchorToday.month,_anchorToday.day)).inDays;
  DateTime _dateForPage(int page) => DateTime(_anchorToday.year,_anchorToday.month,_anchorToday.day+page-_initialPage);

  @override
  void didUpdateWidget(ScheduleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ctrl != widget.ctrl) {
      oldWidget.ctrl.dateChanges.removeListener(_syncExternalDate);
      widget.ctrl.dateChanges.addListener(_syncExternalDate);
      _syncExternalDate();
    }
  }

  void _syncExternalDate() {
    if (_syncingPage || !_pageCtrl.hasClients) return;
    final page = _initialPage + _offset(widget.ctrl.selectedDate);
    // A swipe already moved the pager. Only jump for external changes.
    if (_pageCtrl.page?.round() != page) _pageCtrl.jumpToPage(page);
  }

  void _jumpToDate(DateTime target) {
    final clean = MeshDateUtils.dateOnly(target);
    final changed = clean != widget.ctrl.selectedDate;
    final targetPage = _initialPage + _offset(clean);
    _syncingPage = true;
    widget.ctrl.selectDate(clean);
    if (_pageCtrl.hasClients) {
      if (((_pageCtrl.page??targetPage)-targetPage).abs() <= 1) {
        _pageCtrl.animateToPage(targetPage,duration:const Duration(milliseconds:220),curve:Curves.easeOutCubic);
      } else { _pageCtrl.jumpToPage(targetPage); }
    }
    _syncingPage = false;
    if (changed) FrogScope.react(context, FrogPlace.schedule, FrogCue.dayBrowsed);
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

  String _adaptiveHeaderName(
    BuildContext context,
    String raw,
    double maxWidth,
    TextStyle style,
  ) {
    final clean = raw.trim();
    if (clean.isEmpty) return 'Расписание';
    final words = clean
        .split(RegExp(r'\s+'))
        .where((word) => word.trim().isNotEmpty)
        .toList();
    final candidates = <String>[
      clean,
      if (words.length >= 2)
        '${words.first} ${words[1].substring(0, 1).toUpperCase()}.',
      if (words.isNotEmpty) words.first,
      if (words.length > 1) words.last,
    ];
    final scaler = MediaQuery.textScalerOf(context);
    for (final candidate in candidates) {
      final painter = TextPainter(
        text: TextSpan(text: candidate, style: style),
        maxLines: 1,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      if (painter.width <= maxWidth) return candidate;
    }
    // Keep the short form and let FittedBox shrink it instead of clipping to
    // a single letter like «Д…» on narrow screens or large system fonts.
    return candidates.length >= 3 ? candidates[2] : clean;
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
    final ctrl = widget.ctrl;
    return ListenableBuilder(
      listenable: ctrl.dateChanges,
      builder: _buildCalendar,
      child: Expanded(
            child: Builder(builder:(context){final scope=StudioScope.of(context)!;return PageView.builder(
              physics:scope.mode==StudioMode.gestures || scope.mode==StudioMode.off && scope.style.hasArea('schedule') ? const NeverScrollableScrollPhysics() : null,
              controller: _pageCtrl,
              onPageChanged: (page) {
                if (_syncingPage) return;
                final day = _dateForPage(page);
                if (day != ctrl.selectedDate) {
                  ctrl.selectDate(day);
                  FrogScope.react(context, FrogPlace.schedule, FrogCue.dayBrowsed);
                }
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
            );}),
          ),
    );
  }

  Widget _buildCalendar(BuildContext context, Widget? pager) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final selected = ctrl.selectedDate;
    final today = MeshDateUtils.dateOnly(DateTime.now());
    final isToday = selected == today;
    final monday = MeshDateUtils.mondayOf(selected);
    final initials = ctrl.profile?.initials ?? 'М';
    final child = ctrl.activeChild;
    final hasMultiChildren = (ctrl.profile?.children.length ?? 0) > 1;
    final rawHeaderName = child != null
        ? child.shortName
        : [ctrl.profile?.firstName ?? '', ctrl.profile?.lastName ?? '']
            .where((p) => p.trim().isNotEmpty)
            .join(' ');
    final headerTitle =
        rawHeaderName.trim().isNotEmpty ? rawHeaderName.trim() : 'Расписание';
    final headerClass = child?.className.trim() ?? '';
    final showYearCalShortcut = ctrl.settings
        .isMeshExtraEnabled(MeshExtraShortcut.scheduleYearCalendar);
    final showProfileHeader = ctrl.settings.showScheduleProfileHeader;
    final nameStyle = TextStyle(
      fontFamily: MeshFonts.display,
      fontSize: 20,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      color: cs.onSurface,
    );
    final monthName = MeshDateUtils.monthName(selected);
    // Reserve space for the «Сегодня» button (and chevron/menu) so the chosen
    // name form stays stable while the button slides in; FittedBox handles any
    // remaining width smoothly during the animation.
    final screenWidth = MediaQuery.sizeOf(context).width;
    final nameMaxWidth =
        (screenWidth - 232.0).clamp(72.0, 360.0).toDouble();
    final displayName =
        _adaptiveHeaderName(context, headerTitle, nameMaxWidth, nameStyle);

    return Scaffold(
      backgroundColor: cs.surface,
      body: StudioHost(ctrl:ctrl,area:'schedule',onUnboundSwipe:(side)=>_jumpToDate(DateTime(selected.year,selected.month,selected.day+(side==SwipeSide.left?1:-1))),local:[StudioAction('day.prev','Предыдущий день',()=>_jumpToDate(DateTime(selected.year,selected.month,selected.day-1))),StudioAction('day.next','Следующий день',()=>_jumpToDate(DateTime(selected.year,selected.month,selected.day+1)))],child:Column(
        children: [
          // Calm unified header + tonal 7-day week strip.
          Container(
            decoration: BoxDecoration(
              color: cs.surface,
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 4, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Tooltip(
                            message: hasMultiChildren
                                ? 'Выбрать ученика'
                                : 'Открыть профиль',
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: InkWell(
                                key: const ValueKey('schedule_profile_button'),
                                borderRadius: BorderRadius.circular(14),
                                onTap: _handleAvatarTap,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    children: [
                                      if (showProfileHeader) ...[
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor: cs.primaryContainer,
                                          child: Text(
                                            initials,
                                            style: TextStyle(
                                              fontFamily: MeshFonts.display,
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: cs.primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 9),
                                      ],
                                      Expanded(
                                        child: showProfileHeader
                                            ? Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    child: Text(
                                                      displayName,
                                                      key: const ValueKey(
                                                          'schedule_header_name'),
                                                      maxLines: 1,
                                                      style: nameStyle,
                                                    ),
                                                  ),
                                                  if (headerClass.isNotEmpty)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 1),
                                                      child: Text(
                                                        headerClass,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontFamily:
                                                              MeshFonts.body,
                                                          fontSize: 12,
                                                          color: cs
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              )
                                            : Text(
                                                'Расписание',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: nameStyle,
                                              ),
                                      ),
                                      if (showProfileHeader && hasMultiChildren)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(left: 4),
                                          child: Icon(
                                            Icons.unfold_more_rounded,
                                            size: 16,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        FrogMomentLane(ctrl:ctrl,place:FrogPlace.schedule,preferBody:true),
                        // The return-to-today button slides in and pushes the
                        // identity block smoothly instead of popping in.
                        AnimatedSize(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.centerRight,
                          clipBehavior: Clip.hardEdge,
                          child: isToday
                              ? const SizedBox(width: 0, height: 44)
                              : Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: Tooltip(
                                    message: 'Вернуться к сегодняшнему дню',
                                    child: Semantics(
                                      button: true,
                                      label: 'Сегодня',
                                      child: OutlinedButton(
                                        key: const ValueKey(
                                            'schedule_today_button'),
                                        onPressed: () => _jumpToDate(today),
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(44, 44),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          visualDensity:
                                              VisualDensity.standard,
                                          tapTargetSize:
                                              MaterialTapTargetSize.padded,
                                          shape: const StadiumBorder(),
                                          backgroundColor:
                                              cs.surfaceContainerHigh,
                                          side: BorderSide(
                                            color: cs.primary
                                                .withValues(alpha: 0.28),
                                          ),
                                          textStyle: TextStyle(
                                            fontFamily: MeshFonts.body,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        child: const Text('Сегодня'),
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        PopupMenuButton<String>(
                          key: const ValueKey('schedule_menu_button'),
                          tooltip: 'Ещё действия',
                          constraints: const BoxConstraints(
                            minWidth: 220,
                            maxWidth: 320,
                          ),
                          padding: const EdgeInsets.all(8),
                          icon: const Icon(Icons.more_horiz_rounded),
                          onSelected: (action) {
                            switch (action) {
                              case 'add':
                                showCustomEventEditorSheet(
                                  context,
                                  ctrl,
                                  initialDate: selected,
                                );
                                break;
                              case 'refresh':
                                ctrl.refreshAll();
                                break;
                              case 'year_calendar':
                                openNativeSection(
                                  context,
                                  ctrl,
                                  SchoolTileId.yearCalendar,
                                );
                                break;
                            }
                          },
                          itemBuilder: (ctx) => [
                            const PopupMenuItem(
                              value: 'add',
                              child: Row(
                                children: [
                                  Icon(Icons.add_rounded, size: 20),
                                  SizedBox(width: 12),
                                  Flexible(child: Text('Добавить событие')),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'refresh',
                              enabled: !ctrl.isLoading,
                              child: Row(
                                children: [
                                  if (ctrl.isLoading)
                                    const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  else
                                    const Icon(
                                      Icons.refresh_rounded,
                                      size: 20,
                                    ),
                                  const SizedBox(width: 12),
                                  Flexible(
                                    child: Text(
                                      ctrl.isLoading
                                          ? 'Обновление…'
                                          : 'Обновить',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (showYearCalShortcut)
                              const PopupMenuItem(
                                value: 'year_calendar',
                                child: Row(
                                  children: [
                                    Icon(Icons.date_range_rounded, size: 20),
                                    SizedBox(width: 12),
                                    Flexible(
                                      child: Text('Календарь учебного года'),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const FrogCaption(place:FrogPlace.schedule),
                  // Compact week band: month switcher and seven days share one
                  // tonal group instead of a separate tall month row.
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragEnd: (details) {
                      final vx = details.primaryVelocity ?? 0;
                      if (vx.abs() < 180) return;
                      final delta = vx < 0 ? 7 : -7;
                      _jumpToDate(selected.add(Duration(days: delta)));
                    },
                    child: Container(
                      key: const ValueKey('schedule_week_band'),
                      margin: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Row(
                        children: [
                          Tooltip(
                            message: 'Выбрать месяц или дату',
                            child: Semantics(
                              button: true,
                              label: 'Выбрать месяц или дату',
                              child: InkWell(
                                key: const ValueKey('schedule_month_button'),
                                borderRadius: BorderRadius.circular(12),
                                onTap: _pickCalendarDate,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                    minWidth: 44,
                                    maxWidth: 112,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                monthName,
                                                style: TextStyle(
                                                  fontFamily: MeshFonts.body,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: cs.primary,
                                                ),
                                              ),
                                              const SizedBox(width: 1),
                                              Icon(
                                                Icons
                                                    .keyboard_arrow_down_rounded,
                                                size: 18,
                                                color: cs.primary,
                                              ),
                                            ],
                                          ),
                                          if (selected.year != today.year)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  left: 1),
                                              child: Text(
                                                '${selected.year}',
                                                style: TextStyle(
                                                  fontFamily: MeshFonts.body,
                                                  fontSize: 10.5,
                                                  color: cs.onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Row(
                              children: List.generate(7, (i) {
                                final day = monday.add(Duration(days: i));
                                final active = day == selected;
                                final dayIsToday = day == today;
                                final dayIso = MeshDateUtils.toIsoDate(day);
                                final hasLessons =
                                    ctrl.lessonsForDate(dayIso).isNotEmpty ||
                                        (ctrl.settings
                                                .showCustomEventsInSchedule &&
                                            ctrl
                                                .customEventsForDate(day)
                                                .isNotEmpty);

                                return Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => _jumpToDate(day),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 2, vertical: 2),
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 120),
                                        curve: Curves.easeOut,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 6),
                                        decoration: BoxDecoration(
                                          color: active
                                              ? cs.surfaceContainerHigh
                                              : Colors.transparent,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: active
                                                ? cs.primary
                                                    .withValues(alpha: 0.35)
                                                : (dayIsToday
                                                    ? cs.primary.withValues(
                                                        alpha: 0.5)
                                                    : Colors.transparent),
                                            width: 1,
                                          ),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.center,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                MeshDateUtils.shortWeekday(day),
                                                style: TextStyle(
                                                  fontFamily: MeshFonts.body,
                                                  fontSize: 11,
                                                  height: 1.1,
                                                  fontWeight: active
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                  color: active
                                                      ? cs.primary
                                                      : cs.onSurfaceVariant,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                '${day.day}',
                                                style: TextStyle(
                                                  fontFamily: MeshFonts.mono,
                                                  fontSize: 14,
                                                  height: 1.1,
                                                  fontWeight: FontWeight.w500,
                                                  color: active
                                                      ? cs.primary
                                                      : (dayIsToday
                                                          ? cs.primary
                                                          : cs.onSurface),
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Container(
                                                width: 4,
                                                height: 4,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: hasLessons
                                                      ? (active
                                                          ? cs.secondary
                                                          : cs.secondary
                                                              .withValues(
                                                                  alpha: 0.7))
                                                      : Colors.transparent,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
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
          pager!,
        ],
      )),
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
    if (lesson.isCanceled) return null;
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
    final allVisibleLessons = ctrl.lessonsForDate(iso);
    final lessons =
        allVisibleLessons.where((l) => !l.isExtraEvent).toList();
    final afterSchoolMesh =
        allVisibleLessons.where((l) => l.isExtraEvent).toList();
    final customEvents = s.showCustomEventsInSchedule
        ? ctrl.customEventsForDate(date)
        : const <CustomEvent>[];
    final owner = ctrl.dayOrderOwner;
    final day =
        ScheduleDay(allVisibleLessons, customEvents, ctrl.orderForDay(iso));
    final hasAnyItem = day.entries.isNotEmpty;

    final dayMeals = ctrl.mealsForDate(iso);
    final loadingWeek = ctrl.isWeekLoading(date) || ctrl.isLoading;
    final schedErr = ctrl.scheduleError;
    final now = DateTime.now();

    final countParts = <String>[
      if (lessons.isNotEmpty) MeshDateUtils.pluralLessons(lessons.length),
      if (afterSchoolMesh.length + customEvents.length > 0)
        MeshDateUtils.pluralEvents(
          afterSchoolMesh.length + customEvents.length,
        ),
    ];
    final countText = countParts.isEmpty
        ? MeshDateUtils.formatDayHeader(date)
        : '${countParts.join(' · ')}, ${MeshDateUtils.dayMonthGenitive(date)}';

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
          if (hasAnyItem)
            PopupMenuButton<String>(
              tooltip: 'Порядок событий дня',
              icon: const Icon(Icons.sort),
              onSelected: (mode) async {
                if (mode == 'manual') {
                  final order = await _editDayOrder(context, day);
                  if (order != null) await ctrl.setDayOrder(owner, iso, order);
                } else {
                  await ctrl.setDayOrder(owner, iso,
                      mode == 'group' ? [ScheduleDay.groupedKey] : []);
                }
              },
              itemBuilder: (_) => [
                CheckedPopupMenuItem(
                    value: 'time',
                    checked: ctrl.orderForDay(iso).isEmpty,
                    child: const Text('Всё по времени')),
                CheckedPopupMenuItem(
                    value: 'manual',
                    checked: !day.grouped && ctrl.orderForDay(iso).isNotEmpty,
                    child: const Text('Расставить вручную…')),
                CheckedPopupMenuItem(
                    value: 'group',
                    checked: day.grouped,
                    child: const Text('С блоком «После уроков»')),
              ],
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

    if (!hasAnyItem) {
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
                'Своё событие можно добавить через меню ⋯ вверху',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
            ],
            NativeWebFallbackFooter(
                ctrl: ctrl, url: 'https://school.mos.ru/diary/schedules/day/'),
          ],
        ),
      );
    }

    final children = <Widget>[headerRow];
    final cardGap = s.compactCards ? 7.0 : 10.0;

    if (day.movedLessons.isNotEmpty) {
      children.add(const ListTile(
          leading: Icon(Icons.swap_vert),
          title: Text('Порядок уроков изменён'),
          subtitle: Text('Время начала и конца осталось прежним.')));
    }
    final official = day.chronological.where((e) => e.isLesson).toList();
    bool afterHeader = false;
    for (final (i, entry) in day.entries.indexed) {
      if (i > 0) children.add(SizedBox(height: cardGap));
      if (day.grouped && entry.afterLessons && !afterHeader) {
        afterHeader = true;
        children.add(const Padding(
            padding: EdgeInsets.fromLTRB(4, 16, 2, 8),
            child: Text('ПОСЛЕ УРОКОВ',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))));
      }
      final lesson = entry.lesson;
      if (lesson == null) {
        children.add(FrameCell(
            ctrl: ctrl,
            target: FrameTarget.personalEvent,
            day: date,
            now: now,
            title: entry.title,
            startTime: entry.start,
            builder: (frame) => _CustomEventScheduleCard(
                ctrl: ctrl,
                event: entry.personal!,
                dateIso: iso,
                frame: frame)));
        continue;
      }
      final number = day.lessonNumbers[entry.key] ?? 0;
      final prev = number > 1 ? official[number - 2].lesson : null;
      final live = number > 0 ? _liveTimerFor(lesson, prev, now) : null;
      children.add(FrameCell(
          ctrl: ctrl,
          target: entry.isLesson ? FrameTarget.lesson : FrameTarget.meshEvent,
          day: date,
          now: now,
          number: entry.isLesson ? number : null,
          title: entry.title,
          startTime: entry.start,
          active: live != null,
          builder: (frame) => FrogPlatform(FrogPlatformKind.lesson,(iso,entry.key),child:FrogTarget('schedule.card',child:_LessonCard(
          ctrl: ctrl,
          lesson: lesson,
          indexNumber: number,
          emphasizeTime: day.movedLessons.contains(entry.key),
          liveStatus: s.showLessonTimer ? live : null,
          frame: frame,
          onHideExtra: !lesson.isExtraEvent ? null : () async {
                final prevHidden = List<String>.from(
                  ctrl.settings.hiddenAfterSchoolKeys,
                );
                await ctrl.hideAfterSchoolLesson(lesson);
                if (!context.mounted) return;
                showAppSnackBar(context,
                  SnackBar(
                    content: Text('Скрыто: ${lesson.subjectName}'),
                    action: SnackBarAction(
                      label: 'Вернуть',
                      onPressed: () => ctrl.updateSettings(
                        ctrl.settings.copyWith(
                          hiddenAfterSchoolKeys: prevHidden,
                        ),
                      ),
                    ),
                  ),
                  dedupeKey: 'hide-after-school:${lesson.id}',
                );
              })))));
      // Breaks and meals belong to the real consecutive lessons, not to an
      // arbitrary pair created by dragging. Keep their real numbers and times.
      if (number > 0 &&
          number < official.length &&
          day.entries.skip(i + 1).where((e) => e.isLesson).firstOrNull?.key ==
              official[number].key) {
        final next = official[number].lesson!;
        final breakNumber = number;
        final endMin = MeshDateUtils.minutesFromHhMm(lesson.endTime);
        final startMin = MeshDateUtils.minutesFromHhMm(next.startTime);
        final diffMin =
            (endMin != null && startMin != null && startMin > endMin)
                ? startMin - endMin
                : null;
        final breakMeals = _mealsForBreak(breakNumber, dayMeals);

        if (breakMeals.isNotEmpty ||
            (s.showBreaks && diffMin != null && diffMin > 0)) {
          children.add(FrameCell(
              ctrl: ctrl,
              target: FrameTarget.recess,
              day: date,
              now: now,
              number: breakNumber,
              builder: (frame) {
                final border = frame == null
                    ? null
                    : Border.all(color: frame, width: s.blockBorderWidth);
                if (breakMeals.isNotEmpty)
                  return _FoodBreakCard(
                      border: border,
                      breakNumber: breakNumber,
                      startTime: lesson.endTime,
                      endTime: next.startTime,
                      minutes: diffMin,
                      complexes: breakMeals,
                      onOpenFullMenu: onOpenSchoolFood);
                return _BreakDividerRow(
                    border: border,
                    minutes: diffMin!,
                    startTime: lesson.endTime,
                    endTime: next.startTime,
                    compact: s.compactCards);
              }));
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
        children: [
          ...children,
          NativeWebFallbackFooter(
              ctrl: ctrl, url: 'https://school.mos.ru/diary/schedules/day/'),
        ],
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

  final Border? border;
  const _BreakDividerRow({
    this.border,
    required this.minutes,
    required this.startTime,
    required this.endTime,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final muted =
        Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.8);
    return Container(
      decoration: border == null
          ? null
          : BoxDecoration(
              border: border, borderRadius: BorderRadius.circular(14)),
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: compact ? 5 : 8,
      ),
      child: Row(
        children: [
          Icon(Icons.directions_walk_rounded, size: 14, color: muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Перемена ${MeshDateUtils.pluralMinutes(minutes)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: muted,
              ),
            ),
          ),
          if (startTime.isNotEmpty && endTime.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              '$startTime–$endTime',
              maxLines: 1,
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ],
      ),
    );
  }
}

Future<List<String>?> _editDayOrder(BuildContext context, ScheduleDay day) {
  final draft = List.of(day.entries);
  return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => StatefulBuilder(
          builder: (context, update) => FractionallySizedBox(
              heightFactor: .82,
              child: Column(children: [
                const ListTile(
                    title: Text('Свой порядок на этот день'),
                    subtitle: Text(
                        'Перетаскивайте за ручку. Время занятий не изменится.')),
                Expanded(
                    child: ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        itemCount: draft.length,
                        onReorder: (from, to) => update(() {
                              draft.insert(to > from ? to - 1 : to,
                                  draft.removeAt(from));
                            }),
                        itemBuilder: (_, i) => ListTile(
                            key: ValueKey(draft[i].key),
                            title: Text(draft[i].title),
                            subtitle: Text(draft[i].time),
                            trailing: ReorderableDragStartListener(
                                index: i,
                                child: const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Icon(Icons.drag_handle)))))),
                SafeArea(
                    top: false,
                    child: FilledButton(
                        onPressed: () => Navigator.pop(
                            sheet, draft.map((e) => e.key).toList()),
                        child: const Text('Сохранить порядок'))),
              ]))));
}

class _LessonCard extends StatelessWidget {
  final AppController ctrl;
  final int indexNumber;
  final LessonItem lesson;
  final ({String text, double? progress})? liveStatus;
  final VoidCallback? onHideExtra;
  final Color? frame;
  final bool emphasizeTime;

  const _LessonCard({
    required this.ctrl,
    required this.indexNumber,
    required this.lesson,
    this.liveStatus,
    this.onHideExtra,
    this.frame,
    this.emphasizeTime = false,
  });

  @override
  Widget build(BuildContext context) {
    final AppSettings s = ctrl.settings;
    final tests = lesson.testMaterials;
    final secondaries = s.materialMode == LessonMaterialMode.hidden
        ? const <CdzMaterial>[]
        : lesson.secondaryMaterials;
    final controlLabel =
        s.showsBadge(DiaryBadge.test) ? lesson.controlBadgeLabel : null;
    final sourceLabel =
        s.showsBadge(DiaryBadge.source) ? lesson.sourceBadgeLabel : null;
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
    final showCountersFallback = s.showsBadge(DiaryBadge.cdzCounts) &&
        !showCdzRow &&
        (lesson.hwCountExecute > 0 || lesson.hwCountLearn > 0);
    final hasPinnedForSubject = s.showPinnedFilesOnCard &&
        !lesson.isExtraEvent &&
        ctrl.pinnedMaterialsForSubject(lesson.subjectName).isNotEmpty;
    final hasHomeworkSection = s.showHomeworkOnCard &&
        (lesson.homeworkText.isNotEmpty ||
            showCdzRow ||
            showCountersFallback ||
            lesson.attachments.isNotEmpty);

    return StudioBlock(id:'lesson-${InteractionStyle.elementKey(lesson.id)}',role:'lesson',subject:lesson.subjectName,day:lesson.date,label:lesson.subjectName,open:()=>showLessonDetailSheet(context,ctrl,lesson),builder:(bg){final cs=StudioBlock.palette(context,bg);return Card(color:bg,
      clipBehavior: Clip.antiAlias,
      shape: MeshTheme.blockShape(
        s,
        frame: frame,
        radiusOverride: radius,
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
                  FrogTarget('schedule.lesson', child: Row(
                    children: [
                      Text(
                        (lesson.isExtracurricular || lesson.isExtraEvent || indexNumber <= 0)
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
                        StudioText('time',
                          '${lesson.startTime}–${lesson.endTime}',
                          style: TextStyle(
                            fontSize: emphasizeTime ? 15 : 12.5,
                            fontWeight: emphasizeTime
                                ? FontWeight.w900
                                : FontWeight.w500,
                            color: emphasizeTime
                                ? cs.primary
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (s.showsBadge(DiaryBadge.remote) &&
                          lesson.linkToJoin.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.videocam_outlined,
                          size: 15,
                          color: cs.primary,
                        ),
                      ],
                      const Spacer(),
                      if (s.showsBadge(DiaryBadge.canceled) &&
                          lesson.isCanceled)
                        _MiniTag(label: 'Отменён', color: cs.error)
                      else if (s.showsBadge(DiaryBadge.missed) &&
                          lesson.isMissed)
                        const _MiniTag(
                          label: 'Пропуск',
                          color: MeshTheme.markThree,
                        )
                      else if (s.showsBadge(DiaryBadge.room) &&
                          lesson.room.isNotEmpty)
                        Flexible(
                          child: StudioText(
                            'room',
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
                      if (onHideExtra != null) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: 'Убрать это событие из расписания',
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: onHideExtra,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  )),
                  SizedBox(height: s.compactCards ? 5 : 7),

                  // Subject title + right-side mark tile(s) (exact official MESH placement)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StudioText('title',
                              lesson.subjectName,lesson:true,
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
                              if (s.showsBadge(DiaryBadge.replacement) &&
                                  lesson.isReplacement)
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => copyTeacherName(
                                      context, ctrl, lesson.teacherName),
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
                                StudioText(
                                  'teacher',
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
                      if (s.showsBadge(DiaryBadge.lessonMarks) &&
                          lesson.marks.isNotEmpty) ...[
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
                                    backdrop: bg,
                                    onTap: () =>
                                        showMarkDetailSheet(context, ctrl, m, origin: FrogPlace.schedule),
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
                        if (s.showsBadge(DiaryBadge.homeworkDone) &&
                            lesson.homeworkDone) ...[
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
                          ...secondaries.indexed.map(
                            (entry) {
                              final (index, mat) = entry;
                              return _InlineCdzPill(
                              label: s.materialMode.title(mat.title, index),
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
                            );
                            },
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
                          if (lesson.attachments.length == 1 &&
                              !lesson.isExtraEvent)
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => handlePinAttachmentTap(
                                context,
                                ctrl,
                                attachment: lesson.attachments.first,
                                subject: lesson.subjectName,
                                teacher: lesson.teacherName,
                                sourceDateIso: lesson.date,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Tooltip(
                                  message: ctrl.isAttachmentPinned(
                                    subject: lesson.subjectName,
                                    attachment: lesson.attachments.first,
                                  )
                                      ? 'Открепить файл'
                                      : 'Закрепить для предмета',
                                  child: Icon(
                                    ctrl.isAttachmentPinned(
                                      subject: lesson.subjectName,
                                      attachment: lesson.attachments.first,
                                    )
                                        ? Icons.push_pin_rounded
                                        : Icons.push_pin_outlined,
                                    size: 15,
                                    color: ctrl.isAttachmentPinned(
                                      subject: lesson.subjectName,
                                      attachment: lesson.attachments.first,
                                    )
                                        ? cs.primary
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                  // Subject-specific collapsible pinned files dropdown
                  // (rendered right after teacher attachments, or below lesson when no new files)
                  if (hasPinnedForSubject) ...[
                    const SizedBox(height: 8),
                    PinnedMaterialsDropdown(
                      ctrl: ctrl,
                      subject: lesson.subjectName,
                    ),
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
    );});
  }
}

class _MiniTag extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final colors = MeshTheme.tagColors(
      color, Theme.of(context).colorScheme.surfaceContainerLow,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: colors.foreground,
        ),
      ),
    );
  }
}

class _InlineCdzPill extends StatelessWidget {
  final String? label;
  final CdzMaterial material;
  final LrsResult? lrs;
  final bool isTest;
  final VoidCallback onTap;

  const _InlineCdzPill({
    this.label,
    required this.material,
    this.lrs,
    required this.isTest,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base=isTest?cs.primary:cs.secondary;
    final bg=StudioBlock.backgroundOf(context);
    final fill=bg==null?base.withValues(alpha:.12):Color.alphaBlend(base.withValues(alpha:.12),bg);
    final tint=bg==null?base:readableOn(base,fill);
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
          color: fill,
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
              child: StudioText('cdz-${InteractionStyle.elementKey(material.id+material.uuid+material.title)}',
                isTest
                    ? (done ? material.title : 'Пройти: ${material.title}')
                    : (label ?? material.title),
                similar:isTest?'action/cdz-test':'action/cdz-material',backdrop:bg==null?null:fill,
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

  final Border? border;
  const _FoodBreakCard({
    this.border,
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
            border: widget.border ??
                Border.all(color: foodTint.withValues(alpha: 0.30)),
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

class _CustomEventScheduleCard extends StatelessWidget {
  final AppController ctrl;
  final CustomEvent event;
  final String dateIso;

  const _CustomEventScheduleCard({
    required this.ctrl,
    required this.event,
    required this.dateIso,
    this.frame,
  });
  final Color? frame;

  Future<void> _skip(BuildContext context) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Убрать событие только на этот день?'),
                content: Text(
                    '${event.title} · ${MeshDateUtils.formatRuDate(dateIso)}. Остальные дни серии сохранятся.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Отмена')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Убрать'))
                ]));
    if (ok == true) await ctrl.skipCustomEventOccurrence(event.id, dateIso);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = ctrl.settings;
    final tint = Color(event.colorValue);
    final radius = s.cardRadius.clamp(10.0, 26.0);
    final pad = s.compactCards ? 11.0 : 13.5;

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: frame != null ? MeshTheme.blockShape(s, frame: frame) : RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: tint.withValues(alpha: 0.42)),
      ),
      child: InkWell(
        onTap: () => showCustomEventEditorSheet(context, ctrl, existing: event),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: tint),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _MiniTag(label: 'Моё событие', color: tint),
                          if (event.timeRangeLabel.isNotEmpty) ...[
                            Text(
                              event.timeRangeLabel,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                          if (event.reminderEnabled &&
                              s.notificationsEnabled) ...[
                            Icon(
                              Icons.notifications_active_outlined,
                              size: 14,
                              color: cs.onSurfaceVariant,
                            ),
                          ],
                          if (event.place.isNotEmpty)
                            Text(
                              event.place,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          if (event.isRecurring)
                            IconButton(
                                tooltip: 'Убрать только на этот день',
                                icon: const Icon(Icons.event_busy_outlined,
                                    size: 18),
                                onPressed: () => _skip(context)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        event.title,
                        style: TextStyle(
                          fontSize: s.compactCards ? 15 : 16,
                          fontWeight: FontWeight.w800,
                          height: 1.22,
                        ),
                      ),
                      if (event.note.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          event.note,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                            height: 1.32,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

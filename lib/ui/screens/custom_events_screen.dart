import 'package:flutter/material.dart';
import '../../core/models/custom_event.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';

/// Full-featured Personal Events, Recurring Schedule & Notification settings screen.
/// Works both as an optional bottom-nav tab (`NavTabId.events`) and as a pushed page.
class CustomEventsScreen extends StatelessWidget {
  final AppController ctrl;

  const CustomEventsScreen({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final events = ctrl.customEvents;
        final needPermBanner = s.notificationsEnabled &&
            !ctrl.osNotificationsGranted &&
            events.any((e) => e.enabled && e.reminderEnabled);

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Мои события',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => showCustomEventEditorSheet(
              context,
              ctrl,
              initialDate: ctrl.selectedDate,
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Добавить событие',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 92),
            children: [
              // Notification control card
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: cs.outline),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        s.notificationsEnabled
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_off_outlined,
                        size: 21,
                        color: cs.primary,
                      ),
                      title: const Text(
                        'Уведомления о событиях',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        !s.notificationsEnabled
                            ? 'Напоминания отключены'
                            : (ctrl.scheduledRemindersCount > 0
                                ? 'Запланировано напоминаний: ${ctrl.scheduledRemindersCount}'
                                : 'Локальные push-напоминания по вашему расписанию'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: s.notificationsEnabled,
                      onChanged: (v) async {
                        await ctrl.updateSettings(
                          s.copyWith(notificationsEnabled: v),
                        );
                        if (v && !ctrl.osNotificationsGranted) {
                          await ctrl.requestNotificationPermission();
                        }
                      },
                    ),
                    if (s.notificationsEnabled) ...[
                      SwitchListTile(title:const Text('Скрывать содержание напоминаний'),
                        subtitle:const Text('Показывать подробности только в дневнике'),
                        value:s.privateReminders,onChanged:(v)=>ctrl.updateSettings(s.copyWith(privateReminders:v))),
                      Divider(height: 1, indent: 16, endIndent: 16, color: cs.outlineVariant),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Напоминать по умолчанию',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: CustomEvent.reminderPresets.map((mins) {
                                final active = s.defaultReminderMinutes == mins;
                                return ChoiceChip(
                                  selected: active,
                                  showCheckmark: false,
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    CustomEvent.formatReminderLabel(mins),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: active
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color:
                                          active ? cs.onPrimary : cs.onSurface,
                                    ),
                                  ),
                                  selectedColor: cs.primary,
                                  backgroundColor: cs.surfaceContainerHigh,
                                  side: BorderSide(
                                    color: active ? cs.primary : cs.outline,
                                  ),
                                  onSelected: (_) => ctrl.updateSettings(
                                    s.copyWith(defaultReminderMinutes: mins),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (!ctrl.osNotificationsGranted)
                                  FilledButton.tonalIcon(
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () async {
                                      final ok = await ctrl
                                          .requestNotificationPermission();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            ok
                                                ? 'Уведомления разрешены'
                                                : 'Разрешите уведомления в системных настройках Android',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.notifications_rounded,
                                      size: 16,
                                    ),
                                    label: const Text(
                                      'Разрешить в Android',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                  )
                                else
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    onPressed: () async {
                                      final sent =
                                          await ctrl.sendTestNotification();
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            sent
                                                ? 'Тестовое уведомление отправлено'
                                                : 'Не удалось показать уведомление',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.send_rounded,
                                      size: 15,
                                    ),
                                    label: const Text(
                                      'Проверить уведомление',
                                      style: TextStyle(fontSize: 12),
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

              if (needPermBanner) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: MeshTheme.markThree.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: MeshTheme.markThree.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 20,
                        color: MeshTheme.markThree,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Выдайте разрешение на уведомления Android, чтобы напоминания приходили вовремя.',
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurface,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  events.isEmpty
                      ? 'РАСПИСАНИЕ СОБЫТИЙ'
                      : 'РАСПИСАНИЕ СОБЫТИЙ (${events.length})',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),

              if (events.isEmpty)
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: cs.outline),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 30,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.event_note_rounded,
                          size: 46,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Пока нет своих событий',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Добавляйте репетиторов, секции, кружки, тренировки и любые личные дела — разово или по дням недели с напоминаниями.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                            height: 1.38,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...events.map(
                  (ev) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ManagedEventTile(ctrl: ctrl, event: ev),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ManagedEventTile extends StatelessWidget {
  final AppController ctrl;
  final CustomEvent event;

  const _ManagedEventTile({required this.ctrl, required this.event});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = Color(event.colorValue);
    final active = event.enabled;

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cs.outline),
      ),
      child: InkWell(
        onTap: () => showCustomEventEditorSheet(
          context,
          ctrl,
          existing: event,
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 5,
                color: active ? tint : cs.outlineVariant,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  event.timeRangeLabel,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: active ? tint : cs.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    event.scheduleSummary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              event.title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: active
                                    ? cs.onSurface
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            if (event.place.isNotEmpty ||
                                event.note.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                [
                                  if (event.place.isNotEmpty) event.place,
                                  if (event.note.isNotEmpty) event.note,
                                ].join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                Icon(
                                  event.reminderEnabled
                                      ? Icons.notifications_active_outlined
                                      : Icons.notifications_off_outlined,
                                  size: 13.5,
                                  color: event.reminderEnabled
                                      ? cs.primary
                                      : cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  event.reminderEnabled
                                      ? CustomEvent.formatReminderLabel(
                                          event.reminderMinutesBefore,
                                        )
                                      : 'Без напоминания',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: event.reminderEnabled
                                        ? cs.primary
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                                if (event.placeAfterLessons) ...[
                                  const SizedBox(width: 10),
                                  Text(
                                    '· После уроков',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: active,
                        onChanged: (v) =>
                            ctrl.toggleCustomEventEnabled(event.id, v),
                      ),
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

// ============================================================================
// CREATE / EDIT CUSTOM EVENT MODAL SHEET
// ============================================================================

Future<void> showCustomEventEditorSheet(
  BuildContext context,
  AppController ctrl, {
  CustomEvent? existing,
  DateTime? initialDate,
  bool exam = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _CustomEventEditorSheet(
      ctrl: ctrl,
      existing: existing,
      exam: existing?.isExam ?? exam,
      initialDate: initialDate ?? ctrl.selectedDate,
    ),
  );
}

class _CustomEventEditorSheet extends StatefulWidget {
  final AppController ctrl;
  final CustomEvent? existing;
  final DateTime initialDate;
  final bool exam;

  const _CustomEventEditorSheet({
    required this.ctrl,
    this.existing,
    required this.initialDate,
    required this.exam,
  });

  @override
  State<_CustomEventEditorSheet> createState() =>
      _CustomEventEditorSheetState();
}

class _CustomEventEditorSheetState extends State<_CustomEventEditorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _placeCtrl;
  late final TextEditingController _noteCtrl;

  late EventRepeatMode _repeatMode;
  late DateTime _anchorDate;
  DateTime? _endDate;
  late Set<int> _weekdays;
  late TimeOfDay _startTime;
  TimeOfDay? _endTime;
  late bool _placeAfterLessons;
  late bool _reminderEnabled;
  late int _reminderMinutes;
  late int _colorValue;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _titleCtrl = TextEditingController(text: ex?.title ?? '');
    _placeCtrl = TextEditingController(text: ex?.place ?? '');
    _noteCtrl = TextEditingController(text: ex?.note ?? '');
    _repeatMode = ex?.repeatMode ?? EventRepeatMode.once;
    _anchorDate = ex != null
        ? (MeshDateUtils.tryParseIso(ex.dateIso) ?? widget.initialDate)
        : MeshDateUtils.dateOnly(widget.initialDate);
    _endDate = ex?.endDateIso != null
        ? MeshDateUtils.tryParseIso(ex!.endDateIso!)
        : null;
    _weekdays = ex != null && ex.weekdays.isNotEmpty
        ? ex.weekdays.toSet()
        : {_anchorDate.weekday};
    _startTime = _parseTime(ex?.startTime) ?? const TimeOfDay(hour: 16, minute: 0);
    _endTime = ex != null && ex.endTime.isNotEmpty
        ? _parseTime(ex.endTime)
        : const TimeOfDay(hour: 17, minute: 0);
    _placeAfterLessons = ex?.placeAfterLessons ?? !widget.exam;
    _reminderEnabled =
        ex?.reminderEnabled ?? widget.ctrl.settings.notificationsEnabled;
    _reminderMinutes =
        ex?.reminderMinutesBefore ?? widget.ctrl.settings.defaultReminderMinutes;
    _colorValue = ex?.colorValue ?? CustomEvent.colorPalette.first;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _placeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  TimeOfDay? _parseTime(String? hhmm) {
    if (hhmm == null || hhmm.isEmpty) return null;
    final mins = MeshDateUtils.minutesFromHhMm(hhmm);
    if (mins == null) return null;
    return TimeOfDay(hour: mins ~/ 60, minute: mins % 60);
  }

  String _fmtTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startTime = picked;
      if (_endTime != null) {
        final sM = picked.hour * 60 + picked.minute;
        final eM = _endTime!.hour * 60 + _endTime!.minute;
        if (eM <= sM) {
          final nextM = (sM + 60).clamp(0, 23 * 60 + 59);
          _endTime = TimeOfDay(hour: nextM ~/ 60, minute: nextM % 60);
        }
      }
    });
  }

  Future<void> _pickEndTime() async {
    final initial = _endTime ??
        TimeOfDay(hour: (_startTime.hour + 1) % 24, minute: _startTime.minute);
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null || !mounted) return;
    setState(() => _endTime = picked);
  }

  Future<void> _pickAnchorDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchorDate,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() => _anchorDate = MeshDateUtils.dateOnly(picked));
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? _anchorDate.add(const Duration(days: 60)),
      firstDate: _anchorDate,
      lastDate: DateTime(_anchorDate.year + 3, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() => _endDate = MeshDateUtils.dateOnly(picked));
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _validationError = 'Введите название события');
      return;
    }
    if (_repeatMode == EventRepeatMode.weekly && _weekdays.isEmpty) {
      setState(() => _validationError = 'Выберите хотя бы один день недели');
      return;
    }

    final sortedDays = _weekdays.toList()..sort();
    final id = widget.existing?.id ??
        'ev_${DateTime.now().microsecondsSinceEpoch}';

    final event = CustomEvent(
      id: id,
      title: title,
      isExam: widget.exam,
      place: _placeCtrl.text.trim(),
      note: _noteCtrl.text.trim(),
      startTime: _fmtTime(_startTime),
      endTime: _endTime != null ? _fmtTime(_endTime!) : '',
      repeatMode: _repeatMode,
      dateIso: MeshDateUtils.toIsoDate(_anchorDate),
      endDateIso: _repeatMode != EventRepeatMode.once && _endDate != null
          ? MeshDateUtils.toIsoDate(_endDate!)
          : null,
      weekdays: _repeatMode == EventRepeatMode.weekly ? sortedDays : const [],
      excludedDates: widget.existing?.excludedDates ?? const [],
      placeAfterLessons: _placeAfterLessons,
      reminderEnabled: _reminderEnabled,
      reminderMinutesBefore: _reminderMinutes,
      colorValue: _colorValue,
      enabled: widget.existing?.enabled ?? true,
    );

    await widget.ctrl.saveCustomEvent(event);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ex = widget.existing;
    if (ex == null) return;
    await widget.ctrl.deleteCustomEvent(ex.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final viewInsets = MediaQuery.of(context).viewInsets;
    const dayLabels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.existing == null
                        ? (widget.exam
                            ? 'Личный экзамен или событие'
                            : 'Новое событие')
                        : 'Редактировать событие',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (widget.existing != null)
                  IconButton(
                    tooltip: 'Удалить событие',
                    icon: Icon(Icons.delete_outline_rounded, color: cs.error),
                    onPressed: _delete,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Название',
                hintText: 'Репетитор по математике, бассейн, кружок...',
              ),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _placeCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Место / кабинет',
                      hintText: 'Онлайн, каб. 305...',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _noteCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Заметка',
                      hintText: 'Взять тетрадь...',
                    ),
                  ),
                ),
              ],
            ),

            // Time pickers
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickStartTime,
                    icon: const Icon(Icons.access_time_rounded, size: 17),
                    label: Text('Начало: ${_fmtTime(_startTime)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickEndTime,
                    icon: const Icon(Icons.schedule_rounded, size: 17),
                    label: Text(
                      _endTime != null
                          ? 'Конец: ${_fmtTime(_endTime!)}'
                          : 'Конец (опц.)',
                    ),
                  ),
                ),
              ],
            ),

            // Schedule / recurrence mode
            const SizedBox(height: 14),
            Text(
              'Расписание',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            if (!widget.exam) SegmentedButton<EventRepeatMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: EventRepeatMode.once,
                  label: Text('Один раз', style: TextStyle(fontSize: 12)),
                ),
                ButtonSegment(
                  value: EventRepeatMode.weekly,
                  label: Text('По дням', style: TextStyle(fontSize: 12)),
                ),
                ButtonSegment(
                  value: EventRepeatMode.daily,
                  label: Text('Каждый день', style: TextStyle(fontSize: 12)),
                ),
              ],
              selected: {_repeatMode},
              onSelectionChanged: (sel) =>
                  setState(() => _repeatMode = sel.first),
            ),
            const SizedBox(height: 10),

            if (_repeatMode == EventRepeatMode.weekly) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(7, (i) {
                  final day = i + 1;
                  final active = _weekdays.contains(day);
                  return InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      setState(() {
                        if (active) {
                          _weekdays.remove(day);
                        } else {
                          _weekdays.add(day);
                        }
                        _validationError = null;
                      });
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color:
                            active ? cs.primary : cs.surfaceContainerHigh,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active ? cs.primary : cs.outline,
                        ),
                      ),
                      child: Text(
                        dayLabels[i],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: active ? cs.onPrimary : cs.onSurface,
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 8),
            ],

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickAnchorDate,
                    icon: const Icon(Icons.event_rounded, size: 17),
                    label: Text(
                      _repeatMode == EventRepeatMode.once
                          ? MeshDateUtils.dayMonthGenitive(_anchorDate)
                          : 'С ${MeshDateUtils.dayMonthGenitive(_anchorDate)}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                if (_repeatMode != EventRepeatMode.once) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickEndDate,
                      onLongPress: () => setState(() => _endDate = null),
                      icon: const Icon(Icons.event_busy_rounded, size: 17),
                      label: Text(
                        _endDate != null
                            ? 'До ${MeshDateUtils.dayMonthGenitive(_endDate!)}'
                            : 'Бессрочно',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                ],
              ],
            ),

            // Color picker
            const SizedBox(height: 12),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    'Цвет:',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                ...CustomEvent.colorPalette.map((c) {
                  final active = _colorValue == c;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _colorValue = c),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: active
                              ? Border.all(color: cs.onSurface, width: 2.2)
                              : null,
                        ),
                        child: active
                            ? Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: MeshTheme.onColor(Color(c)),
                              )
                            : null,
                      ),
                    ),
                  );
                }),
              ],
            ),

            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              title: const Text(
                'Показывать в блоке «После уроков»',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Только для режима «С блоком После уроков». В режиме по времени учитывается начало события.',
                style: TextStyle(fontSize: 11.5),
              ),
              value: _placeAfterLessons,
              onChanged: (v) => setState(() => _placeAfterLessons = v),
            ),

            // Reminder section
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              title: const Text(
                'Напоминание о событии',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              value: _reminderEnabled,
              onChanged: (v) => setState(() => _reminderEnabled = v),
            ),
            if (_reminderEnabled) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: CustomEvent.reminderPresets.map((m) {
                  final active = _reminderMinutes == m;
                  return ChoiceChip(
                    selected: active,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      CustomEvent.formatReminderLabel(m),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? cs.onPrimary : cs.onSurface,
                      ),
                    ),
                    selectedColor: cs.primary,
                    backgroundColor: cs.surfaceContainerHigh,
                    side: BorderSide(
                      color: active ? cs.primary : cs.outline,
                    ),
                    onSelected: (_) => setState(() => _reminderMinutes = m),
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),
            ],

            if (_validationError != null) ...[
              const SizedBox(height: 6),
              Text(
                _validationError!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: cs.error,
                ),
              ),
            ],

            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded, size: 19),
                label: Text(
                  widget.existing == null
                      ? 'Добавить событие'
                      : 'Сохранить изменения',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

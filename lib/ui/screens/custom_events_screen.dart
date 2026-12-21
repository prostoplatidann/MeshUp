import 'package:flutter/material.dart';
import '../../core/models/custom_event.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/app_snack_bar.dart';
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

        void openEditor() => showCustomEventEditorSheet(
              context,
              ctrl,
              initialDate: ctrl.selectedDate,
            );

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Мои события',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
              14,
              8,
              14,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              const _EventsSectionCaption('НАПОМИНАНИЯ', topPadding: 6),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _SettingsSwitchRow(
                      icon: s.notificationsEnabled
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_off_outlined,
                      title: 'Уведомления о событиях',
                      subtitle: !s.notificationsEnabled
                          ? 'Напоминания отключены'
                          : !ctrl.isDemo && !ctrl.osNotificationsGranted
                              ? 'Android блокирует уведомления. Нажмите «Разрешить в Android» ниже.'
                              : (ctrl.scheduledRemindersCount > 0
                              ? 'Запланировано напоминаний: ${ctrl.scheduledRemindersCount}'
                              : 'Локальные push-напоминания по вашему расписанию'),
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
                      Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: cs.outlineVariant,
                      ),
                      _SettingsSwitchRow(
                        icon: Icons.lock_outline,
                        title: 'Текст на экране блокировки',
                        subtitle: 'Зависит от настроек уведомлений Android',
                        value: s.showLockScreenNotificationText,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(showLockScreenNotificationText: v),
                        ),
                      ),
                      _SettingsSwitchRow(
                        icon: Icons.visibility_off_outlined,
                        title: 'Скрывать содержание напоминаний',
                        subtitle: 'Показывать подробности только в дневнике',
                        value: s.privateReminders,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(privateReminders: v),
                        ),
                      ),
                      Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: cs.outlineVariant,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.timer_outlined,
                                  size: 16,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Напоминать по умолчанию',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _ReminderChoiceWrap(
                              selectedMinutes: s.defaultReminderMinutes,
                              onSelected: (mins) => ctrl.updateSettings(
                                s.copyWith(defaultReminderMinutes: mins),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ctrl.osNotificationsGranted
                                  ? OutlinedButton.icon(
                                      onPressed: () async {
                                        final sent =
                                            await ctrl.sendTestNotification();
                                        if (!context.mounted) return;
                                        showAppSnackBar(
                                          context,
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
                                        size: 17,
                                      ),
                                      label: const Text(
                                        'Проверить уведомление',
                                      ),
                                    )
                                  : FilledButton.icon(
                                      onPressed: () async {
                                        final ok = await ctrl
                                            .requestNotificationPermission();
                                        if (!context.mounted) return;
                                        showAppSnackBar(
                                          context,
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
                                        size: 18,
                                      ),
                                      label: const Text('Разрешить в Android'),
                                    ),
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

              _EventsSectionCaption(
                events.isEmpty
                    ? 'РАСПИСАНИЕ СОБЫТИЙ'
                    : 'РАСПИСАНИЕ СОБЫТИЙ · ${events.length}',
              ),

              if (events.isEmpty)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
                    child: Column(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: cs.primary.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Icon(
                            Icons.event_note_rounded,
                            size: 28,
                            color: cs.primary,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Пока нет своих событий',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Добавляйте репетиторов, секции, кружки, тренировки и любые личные дела — разово или по дням недели с напоминаниями.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: openEditor,
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: const Text('Добавить событие'),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                ...events.map(
                  (ev) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ManagedEventTile(ctrl: ctrl, event: ev),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: openEditor,
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: const Text('Добавить событие'),
                  ),
                ),
              ],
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
    final meta = <String>[
      if (event.place.isNotEmpty) event.place,
      if (event.note.isNotEmpty) event.note,
    ];

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.outlineVariant),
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
                width: 4,
                color: active ? tint : cs.outlineVariant,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                if (event.timeRangeLabel.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.schedule_rounded,
                                        size: 14,
                                        color: active
                                            ? cs.onSurface
                                            : cs.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        event.timeRangeLabel,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: active
                                              ? cs.onSurface
                                              : cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active && event.isRecurring
                                        ? tint.withValues(alpha: 0.20)
                                        : cs.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    event.scheduleSummary,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: active
                                          ? cs.onSurface
                                          : cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              event.title,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: active
                                    ? cs.onSurface
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            if (meta.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                meta.join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                  height: 1.3,
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                _EventMetaPill(
                                  icon: event.reminderEnabled
                                      ? Icons.notifications_active_outlined
                                      : Icons.notifications_off_outlined,
                                  label: event.reminderEnabled
                                      ? CustomEvent.formatReminderLabel(
                                          event.reminderMinutesBefore,
                                        )
                                      : 'Без напоминания',
                                  active: event.reminderEnabled,
                                ),
                                if (event.placeAfterLessons)
                                  const _EventMetaPill(
                                    icon: Icons.school_outlined,
                                    label: 'После уроков',
                                    active: false,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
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

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required IconData icon,
  }) {
    final cs = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(14);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 19),
      prefixIconColor: cs.onSurfaceVariant,
      filled: true,
      fillColor: cs.surfaceContainerHigh,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: cs.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: cs.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: cs.primary, width: 1.5),
      ),
    );
  }

  Widget _modeChip(EventRepeatMode mode, String label) {
    final active = _repeatMode == mode;
    return ChoiceChip(
      selected: active,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: active ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      onSelected: (_) => setState(() => _repeatMode = mode),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    const dayLabels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    final editing = widget.existing != null;
    final title = editing
        ? 'Редактировать событие'
        : (widget.exam ? 'Личный экзамен или событие' : 'Новое событие');

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: cs.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    widget.exam
                        ? Icons.school_outlined
                        : Icons.event_available_rounded,
                    size: 20,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontFamily: MeshFonts.display,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                if (editing)
                  IconButton(
                    tooltip: 'Удалить событие',
                    style: IconButton.styleFrom(
                      backgroundColor: cs.error.withValues(alpha: 0.12),
                      foregroundColor: cs.error,
                    ),
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: _delete,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: _fieldDecoration(
                context,
                label: 'Название',
                hint: 'Репетитор по математике, бассейн, кружок...',
                icon: Icons.edit_outlined,
              ),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _placeCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: _fieldDecoration(
                context,
                label: 'Место / кабинет',
                hint: 'Онлайн, каб. 305...',
                icon: Icons.place_outlined,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: _fieldDecoration(
                context,
                label: 'Заметка',
                hint: 'Взять тетрадь...',
                icon: Icons.sticky_note_2_outlined,
              ),
            ),

            const SizedBox(height: 18),
            const _EditorCaption('ВРЕМЯ'),
            Row(
              children: [
                Expanded(
                  child: _PickerTile(
                    label: 'Начало',
                    value: _fmtTime(_startTime),
                    icon: Icons.schedule_rounded,
                    onTap: _pickStartTime,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PickerTile(
                    label: 'Конец',
                    value: _endTime != null ? _fmtTime(_endTime!) : 'Не указан',
                    icon: Icons.timelapse_rounded,
                    muted: _endTime == null,
                    onTap: _pickEndTime,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),
            if (!widget.exam) ...[
              const _EditorCaption('РАСПИСАНИЕ'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _modeChip(EventRepeatMode.once, 'Один раз'),
                  _modeChip(EventRepeatMode.weekly, 'По дням'),
                  _modeChip(EventRepeatMode.daily, 'Каждый день'),
                ],
              ),
              const SizedBox(height: 10),
            ],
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
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color:
                            active ? cs.primary : cs.surfaceContainerHigh,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active ? cs.primary : cs.outline,
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          dayLabels[i],
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: active ? cs.onPrimary : cs.onSurface,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: _PickerTile(
                    label: _repeatMode == EventRepeatMode.once
                        ? 'Дата'
                        : 'Начало с',
                    value: MeshDateUtils.dayMonthGenitive(_anchorDate),
                    icon: Icons.event_rounded,
                    onTap: _pickAnchorDate,
                  ),
                ),
                if (_repeatMode != EventRepeatMode.once) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PickerTile(
                      label: 'Повторять до',
                      value: _endDate != null
                          ? MeshDateUtils.dayMonthGenitive(_endDate!)
                          : 'Бессрочно',
                      icon: Icons.event_busy_rounded,
                      muted: _endDate == null,
                      onTap: _pickEndDate,
                      onLongPress: () => setState(() => _endDate = null),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 18),
            const _EditorCaption('ЦВЕТ СОБЫТИЯ'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: CustomEvent.colorPalette.map((c) {
                final active = _colorValue == c;
                return InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _colorValue = c),
                  child: Container(
                    width: 38,
                    height: 38,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: active ? cs.primary : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                      ),
                      child: active
                          ? Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: MeshTheme.onColor(Color(c)),
                            )
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 18),
            _EditorCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SheetSwitch(
                    title: 'Показывать в блоке «После уроков»',
                    subtitle:
                        'Только для режима «С блоком После уроков». В режиме по времени учитывается начало события.',
                    value: _placeAfterLessons,
                    onChanged: (v) =>
                        setState(() => _placeAfterLessons = v),
                  ),
                  Divider(height: 20, color: cs.outlineVariant),
                  _SheetSwitch(
                    title: 'Напоминание о событии',
                    subtitle: _reminderEnabled
                        ? CustomEvent.formatReminderLabel(_reminderMinutes)
                        : 'Напоминание выключено',
                    value: _reminderEnabled,
                    onChanged: (v) => setState(() => _reminderEnabled = v),
                  ),
                  if (_reminderEnabled) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _ReminderChoiceWrap(
                        selectedMinutes: _reminderMinutes,
                        onSelected: (m) =>
                            setState(() => _reminderMinutes = m),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            if (_validationError != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: cs.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded,
                        size: 18, color: cs.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _validationError!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: cs.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded, size: 19),
                label: Text(
                  editing ? 'Сохранить изменения' : 'Добавить событие',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SHARED WARM-STYLE WIDGETS FOR EVENTS PAGE AND EDITOR
// ============================================================================

class _EventsSectionCaption extends StatelessWidget {
  final String title;
  final double topPadding;

  const _EventsSectionCaption(this.title, {this.topPadding = 18});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(6, topPadding, 6, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _EditorCaption extends StatelessWidget {
  final String title;

  const _EditorCaption(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SettingsSwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 19, color: cs.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _ReminderChoiceWrap extends StatelessWidget {
  final int selectedMinutes;
  final ValueChanged<int> onSelected;

  const _ReminderChoiceWrap({
    required this.selectedMinutes,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: CustomEvent.reminderPresets.map((mins) {
        final active = selectedMinutes == mins;
        return ChoiceChip(
          selected: active,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          label: Text(
            CustomEvent.formatReminderLabel(mins),
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
          onSelected: (_) => onSelected(mins),
        );
      }).toList(),
    );
  }
}

class _EventMetaPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;

  const _EventMetaPill({
    required this.icon,
    required this.label,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = active ? cs.primary : cs.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: active ? cs.onSurface : cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool muted;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _PickerTile({
    required this.label,
    required this.value,
    required this.icon,
    this.muted = false,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(14);
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 9, 10, 10),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: cs.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: muted ? cs.onSurfaceVariant : cs.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      value,
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: muted ? cs.onSurfaceVariant : cs.onSurface,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorCard extends StatelessWidget {
  final Widget child;

  const _EditorCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline),
      ),
      child: child,
    );
  }
}

class _SheetSwitch extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SheetSwitch({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onChanged(!value),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

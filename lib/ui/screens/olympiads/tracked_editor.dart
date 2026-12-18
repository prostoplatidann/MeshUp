part of '../olympiads_screen.dart';

Future<void> showTrackedOlympiadEditorSheet(
  BuildContext context,
  AppController ctrl, {
  TrackedOlympiad? existing,
  TrackedOlympiad? prefill,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TrackedOlympiadEditorSheet(
      ctrl: ctrl,
      existing: existing,
      prefill: prefill,
    ),
  );
}

class _TrackedOlympiadEditorSheet extends StatefulWidget {
  final AppController ctrl;
  final TrackedOlympiad? existing;
  final TrackedOlympiad? prefill;

  const _TrackedOlympiadEditorSheet({
    required this.ctrl,
    this.existing,
    this.prefill,
  });

  @override
  State<_TrackedOlympiadEditorSheet> createState() =>
      _TrackedOlympiadEditorSheetState();
}

class _TrackedOlympiadEditorSheetState
    extends State<_TrackedOlympiadEditorSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _subjectCtrl;
  late final TextEditingController _stageCtrl;
  late final TextEditingController _placeCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _noteCtrl;

  late DateTime _date;
  late TimeOfDay _startTime;
  TimeOfDay? _endTime;
  DateTime? _regDeadline;
  late bool _reminderEnabled;
  late int _reminderMinutes;
  String? _errorText;
  bool _saving = false;

  TimeOfDay _parseTod(String raw, TimeOfDay fallback) {
    final mins = MeshDateUtils.minutesFromHhMm(raw);
    if (mins == null) return fallback;
    return TimeOfDay(hour: (mins ~/ 60) % 24, minute: mins % 60);
  }

  String _fmtTod(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    final src = widget.existing ?? widget.prefill;
    _titleCtrl = TextEditingController(text: src?.title ?? '');
    _subjectCtrl = TextEditingController(text: src?.subject ?? '');
    _stageCtrl = TextEditingController(text: src?.stage ?? '');
    _placeCtrl = TextEditingController(text: src?.place ?? '');
    _urlCtrl = TextEditingController(text: src?.url ?? '');
    _noteCtrl = TextEditingController(text: src?.note ?? '');

    _date = (src != null ? MeshDateUtils.tryParseIso(src.dateIso) : null) ??
        MeshDateUtils.dateOnly(DateTime.now().add(const Duration(days: 1)));
    _startTime = _parseTod(
      src?.startTime ?? '10:00',
      const TimeOfDay(hour: 10, minute: 0),
    );
    _endTime = (src != null && src.endTime.isNotEmpty)
        ? _parseTod(src.endTime, const TimeOfDay(hour: 13, minute: 0))
        : null;
    _regDeadline = (src?.registrationDeadlineIso != null &&
            src!.registrationDeadlineIso!.isNotEmpty)
        ? MeshDateUtils.tryParseIso(src.registrationDeadlineIso!)
        : null;
    _reminderEnabled = src?.reminderEnabled ?? true;
    _reminderMinutes = src?.reminderMinutesBefore ?? 1440;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subjectCtrl.dispose();
    _stageCtrl.dispose();
    _placeCtrl.dispose();
    _urlCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _date = MeshDateUtils.dateOnly(picked));
    }
  }

  Future<void> _pickRegDeadline() async {
    final now = DateTime.now();
    final initial = _regDeadline ?? _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 3, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _regDeadline = MeshDateUtils.dateOnly(picked));
    }
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart
          ? _startTime
          : (_endTime ??
              TimeOfDay(hour: (_startTime.hour + 2) % 24, minute: 0)),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _errorText = 'Введите название олимпиады');
      return;
    }

    final rawUrl = _urlCtrl.text.trim();
    var cleanUrl = '';
    if (rawUrl.isNotEmpty) {
      cleanUrl = OlympiadParsing.sanitizeHttpUrl(rawUrl, allowBareDomain: true);
      if (cleanUrl.isEmpty) {
        setState(
          () => _errorText =
              'Укажите корректную ссылку http:// или https:// (либо оставьте поле пустым)',
        );
        return;
      }
    }

    setState(() {
      _errorText = null;
      _saving = true;
    });

    final base = widget.existing ?? widget.prefill;
    final entry = TrackedOlympiad(
      id: widget.existing?.id ??
          base?.id ??
          'trk_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      subject: _subjectCtrl.text.trim().isNotEmpty
          ? _subjectCtrl.text.trim()
          : OlympiadParsing.inferSubjectFromTitle(title),
      stage: _stageCtrl.text.trim(),
      dateIso: MeshDateUtils.toIsoDate(_date),
      startTime: _fmtTod(_startTime),
      endTime: _endTime != null ? _fmtTod(_endTime!) : '',
      registrationDeadlineIso:
          _regDeadline != null ? MeshDateUtils.toIsoDate(_regDeadline!) : null,
      place: _placeCtrl.text.trim(),
      url: cleanUrl,
      note: _noteCtrl.text.trim(),
      meshContestId: base?.meshContestId,
      reminderEnabled: _reminderEnabled,
      reminderMinutesBefore: _reminderMinutes,
      completed: widget.existing?.completed ?? false,
    );

    await widget.ctrl.saveTrackedOlympiad(entry);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ex = widget.existing;
    if (ex == null) return;
    await widget.ctrl.deleteTrackedOlympiad(ex.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existing != null;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    isEdit
                        ? 'Редактировать олимпиаду'
                        : 'Отслеживать олимпиаду',
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (isEdit)
                  IconButton(
                    tooltip: 'Удалить',
                    icon: Icon(Icons.delete_outline_rounded, color: cs.error),
                    onPressed: _saving ? null : _delete,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Название олимпиады *',
                hintText: 'Напр.: «Физтех», «Высшая проба», ВсОШ, МОШ',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _subjectCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Предмет',
                      hintText: 'Математика',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _stageCtrl,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Этап / тур',
                      hintText: 'Отборочный',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: TrackedOlympiad.stagePresets
                    .map(
                      (st) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            st,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onPressed: () => setState(() => _stageCtrl.text = st),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),

            // Date & time selectors
            Row(
              children: [
                Expanded(
                  flex: 5,
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(
                      MeshDateUtils.formatRuDate(
                          MeshDateUtils.toIsoDate(_date)),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(isStart: true),
                    icon: const Icon(Icons.schedule_rounded, size: 16),
                    label: Text(
                      _fmtTod(_startTime),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: OutlinedButton(
                    onPressed: () => _pickTime(isStart: false),
                    child: Text(
                      _endTime != null ? 'до ${_fmtTod(_endTime!)}' : '+ конец',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Optional registration deadline
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickRegDeadline,
                    icon: const Icon(Icons.how_to_reg_outlined, size: 17),
                    label: Text(
                      _regDeadline != null
                          ? 'Дедлайн регистрации: ${MeshDateUtils.formatRuDate(MeshDateUtils.toIsoDate(_regDeadline!))}'
                          : 'Указать дедлайн регистрации (необязательно)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                if (_regDeadline != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Убрать дедлайн',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _regDeadline = null),
                  ),
              ],
            ),

            const SizedBox(height: 10),
            TextField(
              controller: _placeCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Площадка или формат',
                hintText: 'Онлайн / школа / вуз, аудитория',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Ссылка на сайт олимпиады',
                hintText: 'https://...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Заметка',
                hintText:
                    'Что взять с собой, длительность тура, код участника…',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),

            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Напомнить уведомлением',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              subtitle: _regDeadline != null && _reminderEnabled
                  ? const Text(
                      'Напомним о дедлайне регистрации и начале тура',
                      style: TextStyle(fontSize: 12),
                    )
                  : null,
              value: _reminderEnabled,
              onChanged: (v) => setState(() => _reminderEnabled = v),
            ),
            if (_reminderEnabled)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: TrackedOlympiad.reminderPresets
                    .map(
                      (m) => ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          TrackedOlympiad.formatReminderLabel(m),
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: _reminderMinutes == m,
                        onSelected: (_) => setState(() => _reminderMinutes = m),
                      ),
                    )
                    .toList(),
              ),

            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: cs.error,
                ),
              ),
            ],

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check_rounded, size: 19),
                label: Text(isEdit ? 'Сохранить изменения' : 'Сохранить'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

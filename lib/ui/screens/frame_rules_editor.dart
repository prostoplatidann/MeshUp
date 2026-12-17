import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderBox;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import '../../core/models/app_settings.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import '../studio/studio_pick.dart';
import '../widgets/mesh_color_picker.dart';

/// A long press on a calendar block opens a small menu: frame rule, coloring
/// or renaming of any caption in the block. Every entry leads to the same
/// editor as Settings. No second button or parallel rule store.
class FrameCell extends StatefulWidget {
  final AppController ctrl;
  final FrameTarget target;
  final DateTime? day;
  final DateTime now;
  final int? number;
  final String title, startTime;
  final bool active;
  final Widget Function(Color?) builder;
  const FrameCell(
      {super.key,
      required this.ctrl,
      required this.target,
      required this.day,
      required this.now,
      required this.builder,
      this.number,
      this.title = '',
      this.startTime = '',
      this.active = false});

  @override
  State<FrameCell> createState() => _FrameCellState();
}

class _FrameCellState extends State<FrameCell> {
  final GlobalKey content = GlobalKey();
  AppController get ctrl => widget.ctrl;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    return ListenableBuilder(
        listenable: ctrl, builder: (context, _) => _body(context));
  }

  Widget _body(BuildContext context) {
    final d = widget.day;
    if (d == null) return widget.builder(null);
    final s = ctrl.settings;
    final child = widget.builder(MeshTheme.frameFor(s, widget.target, d,
        now: widget.now,
        number: widget.number,
        title: widget.title,
        startTime: widget.startTime,
        active: widget.active));
    void edit() => _editFrame(context);
    return Semantics(
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Настроить рамку'): edit,
          if (widget.title.isNotEmpty)
            const CustomSemanticsAction(label: 'Изменить или раскрасить'):
                () => _openMenu(context, null),
        },
        child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onLongPressStart: (d) =>
                _openMenu(context, d.globalPosition),
            child: RepaintBoundary(key: content, child: child)));
  }

  void _editFrame(BuildContext context) {
    final event = widget.target == FrameTarget.personalEvent ||
        widget.target == FrameTarget.meshEvent;
    final time = widget.startTime.padLeft(5, '0');
    final draft = BlockFrameRule(widget.target, FrameWhen.once,
        dateIso: MeshDateUtils.toIsoDate(widget.day!),
        number: widget.target.hasNumber ? widget.number : null,
        title: event ? widget.title : '',
        startTime: event && BlockFrameRule.validTime(time) ? time : '');
    final existing = ctrl.settings.blockFrameRules
        .where((r) => r.condition == draft.condition)
        .firstOrNull;
    _openEditor(context, ctrl, original: existing, draft: draft);
  }

  Future<void> _openMenu(BuildContext context, Offset? global) async {
    final box = content.currentContext?.findRenderObject() as RenderBox?;
    final at = global ?? box?.localToGlobal(box.paintBounds.center);
    final elements =
        at == null ? const <StudioElement>[] : studioElementsAt(content, at);
    final hasTexts = elements.any((e) => e.text);
    final action = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        builder: (s) => SafeArea(
            top: false,
            child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  title: Text(widget.title.isEmpty
                      ? 'Действия с блоком'
                      : 'Что сделать с «${widget.title}»?'),
                  subtitle: const Text(
                      'Правила меняют только вид дневника, данные МЭШ не трогают.')),
              ListTile(
                  leading: const Icon(Icons.crop_square_rounded),
                  title: const Text('Правило рамки…'),
                  onTap: () => Navigator.pop(s, 'frame')),
              if (elements.isNotEmpty)
                ListTile(
                    leading: const Icon(Icons.palette_outlined),
                    title: const Text('Раскрасить элемент…'),
                    onTap: () => Navigator.pop(s, 'paint')),
              if (hasTexts)
                ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Переименовать текст…'),
                    onTap: () => Navigator.pop(s, 'rename')),
              TextButton(
                  onPressed: () => Navigator.pop(s),
                  child: const Text('Отмена'))
            ]))));
    if (!context.mounted || action == null) return;
    if (action == 'frame') {
      _editFrame(context);
      return;
    }
    final labelMode = action == 'rename';
    // Renaming applies to captions only; painting may target a block too.
    final picked = await pickStudioElement(
        context,
        labelMode ? elements.where((e) => e.text).toList() : elements,
        labelMode: labelMode);
    if (picked == null || !context.mounted) return;
    await showStudioEditor(context, ctrl, picked, labelMode: labelMode);
  }
}

void _openEditor(BuildContext context, AppController ctrl,
    {BlockFrameRule? original, BlockFrameRule? draft}) {
  if (original == null &&
      ctrl.settings.blockFrameRules.length >= BlockFrameRule.maxRules) {
    showAppSnackBar(context, const SnackBar(
        content: Text('Список правил заполнен. Удалите ненужное правило.')));
    return;
  }
  Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) =>
          _RuleEditor(ctrl: ctrl, original: original, draft: draft)));
}

class FrameRulesCard extends StatelessWidget {
  final AppController ctrl;
  const FrameRulesCard({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final s = ctrl.settings;
    return Card(
        child: Column(children: [
      const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
              'Каждый раздел настраивается отдельно. Нажмите правило для правки или удерживайте блок в дневнике, чтобы выбрать рамку для него.')),
      for (final rule in s.blockFrameRules)
        ListTile(
          leading: Icon(Icons.crop_square_rounded,
              color: MeshTheme.frameColor(s, rule)),
          title: Text(rule.target.label),
          subtitle: Text(rule.description),
          onTap: () => _openEditor(context, ctrl, original: rule),
          trailing: Semantics(
              label: '${rule.target.label} · ${rule.description}',
              child: Switch(
                  value: rule.enabled,
                  onChanged: (on) => ctrl.updateSettings(
                          ctrl.settings.copyWith(blockFrameRules: [
                        for (final r in ctrl.settings.blockFrameRules)
                          r.condition == rule.condition ? r.withEnabled(on) : r,
                      ])))),
        ),
      if (s.blockFrameRules.isEmpty)
        const ListTile(title: Text('Правил нет — только обычная обводка')),
      Padding(
          padding: const EdgeInsets.all(12),
          child: OutlinedButton.icon(
              onPressed: s.blockFrameRules.length < BlockFrameRule.maxRules
                  ? () => _openEditor(context, ctrl)
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('Добавить правило'))),
    ]));
  }
}

class _RuleEditor extends StatefulWidget {
  final AppController ctrl;
  final BlockFrameRule? original, draft;
  const _RuleEditor({required this.ctrl, this.original, this.draft});
  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  final _form = GlobalKey<FormState>();
  late FrameTarget target;
  late FrameWhen when;
  late DateTime day;
  late int weekday;
  late final TextEditingController number, title, time, hex;
  String? message;

  @override
  void initState() {
    super.initState();
    final r = widget.original ?? widget.draft;
    target = r?.target ?? FrameTarget.lesson;
    when = r?.when ?? FrameWhen.once;
    day = MeshDateUtils.strictIsoDay(r?.dateIso ?? '') ?? DateTime.now();
    weekday =
        r?.weekday ?? (widget.draft != null ? day.weekday : DateTime.monday);
    number = TextEditingController(text: r?.number?.toString() ?? '');
    time = TextEditingController(text: r?.startTime ?? '');
    title = TextEditingController(text: r?.title ?? '');
    hex = TextEditingController(text: r?.color == null ? '' : _hex(r!.color!));
  }

  static String _hex(int argb) =>
      '#${(argb & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  static int? _parseColor(String raw) {
    final value = raw.trim();
    if (!RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(value)) return null;
    return 0xff000000 | int.parse(value.replaceFirst('#', ''), radix: 16);
  }

  @override
  void dispose() {
    number.dispose();
    title.dispose();
    time.dispose();
    hex.dispose();
    super.dispose();
  }

  Future<void> _pickColor() async {
    final s = widget.ctrl.settings;
    final initial = _parseColor(hex.text) ??
        (MeshTheme.frameColor(
                    s, const BlockFrameRule(FrameTarget.lesson, FrameWhen.daily)) ??
                MeshTheme.defaultDarkFrame)
            .toARGB32();
    final picked =
        await showMeshColorPicker(context, initialColor: Color(initial));
    if (!mounted || picked == null) return;
    setState(() => hex.text = _hex(picked.toARGB32()));
  }

  void _resetColor() => setState(() => hex.clear());

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
        context: context,
        initialDate: day,
        firstDate: DateTime(day.year < 1900 ? day.year : 1900),
        lastDate: DateTime(day.year > 2100 ? day.year : 2100, 12, 31));
    if (mounted && picked != null) setState(() => day = picked);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final original = widget.original;
    final rule = BlockFrameRule(target, when,
        dateIso: when == FrameWhen.once ? MeshDateUtils.toIsoDate(day) : null,
        weekday: when == FrameWhen.weekly ? weekday : null,
        number: target.hasNumber ? int.tryParse(number.text.trim()) : null,
        title: target.hasTitle ? title.text.trim() : '',
        startTime: target.hasTitle ? time.text.trim() : '',
        color: _parseColor(hex.text),
        enabled: original?.enabled ?? true);
    final s = widget.ctrl.settings;
    final others =
        s.blockFrameRules.where((r) => r.condition != original?.condition);
    if (others.any((r) => r.condition == rule.condition)) {
      setState(() => message =
          'Для этого блока уже есть такое правило. Измените его в списке.');
      return;
    }
    widget.ctrl.updateSettings(s.copyWith(blockFrameRules: [...others, rule]));
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) =>
            AlertDialog(title: const Text('Удалить это правило?'), actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Отмена')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Удалить')),
            ]));
    if (!mounted || ok != true) return;
    final s = widget.ctrl.settings;
    widget.ctrl.updateSettings(s.copyWith(blockFrameRules: [
      for (final r in s.blockFrameRules)
        if (r.condition != widget.original!.condition) r
    ]));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.ctrl.settings;
    final color = _parseColor(hex.text);
    final preview = color == null
        ? MeshTheme.frameColor(
            s, const BlockFrameRule(FrameTarget.lesson, FrameWhen.daily))!
        : Color(color);
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.original == null
              ? 'Новое правило рамки'
              : 'Правило рамки'),
          actions: [
            if (widget.original != null)
              IconButton(
                  tooltip: 'Удалить правило',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _delete),
          ]),
      body: SafeArea(
          child: Form(
              key: _form,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  DropdownButtonFormField<FrameTarget>(
                                      initialValue: target,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                          labelText: 'Что обводить'),
                                      items: [
                                        for (final t in FrameTarget.values)
                                          DropdownMenuItem(
                                              value: t, child: Text(t.label))
                                      ],
                                      onChanged: (v) {
                                        if (v != null)
                                          setState(() {
                                            target = v;
                                            if (v != FrameTarget.lesson &&
                                                when == FrameWhen.activeLesson)
                                              when = FrameWhen.today;
                                            number.clear();
                                            title.clear();
                                            time.clear();
                                            message = null;
                                          });
                                      }),
                                  const SizedBox(height: 16),
                                  DropdownButtonFormField<FrameWhen>(
                                      key: ValueKey(target),
                                      initialValue: when,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                          labelText: 'Когда'),
                                      items: [
                                        for (final w in FrameWhen.values)
                                          if (target == FrameTarget.lesson ||
                                              w != FrameWhen.activeLesson)
                                            DropdownMenuItem(
                                                value: w, child: Text(w.label))
                                      ],
                                      onChanged: (v) {
                                        if (v != null)
                                          setState(() {
                                            when = v;
                                            message = null;
                                          });
                                      }),
                                  if (when == FrameWhen.once)
                                    ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading:
                                            const Icon(Icons.event_outlined),
                                        title: Text(MeshDateUtils.formatRuDate(
                                            MeshDateUtils.toIsoDate(day))),
                                        subtitle: const Text('Выбрать дату'),
                                        onTap: _pickDate),
                                  if (when == FrameWhen.weekly)
                                    Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8),
                                        child: Wrap(spacing: 5, children: [
                                          for (final (i, label)
                                              in BlockFrameRule
                                                  .weekdayLabels.indexed)
                                            ChoiceChip(
                                                label: Text(label),
                                                selected: weekday == i + 1,
                                                onSelected: (_) => setState(
                                                    () => weekday = i + 1)),
                                        ])),
                                  if (target.hasNumber)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 16),
                                        child: TextFormField(
                                            controller: number,
                                            keyboardType: TextInputType.number,
                                            decoration: InputDecoration(
                                                labelText:
                                                    target == FrameTarget.lesson
                                                        ? 'Номер урока'
                                                        : 'Номер перемены',
                                                helperText:
                                                    'Пусто — любой номер'),
                                            validator: (v) {
                                              final value = (v ?? '').trim();
                                              final n = int.tryParse(value);
                                              return value.isEmpty ||
                                                      (n != null &&
                                                          n >= 1 &&
                                                          n <= 99)
                                                  ? null
                                                  : 'Введите номер от 1 до 99';
                                            })),
                                  if (target.hasTitle)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 16),
                                        child: TextFormField(
                                            controller: title,
                                            maxLength: 160,
                                            decoration: InputDecoration(
                                                labelText:
                                                    target == FrameTarget.lesson
                                                        ? 'Предмет'
                                                        : 'Название события',
                                                helperText:
                                                    'Точное название или пусто — любое'))),
                                  const SizedBox(height: 16),
                                  if (target.hasTitle)
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 16),
                                        child: TextFormField(
                                            controller: time,
                                            decoration: const InputDecoration(
                                                labelText: 'Время начала',
                                                hintText: '08:30',
                                                helperText:
                                                    'Пусто — любое время'),
                                            validator: (v) => (v ?? '')
                                                        .trim()
                                                        .isEmpty ||
                                                    BlockFrameRule.validTime(
                                                        v!.trim())
                                                ? null
                                                : 'Укажите время в формате ЧЧ:ММ')),
                                  TextFormField(
                                      controller: hex,
                                      autocorrect: false,
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                          labelText: 'Цвет рамки',
                                          hintText: '#7B8BF5',
                                          helperText:
                                              'Любой цвет #RRGGBB. Пусто — цвет темы.'),
                                      validator: (v) =>
                                          (v ?? '').trim().isEmpty ||
                                                  _parseColor(v!) != null
                                              ? null
                                              : 'Пример цвета: #12A4EF'),
                                  const SizedBox(height: 8),
                                  Wrap(spacing: 4, children: [
                                    for (final swatch
                                        in MeshTheme.frameSwatches)
                                      IconButton(
                                          tooltip: _hex(swatch.toARGB32()),
                                          icon:
                                              Icon(Icons.circle, color: swatch),
                                          onPressed: () => setState(() => hex
                                              .text = _hex(swatch.toARGB32())))
                                  ]),
                                  const SizedBox(height: 4),
                                  Row(children: [
                                    Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                            color: color == null
                                                ? Colors.transparent
                                                : Color(color),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .outlineVariant))),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: OutlinedButton.icon(
                                            onPressed: _pickColor,
                                            icon: const Icon(
                                                Icons.palette_outlined),
                                            label:
                                                const Text('Выбрать цвет…'))),
                                    if (hex.text.trim().isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      TextButton(
                                          onPressed: _resetColor,
                                          child: const Text('Сбросить')),
                                    ],
                                  ]),
                                  const SizedBox(height: 8),
                                  Card(
                                      shape: MeshTheme.blockShape(s,
                                          frame: preview),
                                      child: const ListTile(
                                          title: Text(
                                              'Так будет выглядеть рамка'))),
                                  const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 12),
                                      child: Text(
                                          'Разовая дата важнее недели, затем идут «сегодня», «завтра» и текущее занятие, затем «каждый день». При равенстве важнее точное условие, затем последнее сохранённое правило.')),
                                ]))),
                    if (message != null)
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(message!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))),
                    Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: FilledButton(
                            onPressed: _save,
                            child: const Text('Сохранить правило'))),
                  ]))),
    );
  }
}

import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';

/// The only editor of frame conditions. Screen widgets only resolve a color.
class FrameRulesCard extends StatelessWidget {
  final AppController ctrl;
  const FrameRulesCard({super.key, required this.ctrl});

  void _open(BuildContext context, [BlockFrameRule? rule]) {
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _RuleEditor(ctrl: ctrl, original: rule)));
  }

  @override
  Widget build(BuildContext context) {
    final s = ctrl.settings;
    return Card(
        child: Column(children: [
      const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
              'Каждый раздел настраивается отдельно. Нажмите правило, чтобы изменить дату, повтор или цвет.')),
      for (final rule in s.blockFrameRules)
        ListTile(
          leading: Icon(Icons.crop_square_rounded,
              color: MeshTheme.frameColor(s, rule)),
          title: Text(rule.target.label),
          subtitle: Text(rule.description),
          onTap: () => _open(context, rule),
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
                  ? () => _open(context)
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('Добавить правило'))),
    ]));
  }
}

class _RuleEditor extends StatefulWidget {
  final AppController ctrl;
  final BlockFrameRule? original;
  const _RuleEditor({required this.ctrl, this.original});
  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  final _form = GlobalKey<FormState>();
  late FrameTarget target;
  late FrameWhen when;
  late DateTime day;
  late int weekday;
  late final TextEditingController number, title, hex;
  String? message;

  @override
  void initState() {
    super.initState();
    final r = widget.original;
    target = r?.target ?? FrameTarget.lesson;
    when = r?.when ?? FrameWhen.once;
    day = MeshDateUtils.strictIsoDay(r?.dateIso ?? '') ?? DateTime.now();
    weekday = r?.weekday ?? DateTime.monday;
    number = TextEditingController(text: r?.number?.toString() ?? '');
    title = TextEditingController(text: r?.title ?? '');
    hex = TextEditingController(text: r?.color == null ? '' : _hex(r!.color!));
  }

  static String _hex(int argb) =>
      '#${(argb & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  int? get _color {
    final value = hex.text.trim();
    if (!RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(value)) return null;
    return 0xff000000 | int.parse(value.replaceFirst('#', ''), radix: 16);
  }

  @override
  void dispose() {
    number.dispose();
    title.dispose();
    hex.dispose();
    super.dispose();
  }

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
        color: _color,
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
    final color = _color;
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
              child: ListView(padding: const EdgeInsets.all(16), children: [
                DropdownButtonFormField<FrameTarget>(
                    value: target,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Что обводить'),
                    items: [
                      for (final t in FrameTarget.values)
                        DropdownMenuItem(value: t, child: Text(t.label))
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
                          message = null;
                        });
                    }),
                const SizedBox(height: 16),
                DropdownButtonFormField<FrameWhen>(
                    key: ValueKey(target),
                    value: when,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Когда'),
                    items: [
                      for (final w in FrameWhen.values)
                        if (target == FrameTarget.lesson ||
                            w != FrameWhen.activeLesson)
                          DropdownMenuItem(value: w, child: Text(w.label))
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
                      leading: const Icon(Icons.event_outlined),
                      title: Text(MeshDateUtils.formatRuDate(
                          MeshDateUtils.toIsoDate(day))),
                      subtitle: const Text('Выбрать дату'),
                      onTap: _pickDate),
                if (when == FrameWhen.weekly)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Wrap(spacing: 5, children: [
                        for (final (i, label)
                            in BlockFrameRule.weekdayLabels.indexed)
                          ChoiceChip(
                              label: Text(label),
                              selected: weekday == i + 1,
                              onSelected: (_) =>
                                  setState(() => weekday = i + 1)),
                      ])),
                if (target.hasNumber)
                  Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: TextFormField(
                          controller: number,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                              labelText: target == FrameTarget.lesson
                                  ? 'Номер урока'
                                  : 'Номер перемены',
                              helperText: 'Пусто — любой номер'),
                          validator: (v) {
                            final value = (v ?? '').trim();
                            final n = int.tryParse(value);
                            return value.isEmpty ||
                                    (n != null && n >= 1 && n <= 99)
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
                              labelText: target == FrameTarget.lesson
                                  ? 'Предмет'
                                  : 'Название события',
                              helperText:
                                  'Точное название или пусто — любое'))),
                const SizedBox(height: 16),
                TextFormField(
                    controller: hex,
                    autocorrect: false,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Цвет рамки',
                        hintText: '#7B8BF5',
                        helperText: 'Любой цвет #RRGGBB. Пусто — цвет темы.'),
                    validator: (_) => hex.text.trim().isEmpty || color != null
                        ? null
                        : 'Пример цвета: #12A4EF'),
                const SizedBox(height: 8),
                Wrap(spacing: 4, children: [
                  for (final swatch in MeshTheme.frameSwatches)
                    IconButton(
                        tooltip: _hex(swatch.toARGB32()),
                        icon: Icon(Icons.circle, color: swatch),
                        onPressed: () =>
                            setState(() => hex.text = _hex(swatch.toARGB32())))
                ]),
                Card(
                    shape: MeshTheme.blockShape(s, frame: preview),
                    child: const ListTile(
                        title: Text('Так будет выглядеть рамка'))),
                const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                        'Разовая дата важнее недели, затем идут «сегодня», «завтра» и текущее занятие, затем «каждый день». При равенстве важнее точное условие, затем последнее сохранённое правило.')),
                if (message != null)
                  Text(message!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                FilledButton(
                    onPressed: _save, child: const Text('Сохранить правило')),
              ]))),
    );
  }
}

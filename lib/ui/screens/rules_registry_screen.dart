import 'package:flutter/material.dart';
import '../widgets/mesh_color_picker.dart';
import '../studio/studio_pick.dart';
import '../../core/models/app_settings.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import 'frame_rules_editor.dart';
import 'home_shell.dart' show navTabMeta;

/// One place that lists every customization rule the user has ever saved:
/// renames, colors, gesture assignments and calendar frames — each editable
/// and removable. Editors stay single-owner: renames/colors open the rule
/// editor, frames open [FrameRulesCard] rows, gestures open the assignment
/// sheet that mirrors gesture training.
class RulesRegistryScreen extends StatelessWidget {
  final AppController ctrl;
  const RulesRegistryScreen({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
        listenable: ctrl,
        builder: (context, _) {
          final style = ctrl.settings.interactions;
          final renames =
              style.rules.where((r) => r.effect == DisplayEffect.label).toList();
          final paints =
              style.rules.where((r) => r.effect == DisplayEffect.color).toList();
          final empty = renames.isEmpty &&
              paints.isEmpty &&
              style.colors.isEmpty &&
              style.bindings.isEmpty &&
              ctrl.settings.blockFrameRules.isEmpty;
          return Scaffold(
              appBar: AppBar(title: ChromeTitle(ctrl, 'registry', 'Реестр правил')),
              body: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
                  children: [
                const Text(
                    'Все сохранённые правила дневника: подписи, цвета, жесты и рамки. '
                    'Нажмите правило, чтобы изменить, или значок корзины, чтобы удалить. '
                    'Новое правило можно создать касанием в дневнике в режиме «Жесты, цвета и подписи».',
                    style: TextStyle(fontSize: 12.5)),
                const SizedBox(height: 10),
                _cap('ПЕРЕИМЕНОВАНИЯ', renames.length),
                if (renames.isEmpty)
                  const _Empty('Переименований нет — названия показываются как в МЭШ.')
                else
                  for (final r in renames)
                    _RuleTile(
                        leading: const Icon(Icons.drive_file_rename_outline),
                        title: r.note == null || r.note!.isEmpty
                            ? 'Подпись «${r.label}»'
                            : '${r.note} → «${r.label}»',
                        subtitle: Text(windowLabel(r.window)),
                        onTap: () => _editRule(context, ctrl, r),
                        onDelete: () => _removeRule(context, ctrl, r.key)),
                _cap('ЦВЕТА', paints.length + style.colors.length),
                if (paints.isEmpty && style.colors.isEmpty)
                  const _Empty('Своих цветов нет — используется тема.')
                else ...[
                  for (final r in paints)
                    _RuleTile(
                        leading: Icon(Icons.circle,
                            color: Color(r.color ?? 0xff888888)),
                        title: r.note == null || r.note!.isEmpty
                            ? describeSelector(r.selector)
                            : r.note!,
                        subtitle: Text(windowLabel(r.window)),
                        onTap: () => _editRule(context, ctrl, r),
                        onDelete: () => _removeRule(context, ctrl, r.key)),
                  for (final e in style.colors.entries)
                    _RuleTile(
                        leading: Icon(Icons.circle, color: Color(e.value)),
                        title: describeSelector(e.key),
                        subtitle: const Text('Окраска по касанию (старый формат)'),
                        onTap: () => _editLegacyColor(context, ctrl, e.key, e.value),
                        onDelete: () => ctrl.updateSettings(ctrl.settings.copyWith(
                            interactions:
                                style.paint(e.key, null)))),
                ],
                _cap('ЖЕСТЫ', style.bindings.length),
                if (style.bindings.isEmpty)
                  const _Empty('Своих жестов нет — работают стандартные.')
                else
                  for (final e in style.bindings.entries)
                    _BindingTile(
                        bindingKey: e.key,
                        value: e.value,
                        onTap: () => _editBinding(context, ctrl, e.key)),
                _cap('РАМКИ', ctrl.settings.blockFrameRules.length),
                FrameRulesCard(ctrl: ctrl),
                if (empty)
                  const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                          'Правил пока нет: включите «Жесты, цвета и подписи» в Профиле или удерживайте урок в Расписании.',
                          style: TextStyle(fontSize: 12.5))),
              ]));
        });
  }

  Widget _cap(String title, int count) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 6),
      child: Text('$title · $count',
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: MeshTheme.markThree)));

  Future<void> _removeRule(
      BuildContext context, AppController ctrl, String key) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Удалить правило?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Отмена')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Удалить'))
                ]));
    if (ok != true) return;
    await ctrl.updateSettings(
        ctrl.settings.copyWith(interactions: ctrl.settings.interactions.removeRule(key)));
  }

  Future<void> _editRule(
      BuildContext context, AppController ctrl, DisplayRule rule) async {
    final updated = await showDialog<DisplayRule>(
        context: context,
        builder: (_) => _RuleDialog(rule: rule));
    if (updated == null) return;
    // Nothing changed — keep the rule in place (its order sets priority).
    if (updated.key == rule.key &&
        updated.label == rule.label &&
        updated.color == rule.color &&
        updated.note == rule.note &&
        updated.showOriginal == rule.showOriginal) return;
    final style = ctrl.settings.interactions;
    await ctrl.updateSettings(ctrl.settings.copyWith(
        interactions: style.copyWith(
            rules: List.unmodifiable([
      for (final r in style.rules)
        if (r.key != rule.key) r,
      updated,
    ]))));
  }

  Future<void> _editLegacyColor(
      BuildContext context, AppController ctrl, String path, int argb) async {
    final picked = await showDialog<int>(
        context: context,
        builder: (_) => _LegacyColorDialog(initial: argb));
    if (picked == null) return;
    await ctrl.updateSettings(ctrl.settings
        .copyWith(interactions: ctrl.settings.interactions.paint(path, picked)));
  }

  Future<void> _editBinding(
      BuildContext context, AppController ctrl, String key) async {
    final parsed = parseBindingKey(key);
    if (parsed == null) return;
    final current = ctrl.settings.interactions.bindings[key];
    final choices = <String>{
      if (current != null) current,
      ...areaActionIds(parsed.area),
      'back',
      for (final t in NavTabId.values) 'nav.${t.name}',
    }.toList()
      ..sort();
    final picked = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (s) => FractionallySizedBox(
            heightFactor: .72,
            child: Column(children: [
              ListTile(
                  title: Text(
                      'Свайп ${parsed.side == SwipeSide.right ? 'вправо' : 'влево'} · ${areaLabel(parsed.area)}'),
                  subtitle: Text(parsed.role == null
                      ? 'Для всего экрана'
                      : 'Для блоков «${parsed.role}»')),
              Expanded(
                  child: ListView(children: [
                for (final id in choices)
                  ListTile(
                      title: Text(actionLabel(id)),
                      trailing: id == current ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.pop(s, id)),
                ListTile(
                    title: const Text('Снять назначение'),
                    onTap: () => Navigator.pop(s, '')),
              ])),
              SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                          onPressed: () => Navigator.pop(s),
                          child: const Text('Отмена'))))
            ])));
    if (picked == null) return;
    final action = picked.isEmpty ? null : picked;
    await ctrl.updateSettings(ctrl.settings.copyWith(
        interactions: ctrl.settings.interactions
            .bind(parsed.area, parsed.side, parsed.role, action)));
  }
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty(this.text);
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      child: Text(text, style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)));
}

class _RuleTile extends StatelessWidget {
  final Widget leading;
  final String title;
  final Widget subtitle;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  const _RuleTile(
      {required this.leading,
      required this.title,
      required this.subtitle,
      required this.onTap,
      required this.onDelete});
  @override
  Widget build(BuildContext context) => Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
          leading: leading,
          title: Text(title, style: const TextStyle(fontSize: 14)),
          subtitle: DefaultTextStyle.merge(
              style: TextStyle(
                  fontSize: 11.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
              child: subtitle),
          isThreeLine: false,
          onTap: onTap,
          trailing: IconButton(
              tooltip: 'Удалить правило',
              icon: const Icon(Icons.delete_outline),
              onPressed: onDelete)));
}

class _BindingTile extends StatelessWidget {
  final String bindingKey, value;
  final VoidCallback onTap;
  const _BindingTile(
      {required this.bindingKey, required this.value, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final parsed = parseBindingKey(bindingKey);
    return Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: ListTile(
            leading: Icon(
                parsed?.side == SwipeSide.left
                    ? Icons.swipe_left_rounded
                    : Icons.swipe_right_rounded,
                color: Theme.of(context).colorScheme.primary),
            title: Text(
                parsed == null
                    ? bindingKey
                    : 'Свайп ${parsed.side == SwipeSide.right ? 'вправо' : 'влево'} → ${actionLabel(value)}',
                style: const TextStyle(fontSize: 14)),
            subtitle: Text(parsed == null
                ? value
                : '${areaLabel(parsed.area)} · ${parsed.role == null ? 'весь экран' : 'блоки «${parsed.role}»'}'),
            onTap: onTap));
  }
}

class _RuleDialog extends StatefulWidget {
  final DisplayRule rule;
  const _RuleDialog({required this.rule});
  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  late RuleWindow window = widget.rule.window;
  late final TextEditingController input = TextEditingController(
      text: widget.rule.effect == DisplayEffect.label
          ? (widget.rule.label ?? '')
          : _hex(widget.rule.color));

  static String _hex(int? argb) => argb == null
      ? ''
      : '#${(argb & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  int? get color {
    if (widget.rule.effect != DisplayEffect.color) return null;
    final v = input.text.trim().replaceFirst(RegExp(r'^#'), '');
    return RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(v)
        ? 0xff000000 | int.parse(v, radix: 16)
        : null;
  }

  String? get label =>
      widget.rule.effect == DisplayEffect.label ? DisplayRule.cleanLabel(input.text) : null;

  Future<void> pickColor() async {
    final initial = color ?? widget.rule.color ?? 0xff3e61c4;
    final picked =
        await showMeshColorPicker(context, initialColor: Color(initial));
    if (!mounted || picked == null) return;
    setState(() => input.text = _hex(picked.toARGB32()));
  }

  Future<void> select(DisplayPeriod? p) async {
    if (p == null) return;
    if (p == DisplayPeriod.range) {
      final range = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100, 12, 31),
          initialEntryMode: DatePickerEntryMode.calendarOnly);
      if (!mounted || range == null) return;
      setState(() => window = RuleWindow(
          p, MeshDateUtils.toIsoDate(range.start), MeshDateUtils.toIsoDate(range.end)));
    } else {
      setState(() => window = RuleWindow.forTarget(
          p, MeshDateUtils.toIsoDate(DateTime.now()), DateTime.now()));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.rule.effect == DisplayEffect.label
              ? 'Изменить переименование'
              : 'Изменить цвет'),
          content: SingleChildScrollView(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Text(widget.rule.note?.isNotEmpty == true
                    ? widget.rule.note!
                    : describeSelector(widget.rule.selector)),
                DropdownButton<DisplayPeriod>(
                    isExpanded: true,
                    value: window.period,
                    onChanged: select,
                    items: [
                      for (final p in DisplayPeriod.values)
                        DropdownMenuItem(
                            value: p,
                            child: Text(switch (p) {
                              DisplayPeriod.occurrence => 'Только этот элемент',
                              DisplayPeriod.day => 'Похожие в этот день',
                              DisplayPeriod.nextWeek => 'Похожие на следующей неделе',
                              DisplayPeriod.always => 'Все похожие · всегда',
                              DisplayPeriod.range => 'Похожие за период…',
                            }, maxLines: 2))
                    ]),
                if (window.from.isNotEmpty)
                  Text(window.from == window.to
                      ? window.from
                      : '${window.from} — ${window.to}'),
                if (widget.rule.effect == DisplayEffect.color) ...[
                  Row(children: [
                    Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                            color: color == null
                                ? Colors.transparent
                                : Color(color!),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: OutlinedButton.icon(
                            onPressed: pickColor,
                            icon: const Icon(Icons.palette_outlined),
                            label: const Text('Выбрать цвет…'))),
                  ]),
                  const SizedBox(height: 6),
                  Wrap(children: [
                    for (final c in const [
                      0xff3e61c4,
                      0xff238069,
                      0xffaa454b,
                      0xffa67720,
                      0xff715bb1,
                      0xff20252d,
                      0xffeeeeee
                    ])
                      IconButton(
                          tooltip: '#${(c & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                          icon: Icon(Icons.circle, color: Color(c)),
                          onPressed: () =>
                              setState(() => input.text = _hex(c)))
                  ]),
                ],
                TextField(
                    controller: input,
                    maxLength: widget.rule.effect == DisplayEffect.label ? 80 : 7,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                        labelText: widget.rule.effect == DisplayEffect.label
                            ? 'Своя подпись'
                            : 'Цвет #RRGGBB')),
              ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: (widget.rule.effect == DisplayEffect.label
                        ? label == null
                        : color == null)
                    ? null
                    : () => Navigator.pop(
                        context,
                        DisplayRule(widget.rule.effect, widget.rule.selector,
                            window,
                            color: color,
                            label: label,
                            showOriginal: widget.rule.showOriginal,
                            note: widget.rule.note)),
                child: const Text('Сохранить'))
          ]);
}

class _LegacyColorDialog extends StatefulWidget {
  final int initial;
  const _LegacyColorDialog({required this.initial});
  @override
  State<_LegacyColorDialog> createState() => _LegacyColorDialogState();
}

class _LegacyColorDialogState extends State<_LegacyColorDialog> {
  late final TextEditingController input =
      TextEditingController(text: _hex(widget.initial));
  static String _hex(int argb) =>
      '#${(argb & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  int? get color {
    final v = input.text.trim().replaceFirst(RegExp(r'^#'), '');
    return RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(v)
        ? 0xff000000 | int.parse(v, radix: 16)
        : null;
  }

  Future<void> pickColor() async {
    final picked = await showMeshColorPicker(context,
        initialColor: Color(color ?? widget.initial));
    if (!mounted || picked == null) return;
    setState(() => input.text = _hex(picked.toARGB32()));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Изменить цвет'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                      color: color == null
                          ? Colors.transparent
                          : Color(color!),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color:
                              Theme.of(context).colorScheme.outlineVariant))),
              const SizedBox(width: 10),
              Expanded(
                  child: OutlinedButton.icon(
                      onPressed: pickColor,
                      icon: const Icon(Icons.palette_outlined),
                      label: const Text('Выбрать цвет…'))),
            ]),
            const SizedBox(height: 6),
            Wrap(children: [
              for (final c in const [
                0xff3e61c4,
                0xff238069,
                0xffaa454b,
                0xffa67720,
                0xff715bb1,
                0xff20252d,
                0xffeeeeee
              ])
                IconButton(
                    tooltip: _hex(c),
                    icon: Icon(Icons.circle, color: Color(c)),
                    onPressed: () => setState(() => input.text = _hex(c)))
            ]),
            TextField(
                controller: input,
                maxLength: 7,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Цвет #RRGGBB')),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: color == null
                    ? null
                    : () => Navigator.pop(context, color),
                child: const Text('Сохранить'))
          ]);
}

/// Human-readable window description shared with the registry rows.
String windowLabel(RuleWindow w) => switch (w.period) {
      DisplayPeriod.occurrence => 'Только этот элемент',
      DisplayPeriod.day => 'Похожие в этот день',
      DisplayPeriod.nextWeek => 'Похожие на следующей неделе (${w.from}–${w.to})',
      DisplayPeriod.always => 'Все похожие · всегда',
      DisplayPeriod.range => 'За период: ${w.from} — ${w.to}',
    };

const Map<String, String> _areaLabels = {
  'schedule': 'Расписание',
  'homeworks': 'Задания',
  'school': 'Школа',
  'olympiads': 'Олимпиады',
  'marks.bySubject': 'Оценки · По предметам',
  'marks.byDate': 'Оценки · По датам',
};

String areaLabel(String area) {
  final known = _areaLabels[area];
  if (known != null) return known;
  if (area.startsWith('section.')) return 'Разделы МЭШ';
  if (area == 'nav') return 'Нижняя панель';
  return area;
}

String actionLabel(String id) {
  if (id == 'back') return 'Вернуться назад';
  if (id == 'hit.open') return 'Открыть блок под свайпом';
  if (id == 'day.prev') return 'Расписание: предыдущий день';
  if (id == 'day.next') return 'Расписание: следующий день';
  if (id == 'tab.bySubject') return 'Оценки: По предметам';
  if (id == 'tab.byDate') return 'Оценки: По датам';
  if (id.startsWith('nav.')) {
    final t = NavTabId.values.where((e) => e.name == id.substring(4)).firstOrNull;
    return t == null ? id : 'Перейти в «${navTabMeta(t).label}»';
  }
  if (id.startsWith('filter.')) {
    final f = HomeworkFilter.values
        .where((e) => e.name == id.substring(7))
        .firstOrNull;
    return f == null ? id : 'Задания: ${f.label}';
  }
  final tab = RegExp(r'^tab\.(\d+)$').firstMatch(id);
  if (tab != null) return 'Вкладка ${int.parse(tab.group(1)!) + 1}';
  return id;
}

/// Actions a gesture can be re-bound to inside the registry, per area.
List<String> areaActionIds(String area) {
  switch (area) {
    case 'schedule':
      return const ['day.prev', 'day.next'];
    case 'homeworks':
      return [
        for (final f in HomeworkFilter.values)
          if (f == HomeworkFilter.upcoming ||
              f == HomeworkFilter.tomorrow ||
              f == HomeworkFilter.withCdz)
            'filter.${f.name}'
      ];
    case 'marks.bySubject':
      return const ['tab.byDate'];
    case 'marks.byDate':
      return const ['tab.bySubject'];
    case 'olympiads':
      return const ['tab.0', 'tab.1'];
    default:
      if (area.startsWith('section.'))
        return const ['tab.0', 'tab.1', 'tab.2', 'tab.3', 'tab.4', 'tab.5'];
      return const [];
  }
}

({String area, String? role, SwipeSide side})? parseBindingKey(String key) {
  final colon = key.lastIndexOf(':');
  if (colon <= 0) return null;
  final side = SwipeSide.values
      .where((s) => s.name == key.substring(colon + 1))
      .firstOrNull;
  if (side == null) return null;
  final head = key.substring(0, colon);
  final slash = head.lastIndexOf('/');
  if (slash <= 0) return null;
  final role = head.substring(slash + 1);
  return (
    area: head.substring(0, slash),
    role: role == 'all' ? null : role,
    side: side
  );
}

/// Best-effort human description for rules saved before notes existed.
String describeSelector(String selector) {
  final parts = selector.split('/');
  final part = parts.last;
  String area;
  if (parts.isNotEmpty && parts.first == 'chrome') {
    final group = parts.length > 1 ? parts[1] : '';
    return 'Подпись · ${group == 'nav' ? 'нижняя панель' : 'верхние вкладки'}';
  }
  if (_areaLabels.containsKey(parts.first) ||
      parts.first.startsWith('section.') ||
      parts.first.startsWith('marks.')) {
    area = parts.first;
  } else {
    area = parts.length > 1 ? parts[1] : parts.first;
  }
  final kind = switch (part) {
    'bg' => 'Фон блока',
    'title' => 'Название',
    'name' => 'Название',
    'time' => 'Время',
    'room' => 'Кабинет',
    'teacher' => 'Учитель',
    'date' => 'Дата',
    'weekday' => 'День недели',
    'summary' => 'Подпись',
    _ => 'Элемент',
  };
  return '$kind · ${areaLabel(area)}';
}

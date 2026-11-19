import 'package:flutter/material.dart';
import '../../core/models/interaction_style.dart';
import '../../core/utils/date_utils.dart';

class DisplayPick {
  final RuleWindow window;
  final int? color;
  final String? alias;
  final bool original;
  const DisplayPick(this.window,
      {this.color, this.alias, this.original = true});
}

class ScopedEditor extends StatefulWidget {
  final String title, similar;
  final DisplayTarget target;
  final DisplayRule? current;
  final int? legacyColor;
  final bool isLabel, lesson;
  const ScopedEditor(
      {super.key,
      required this.title,
      required this.similar,
      required this.target,
      required this.isLabel,
      required this.lesson,
      this.current,
      this.legacyColor});
  @override
  State<ScopedEditor> createState() => _ScopedEditorState();
}

class _ScopedEditorState extends State<ScopedEditor> {
  late final now = DateTime.now();
  late RuleWindow window =
      widget.current?.window ?? const RuleWindow(DisplayPeriod.occurrence);
  late bool original = widget.current?.showOriginal ?? true;
  late final input = TextEditingController(
      text: widget.isLabel
          ? (widget.current?.label ?? widget.title)
          : initialHex());
  String initialHex() {
    final c = widget.current?.color ?? widget.legacyColor;
    return c == null ? '' : '#${hex(c)}';
  }

  String hex(int v) =>
      (v & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase();
  int? get color {
    final v = input.text.trim().replaceFirst(RegExp(r'^#'), '');
    return RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(v)
        ? int.parse('ff$v', radix: 16)
        : null;
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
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
          p,
          MeshDateUtils.toIsoDate(range.start),
          MeshDateUtils.toIsoDate(range.end)));
    } else {
      setState(() => window = RuleWindow.forTarget(p, widget.target.day, now));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.isLabel ? 'Изменить подпись' : 'Изменить цвет'),
          content: SingleChildScrollView(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                Text(widget.similar),
                DropdownButton<DisplayPeriod>(
                    isExpanded: true,
                    value: window.period,
                    onChanged: select,
                    items: [
                      for (final p in DisplayPeriod.values)
                        DropdownMenuItem(
                            value: p,
                            child: Text(
                                switch (p) {
                                  DisplayPeriod.occurrence =>
                                    'Только этот элемент',
                                  DisplayPeriod.day => 'Похожие в этот день',
                                  DisplayPeriod.nextWeek =>
                                    'Похожие на следующей неделе',
                                  DisplayPeriod.always =>
                                    'Все похожие · всегда',
                                  DisplayPeriod.range => 'Похожие за период…'
                                },
                                maxLines: 2))
                    ]),
                if (window.from.isNotEmpty)
                  Text(window.from == window.to
                      ? window.from
                      : '${window.from} — ${window.to}'),
                if (!widget.isLabel)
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
                          tooltip: '#${hex(c)}',
                          icon: Icon(Icons.circle, color: Color(c)),
                          onPressed: () =>
                              setState(() => input.text = '#${hex(c)}'))
                  ]),
                TextField(
                    controller: input,
                    maxLength: widget.isLabel ? 80 : 7,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                        labelText:
                            widget.isLabel ? 'Своя подпись' : 'Цвет #RRGGBB')),
                if (widget.isLabel && widget.lesson)
                  CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Показывать исходное название ниже'),
                      value: original,
                      onChanged: (v) => setState(() => original = v == true)),
              ])),
          actions: [
            if (widget.current != null || widget.legacyColor != null)
              TextButton(
                  onPressed: () => Navigator.pop(context, DisplayPick(window)),
                  child: const Text('Снять правило')),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: (widget.isLabel
                        ? DisplayRule.cleanLabel(input.text) == null
                        : color == null)
                    ? null
                    : () => Navigator.pop(
                        context,
                        DisplayPick(window,
                            color: widget.isLabel ? null : color,
                            alias: widget.isLabel ? input.text.trim() : null,
                            original: original)),
                child: const Text('Применить'))
          ]);
}

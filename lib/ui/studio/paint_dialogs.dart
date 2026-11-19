import 'package:flutter/material.dart';

class PaintTarget {
  final String key, label;
  const PaintTarget(this.key, this.label);
}

/// null = cancel the dialog, (color:null) = explicitly restore theme default.
Future<({int? color})?> pickElementColor(
        BuildContext context, String label, int? current) =>
    showDialog<({int? color})>(
        context: context, builder: (_) => _Picker(label, current));

class _Picker extends StatefulWidget {
  final String label;
  final int? current;
  const _Picker(this.label, this.current);
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late final text = TextEditingController(
      text: widget.current == null ? '' : '#${_hex(widget.current!)}');
  static String _hex(int v) =>
      (v & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase();
  int? get parsed {
    final s = text.text.trim().replaceFirst(RegExp(r'^#'), '');
    return RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(s)
        ? int.parse('ff$s', radix: 16)
        : null;
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.label),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(children: [
              for (final v in const [
                0xff3e61c4,
                0xff238069,
                0xffaa454b,
                0xffa67720,
                0xff715bb1,
                0xff20252d,
                0xffeeeeee
              ])
                IconButton(
                    tooltip: '#${_hex(v)}',
                    onPressed: () => setState(() => text.text = '#${_hex(v)}'),
                    icon: Icon(Icons.circle, color: Color(v)))
            ]),
            TextField(
                controller: text,
                onChanged: (_) => setState(() {}),
                maxLength: 7,
                decoration: InputDecoration(
                    labelText: 'Цвет #RRGGBB',
                    errorText: text.text.isNotEmpty && parsed == null
                        ? 'Нужно 6 HEX-цифр'
                        : null)),
            if (parsed != null) Container(height: 24, color: Color(parsed!))
          ])),
          actions: [
            if (widget.current != null)
              TextButton(
                  onPressed: () =>
                      Navigator.pop(context, (color: null as int?)),
                  child: const Text('Цвет темы')),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: parsed == null
                    ? null
                    : () => Navigator.pop(context, (color: parsed)),
                child: const Text('Применить'))
          ]);
}

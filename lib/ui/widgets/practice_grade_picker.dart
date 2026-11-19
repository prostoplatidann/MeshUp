import 'package:flutter/material.dart';

class PracticeGradePicker extends StatelessWidget {
  final int selected;
  final int? profile;
  final ValueChanged<int> onChanged;
  const PracticeGradePicker(
      {super.key,
      required this.selected,
      required this.profile,
      required this.onChanged});
  @override
  Widget build(BuildContext context) => DropdownButton<int>(
          isExpanded: true,
          value: selected,
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          items: [
            const DropdownMenuItem(
                value: 0, child: Text('Задания · все классы')),
            for (var n = 1; n <= 11; n++)
              DropdownMenuItem(
                  value: n,
                  child: Text('$n класс${profile == n ? ' · мой класс' : ''}')),
            const DropdownMenuItem(value: -1, child: Text('Класс не указан'))
          ]);
}

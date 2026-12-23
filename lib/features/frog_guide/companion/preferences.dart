import 'package:flutter/material.dart';
import '../../../core/models/frog_presence.dart';

Future<FrogPresence?> showFrogPresencePicker(
    BuildContext context, FrogPresence current) {
  return showModalBottomSheet<FrogPresence>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(
            title: Text('Лягушка МЭШапа'),
            subtitle: Text('Настройка действует на этом устройстве.')),
        for (final mode in FrogPresence.values)
          ListTile(
            title: Text(mode.label),
            subtitle: Text(mode.hint),
            trailing: mode == current ? const Icon(Icons.check_rounded) : null,
            onTap: () => Navigator.pop(sheet, mode),
          )
      ])),
    ),
  );
}

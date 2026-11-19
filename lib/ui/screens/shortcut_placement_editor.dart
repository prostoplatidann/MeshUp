import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../state/app_controller.dart';

String _label(NavTabId tab) => switch (tab) {
      NavTabId.school => 'Школа',
      NavTabId.marks => 'Оценки',
      NavTabId.schedule => 'Расписание',
      NavTabId.homeworks => 'Задания',
      _ => tab.name
    };
String shortcutLocation(AppSettings settings, SchoolTileId tile) {
  final places = settings.placementsOf(tile);
  return places.isEmpty ? 'Скрыто' : places.map(_label).join(' и ');
}

Future<void> chooseShortcutPlacement(
    BuildContext context, AppController ctrl, SchoolTileId tile) async {
  final draft = ctrl.settings.placementsOf(tile);
  final saved = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
          builder: (c, set) => AlertDialog(
                  title: Text('Где показывать «${tile.title}»?'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'Отметьте одно или несколько мест. Без отметок ярлык будет скрыт.'),
                    for (final tab in MeshExtraShortcut.destinations(tile))
                      CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(_label(tab)),
                          value: draft.contains(tab),
                          onChanged: (v) => set(() {
                                if (v == true) {
                                  draft.add(tab);
                                } else {
                                  draft.remove(tab);
                                }
                              }))
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Отмена')),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text('Сохранить'))
                  ])));
  if (saved == true)
    await ctrl.updateSettings(ctrl.settings.placeShortcut(tile, draft));
}

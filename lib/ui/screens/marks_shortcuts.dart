import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../state/app_controller.dart';
import '../studio/studio_block.dart';
import 'native_sections.dart';
import 'school_screen.dart' show iconForSchoolTile;

Iterable<Widget> marksShortcutCards(
    BuildContext context, AppController ctrl) sync* {
  for (final s in MeshExtraShortcut.all.where((s) =>
      s.tab == NavTabId.marks && ctrl.settings.isMeshExtraEnabled(s.id))) {
    yield StudioBlock(
        id: s.tile.name,
        role: 'shortcut',
        label: s.title,
        open: () => openNativeSection(context, ctrl, s.tile),
        builder: (bg) => Card(
            color: bg,
            child: ListTile(
                leading: Icon(iconForSchoolTile(s.tile)),
                title: StudioText('title', s.tile.title),
                subtitle: StudioText('subtitle', s.tile.subtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openNativeSection(context, ctrl, s.tile))));
  }
}

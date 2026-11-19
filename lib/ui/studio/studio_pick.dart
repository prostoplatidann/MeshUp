import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../core/models/app_settings.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import 'scoped_editor.dart';

/// One tappable caption or block in the diary. Text elements can also be
/// renamed (label effect); block elements offer background painting only.
class StudioElement {
  final DisplayTarget target;
  final String legacy, label, similar;
  final bool text, lesson;
  const StudioElement(this.target, this.legacy, this.label, this.similar,
      {this.text = false, this.lesson = false});
  String get choiceLabel =>
      text ? 'Текст «$label»' : 'Фон блока «$label»';
}

/// App chrome caption outside diary blocks (bottom navigation, top tabs).
/// Works without a block scope: its scope is the whole app, so any caption can
/// be painted or renamed, and a shared family colors all similar buttons.
class StudioChromeText extends StatelessWidget {
  final AppController ctrl;
  final String group, part, text;
  final String? allLabel;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  const StudioChromeText(this.ctrl, this.group, this.part, this.text,
      {super.key, this.allLabel, this.style, this.maxLines, this.overflow});
  StudioElement _element(DisplayTarget target) =>
      StudioElement(target, '', text, allLabel ?? 'Этот текст', text: true);
  @override
  Widget build(BuildContext context) {
    final path = 'chrome/$group/$part';
    final target = DisplayTarget(path, path,
        MeshDateUtils.toIsoDate(DateTime.now()),
        alternatives: {
          if (allLabel != null) 'chrome/$group/all': allLabel!,
        });
    final style0 = ctrl.settings.interactions;
    final c = style0.resolve(target, DisplayEffect.color)?.color;
    final element = _element(target);
    if (c == null)
      return MetaData(
          metaData: element,
          child:
              Text(text, style: style, maxLines: maxLines, overflow: overflow));
    return MetaData(
        metaData: element,
        child: Text(text,
            style: (style ?? const TextStyle()).copyWith(color: Color(c)),
            maxLines: maxLines,
            overflow: overflow));
  }
}

/// Metadata elements hit under [global] inside the [content] boundary, front
/// to back. [textOnly] keeps captions only (renaming mode).
List<StudioElement> studioElementsAt(GlobalKey content, Offset global,
    {bool textOnly = false}) {
  final box = content.currentContext?.findRenderObject() as RenderBox?;
  if (box == null || !box.attached) return const [];
  final hits = BoxHitTestResult();
  if (!box.hitTest(hits, position: box.globalToLocal(global))) return const [];
  final seen = <String>{};
  return hits.path
      .map((e) => e.target)
      .whereType<RenderMetaData>()
      .map((m) => m.metaData)
      .whereType<StudioElement>()
      .where((e) => (!textOnly || e.text) && seen.add(e.target.occurrence))
      .toList();
}

/// Chooser between the captions/blocks under one tap, from nearest to general.
Future<StudioElement?> pickStudioElement(
    BuildContext context, List<StudioElement> elements,
    {required bool labelMode}) async {
  if (elements.isEmpty) return null;
  if (elements.length == 1) return elements.first;
  return showModalBottomSheet<StudioElement>(
      context: context,
      useSafeArea: true,
      builder: (s) => SafeArea(
          top: false,
          child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                title: Text(labelMode
                    ? 'Какой текст изменить?'
                    : 'Что окрасить?')),
            for (final e in elements)
              ListTile(title: Text(e.choiceLabel), onTap: () => Navigator.pop(s, e)),
            TextButton(
                onPressed: () => Navigator.pop(s), child: const Text('Отмена'))
          ]))));
}

/// One editor for both entries: studio tap and the long-press menu. Applies a
/// confirmed [DisplayPick] to the interaction settings.
Future<void> showStudioEditor(
    BuildContext context, AppController ctrl, StudioElement element,
    {required bool labelMode}) async {
  final owner = ctrl.dayOrderOwner;
  final style = ctrl.settings.interactions;
  final effect = labelMode ? DisplayEffect.label : DisplayEffect.color;
  final picked = await showDialog<DisplayPick>(
      context: context,
      builder: (_) => ScopedEditor(
          title: element.label,
          similar: element.similar,
          target: element.target,
          isLabel: labelMode,
          lesson: element.lesson,
          current: style.resolve(element.target, effect),
          legacyColor: labelMode ? null : style.colors[element.legacy],
          legacyPath:
              element.legacy.isEmpty ? null : element.legacy));
  if (picked == null || !context.mounted) return;
  await applyDisplayPick(context, ctrl, element, picked, labelMode: labelMode,
      ownerAtPick: owner);
}

Future<void> applyDisplayPick(BuildContext context, AppController ctrl,
    StudioElement element, DisplayPick picked,
    {required bool labelMode, String? ownerAtPick}) async {
  if (ownerAtPick != null && ownerAtPick != ctrl.dayOrderOwner) return;
  var updated = ctrl.settings.interactions;
  if (picked.removeKey != null) updated = updated.removeRule(picked.removeKey!);
  if (picked.removeLegacyPath != null) {
    updated = updated.paint(picked.removeLegacyPath!, null);
  }
  if (picked.color != null || picked.alias != null) {
    updated = updated.setRule(element.target, picked.window,
        labelMode ? DisplayEffect.label : DisplayEffect.color,
        family: picked.family,
        color: picked.color,
        label: picked.alias,
        showOriginal: picked.original,
        note: element.choiceLabel,
        replaceKey: picked.removeKey);
  }
  await ctrl.updateSettings(ctrl.settings.copyWith(interactions: updated));
}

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
  String get choiceLabel => text ? 'Текст «$label»' : 'Фон блока «$label»';
}

/// Provides the AppController to chrome captions anywhere in the app. Studio
/// chrome sits outside StudioScope, so StudioSurface hosts this provider above
/// its child and captions read the controller without threading it through
/// every widget.
class StudioChromeScope extends InheritedWidget {
  final AppController ctrl;
  const StudioChromeScope(
      {super.key, required this.ctrl, required super.child});
  static AppController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StudioChromeScope>()?.ctrl;
  @override
  bool updateShouldNotify(StudioChromeScope oldWidget) =>
      ctrl != oldWidget.ctrl;
}

/// App chrome caption outside diary blocks (bottom navigation, top tabs).
/// Works without a block scope: its scope is the whole app, so any caption can
/// be painted or renamed, and a shared family colors all similar buttons.
class StudioChromeText extends StatelessWidget {
  final AppController? ctrl;
  final String group, part, text;
  final String? allLabel;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  const StudioChromeText(this.ctrl, this.group, this.part, this.text,
      {super.key, this.allLabel, this.style, this.maxLines, this.overflow});

  /// The same element the widget paints with, for long-press menus: one
  /// factory so chrome captions and their menus never diverge.
  static StudioElement elementFor(String group, String part, String text,
      {String? allLabel}) {
    final path = 'chrome/$group/$part';
    final target = DisplayTarget(
        path, path, MeshDateUtils.toIsoDate(DateTime.now()),
        alternatives: {
          if (allLabel != null) 'chrome/$group/all': allLabel,
        });
    return StudioElement(target, '', text, allLabel ?? 'Этот текст',
        text: true);
  }

  /// Chrome caption whose selector is derived from its own text, for sweeping
  /// shared widgets (settings captions, menu tiles): the original text is the
  /// stable key, so identical captions rename together ("все похожие · всегда").
  /// The controller comes from [StudioChromeScope] installed by StudioSurface;
  /// without it (bare pages in tests, embedded use) the caption stays plain.
  factory StudioChromeText.auto(BuildContext context, String group, String text,
      {required String groupLabel,
      TextStyle? style,
      int? maxLines,
      TextOverflow? overflow}) {
    return StudioChromeText(null, group, text, text,
        allLabel: groupLabel,
        style: style,
        maxLines: maxLines,
        overflow: overflow);
  }

  @override
  Widget build(BuildContext context) {
    final element = elementFor(group, part, text, allLabel: allLabel);
    final ctrl = this.ctrl ?? StudioChromeScope.maybeOf(context);
    // Chrome sits outside any StudioScope, so it listens to the controller
    // itself: a new rule must recolor/rename the caption immediately.
    if (ctrl == null) {
      return MetaData(
          metaData: element,
          child:
              Text(text, style: style, maxLines: maxLines, overflow: overflow));
    }
    return MetaData(
        metaData: element,
        child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final style1 = ctrl.settings.interactions;
              final c =
                  style1.resolve(element.target, DisplayEffect.color)?.color;
              final alias =
                  style1.resolve(element.target, DisplayEffect.label)?.label;
              return Text(alias ?? text,
                  style: c == null
                      ? style
                      : (style ?? const TextStyle()).copyWith(color: Color(c)),
                  maxLines: maxLines,
                  overflow: overflow);
            }));
  }
}

Future<T?> showStudioActions<T>(
  BuildContext context,
  String title,
  List<(IconData, String, T)> actions, {
  String? hint,
}) =>
    showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) {
        final theme = Theme.of(s);
        final cs = theme.colorScheme;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: theme.textTheme.titleLarge),
                if (hint != null) ...[
                  const SizedBox(height: 6),
                  Text(hint,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: cs.onSurfaceVariant)),
                ],
                const SizedBox(height: 16),
                for (final (icon, label, value) in actions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: cs.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Icon(icon, color: cs.primary),
                        title: Text(label),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.pop(s, value),
                      ),
                    ),
                  ),
                TextButton(
                    onPressed: () => Navigator.pop(s),
                    child: const Text('Отмена')),
              ],
            ),
          ),
        );
      },
    );

/// Long-press menu for captions and backgrounds, with an optional action
/// such as reordering navigation tabs.
Future<void> showElementMenu(
    BuildContext context, AppController ctrl, List<StudioElement> elements,
    {String? reorderLabel, VoidCallback? onReorder}) async {
  if (elements.isEmpty) return;
  final captions = elements.where((element) => element.text).toList();
  final action = await showStudioActions<String>(
    context,
    'Что сделать с «${elements.first.label}»?',
    [
      (Icons.palette_outlined, 'Раскрасить элемент…', 'paint'),
      if (captions.isNotEmpty)
        (Icons.edit_outlined, 'Переименовать текст…', 'rename'),
      if (reorderLabel != null && onReorder != null)
        (Icons.swap_vert_rounded, '$reorderLabel…', 'reorder'),
    ],
    hint: 'Изменения видны только в приложении. Данные МЭШ сохранятся.',
  );
  if (!context.mounted || action == null) return;
  if (action == 'reorder') {
    onReorder!();
    return;
  }
  final labelMode = action == 'rename';
  final element = await pickStudioElement(
      context, labelMode ? captions : elements,
      labelMode: labelMode);
  if (element == null || !context.mounted) return;
  await showStudioEditor(context, ctrl, element, labelMode: labelMode);
}

Future<void> showChromeMenu(
        BuildContext context, AppController ctrl, StudioElement element,
        {String? reorderLabel, VoidCallback? onReorder}) =>
    showElementMenu(context, ctrl, [element],
        reorderLabel: reorderLabel, onReorder: onReorder);

/// Screen title with the shared chrome rules; long press opens the chrome
/// menu (paint, rename) directly on the title.
class ChromeTitle extends StatelessWidget {
  final AppController ctrl;
  final String part, text;
  final TextStyle? style;
  final int? maxLines;
  const ChromeTitle(this.ctrl, this.part, this.text,
      {super.key, this.style, this.maxLines});
  @override
  Widget build(BuildContext context) {
    final element = StudioChromeText.elementFor('appbar', part, text,
        allLabel: 'Заголовки экранов');
    return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: () => showChromeMenu(context, ctrl, element),
        child: StudioChromeText(ctrl, 'appbar', part, text,
            allLabel: 'Заголовки экранов', style: style, maxLines: maxLines));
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
  return showStudioActions<StudioElement>(
    context,
    labelMode ? 'Какой текст изменить?' : 'Что окрасить?',
    [
      for (final e in elements)
        (
          e.text ? Icons.text_fields_rounded : Icons.layers_outlined,
          e.choiceLabel,
          e
        ),
    ],
  );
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
          legacyPath: element.legacy.isEmpty ? null : element.legacy));
  if (picked == null || !context.mounted) return;
  await applyDisplayPick(context, ctrl, element, picked,
      labelMode: labelMode, ownerAtPick: owner);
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

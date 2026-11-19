import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../core/models/app_settings.dart';
import '../../core/utils/date_utils.dart';
import 'scoped_editor.dart';
import 'studio_actions.dart';
import 'studio_host.dart';

Color readableOn(Color ink, Color bg) {
  double ratio(Color a, Color b) {
    final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
    return x > y ? x / y : y / x;
  }

  if (ratio(Color.alphaBlend(ink, bg), bg) >= 4.5) return ink;
  return ratio(Colors.black, bg) > ratio(Colors.white, bg)
      ? Colors.black
      : Colors.white;
}

class _Element {
  final DisplayTarget target;
  final String legacy, label, similar;
  final bool text, lesson;
  const _Element(this.target, this.legacy, this.label, this.similar,
      {this.text = false, this.lesson = false});
}

class _BlockScope extends InheritedWidget {
  final String path, family, day, owner;
  final Color? balancedBg;
  final String? subject;
  const _BlockScope(this.path, this.family, this.day, this.owner,
      this.balancedBg, this.subject,
      {required super.child});
  DisplayTarget target(String part, {String? similar, bool lesson = false}) {
    final base = '$owner/${similar ?? '$family/$part'}',
        area = path.split('/').first;
    final subj = subject == null
        ? null
        : InteractionStyle.elementKey(subject!.trim().toLowerCase());
    return DisplayTarget('$owner/$path/$part', base, day,
        familyLabel: similar != null
            ? 'Такие кнопки во всём дневнике'
            : 'Похожие в этом разделе',
        alternatives: {
          if (similar != null)
            '$owner/$area/$similar': 'Такие кнопки в этом разделе',
          if (similar != null && subj != null)
            '$owner/$subj/$similar':
                'Такие кнопки только по предмету «$subject»',
          if (lesson && subj != null)
            '$owner/subject/$subj/title':
                'Название «$subject» во всём дневнике',
        });
  }

  @override
  bool updateShouldNotify(_BlockScope old) =>
      path != old.path ||
      day != old.day ||
      family != old.family ||
      owner != old.owner ||
      subject != old.subject ||
      balancedBg != old.balancedBg;
}

class StudioText extends StatelessWidget {
  final String part, text;
  final String? similar, legacyPath;
  final bool lesson;
  final Color? backdrop;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  const StudioText(this.part, this.text,
      {super.key,
      this.style,
      this.similar,
      this.legacyPath,
      this.lesson = false,
      this.backdrop,
      this.maxLines,
      this.overflow});
  @override
  Widget build(BuildContext context) {
    final scope = StudioScope.of(context),
        b = context.dependOnInheritedWidgetOfExactType<_BlockScope>();
    if (scope == null || b == null)
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    final element = _Element(b.target(part, similar: similar, lesson: lesson),
        legacyPath ?? '${b.path}/$part', text, 'Такие подписи: «$text»',
        text: true, lesson: lesson);
    final c = scope.style.resolve(element.target, DisplayEffect.color)?.color ??
        scope.style.colors[element.legacy];
    final alias = scope.style.resolve(element.target, DisplayEffect.label);
    final ink = c != null
        ? Color(c)
        : style?.color ??
            DefaultTextStyle.of(context).style.color ??
            Theme.of(context).colorScheme.onSurface;
    final rendered = (style ?? const TextStyle()).copyWith(
        color: b.balancedBg == null
            ? ink
            : readableOn(ink, backdrop ?? b.balancedBg!));
    Widget label = Text(alias?.label ?? text,
        style: rendered, maxLines: maxLines, overflow: overflow);
    if (lesson && alias?.showOriginal == true && alias?.label != text)
      label = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            label,
            Text(text,
                style: rendered.copyWith(
                    fontSize: 11, fontWeight: FontWeight.normal))
          ]);
    return MetaData(metaData: element, child: label);
  }
}

/// Includes icon and padding in the editable caption hit area, not only glyphs.
class StudioCaptionHit extends StatelessWidget {
  final String part, text, similar;
  final Widget child;
  const StudioCaptionHit(this.part, this.text, this.similar,
      {super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final b = context.dependOnInheritedWidgetOfExactType<_BlockScope>();
    return b == null
        ? child
        : MetaData(
            metaData: _Element(b.target(part, similar: similar),
                '${b.path}/$part', text, 'Такие кнопки: «$text»',
                text: true),
            behavior: HitTestBehavior.translucent,
            child: child);
  }
}

class StudioBlock extends StatelessWidget {
  final String id, role, label;
  final String? family, day, subject;
  final VoidCallback? open;
  final Widget Function(Color? color) builder;
  const StudioBlock(
      {super.key,
      required this.id,
      required this.label,
      required this.role,
      this.family,
      this.subject,
      this.day,
      this.open,
      required this.builder});
  static Color? backgroundOf(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<_BlockScope>()?.balancedBg;
  static ColorScheme palette(BuildContext context, Color? bg) {
    final cs = Theme.of(context).colorScheme;
    if (bg == null || StudioScope.of(context)?.style.autoContrast != true)
      return cs;
    Color ink(Color c) => readableOn(c, bg);
    return cs.copyWith(
        onSurface: ink(cs.onSurface),
        onSurfaceVariant: ink(cs.onSurfaceVariant),
        primary: ink(cs.primary),
        secondary: ink(cs.secondary),
        outline: ink(cs.outline));
  }

  Future<void> _pick(BuildContext context, StudioScope scope, GlobalKey content,
      Offset global) async {
    final box = content.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final hits = BoxHitTestResult();
    box.hitTest(hits, position: box.globalToLocal(global));
    final labels = scope.mode == StudioMode.labels;
    final seen = <String>{};
    final elements = hits.path
        .map((e) => e.target)
        .whereType<RenderMetaData>()
        .map((m) => m.metaData)
        .whereType<_Element>()
        .where((e) => (!labels || e.text) && seen.add(e.target.occurrence))
        .toList();
    if (elements.isEmpty) return;
    final ctrl = scope.ctrl, owner = ctrl.dayOrderOwner;
    final target = labels
        ? elements.first
        : await showModalBottomSheet<_Element>(
            context: context,
            useSafeArea: true,
            builder: (s) => SafeArea(
                top: false,
                child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const ListTile(title: Text('Что окрасить?')),
                  for (final e in elements)
                    ListTile(
                        title: Text(e.text
                            ? 'Текст «${e.label}»'
                            : 'Фон блока «${e.label}»'),
                        onTap: () => Navigator.pop(s, e)),
                  TextButton(
                      onPressed: () => Navigator.pop(s),
                      child: const Text('Отмена'))
                ]))));
    if (target == null ||
        !context.mounted ||
        ctrl.studioMode != scope.mode ||
        owner != ctrl.dayOrderOwner) return;
    final style = ctrl.settings.interactions,
        effect = labels ? DisplayEffect.label : DisplayEffect.color;
    final picked = await showDialog<DisplayPick>(
        context: context,
        builder: (_) => ScopedEditor(
            title: target.label,
            similar: target.similar,
            target: target.target,
            isLabel: labels,
            lesson: target.lesson,
            current: style.resolve(target.target, effect),
            legacyColor: labels ? null : style.colors[target.legacy]));
    if (picked == null ||
        !context.mounted ||
        ctrl.studioMode != scope.mode ||
        owner != ctrl.dayOrderOwner) return;
    var updated = ctrl.settings.interactions.setRule(
        target.target, picked.window, effect,
        family: picked.family,
        color: picked.color,
        label: picked.alias,
        showOriginal: picked.original);
    if (!labels &&
        picked.color == null &&
        picked.window.period == DisplayPeriod.occurrence)
      updated = updated.paint(target.legacy, null);
    await ctrl.updateSettings(ctrl.settings.copyWith(interactions: updated));
  }

  @override
  Widget build(BuildContext context) {
    final scope = StudioScope.of(context);
    if (scope == null) return builder(null);
    final parent = context.dependOnInheritedWidgetOfExactType<_BlockScope>();
    final path = '${scope.area}/$id',
        owner = InteractionStyle.elementKey(scope.ctrl.dayOrderOwner);
    final rowDay = MeshDateUtils.strictIsoDay(day ?? '') != null
        ? day!
        : parent?.day ?? MeshDateUtils.toIsoDate(DateTime.now());
    final group = family ??
        '${scope.area}/$role-${InteractionStyle.elementKey(label.trim().toLowerCase())}';
    final target = DisplayTarget('$owner/$path/bg', '$owner/$group/bg', rowDay,
        familyLabel: 'Похожие блоки «$label»',
        alternatives: {
          if (subject != null)
            '$owner/${scope.area}/$role/bg':
                'Все такие карточки в этом разделе',
        });
    final color = scope.style.resolve(target, DisplayEffect.color)?.color ??
        scope.style.colors['$path/bg'];
    final bg = color == null ? null : Color(color),
        balanced = scope.style.autoContrast ? bg ?? parent?.balancedBg : null;
    final elem = _Element(target, '$path/bg', label, 'Такие блоки: «$label»');
    Widget body = _BlockScope(
        path, group, rowDay, owner, balanced, subject ?? parent?.subject,
        child: builder(bg));
    if (bg != null && balanced != null) {
      final theme = Theme.of(context), cs = palette(context, bg);
      body = Theme(
          data: theme.copyWith(
              colorScheme: cs,
              textTheme: theme.textTheme
                  .apply(bodyColor: cs.onSurface, displayColor: cs.onSurface)),
          child: body);
    }
    body = MetaData(
        metaData: elem, behavior: HitTestBehavior.translucent, child: body);
    if ((scope.mode != StudioMode.colors && scope.mode != StudioMode.labels) ||
        parent != null)
      return MetaData(
          metaData: BlockHit(role, label, open),
          behavior: HitTestBehavior.translucent,
          child: body);
    final content = GlobalKey();
    return Stack(children: [
      RepaintBoundary(key: content, child: body),
      Positioned.fill(
          child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _pick(context, scope, content, d.globalPosition)))
    ]);
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../core/models/app_settings.dart';
import 'paint_dialogs.dart';
import 'studio_actions.dart';
import 'studio_host.dart';

class _BlockScope extends InheritedWidget {
  final String path;
  const _BlockScope(this.path, {required super.child});
  @override
  bool updateShouldNotify(_BlockScope old) => path != old.path;
}

class StudioText extends StatelessWidget {
  final String part, text;
  final TextStyle? style;
  const StudioText(this.part, this.text, {super.key, this.style});
  @override
  Widget build(BuildContext context) {
    final scope = StudioScope.of(context),
        block = context.dependOnInheritedWidgetOfExactType<_BlockScope>();
    if (scope == null || block == null) return Text(text, style: style);
    final key = '${block.path}/$part', color = scope.style.colors[key];
    return MetaData(
        metaData: PaintTarget(key, 'Текст «$text»'),
        child: Text(text,
            style: color == null
                ? style
                : (style ?? const TextStyle()).copyWith(color: Color(color))));
  }
}

class StudioBlock extends StatelessWidget {
  final String id, role, label;
  final VoidCallback? open;
  final Widget Function(Color? color) builder;
  const StudioBlock(
      {super.key,
      required this.id,
      required this.label,
      required this.role,
      this.open,
      required this.builder});
  Future<void> _pick(BuildContext context, StudioScope scope, GlobalKey content,
      Offset global, String path) async {
    final box = content.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final hits = BoxHitTestResult();
    box.hitTest(hits, position: box.globalToLocal(global));
    final text = hits.path
        .map((e) => e.target)
        .whereType<RenderMetaData>()
        .map((e) => e.metaData)
        .whereType<PaintTarget>()
        .firstOrNull;
    final candidates = [
      if (text != null) text,
      PaintTarget('$path/bg', 'Фон блока «$label»')
    ];
    final target = await showModalBottomSheet<PaintTarget>(
        context: context,
        useSafeArea: true,
        builder: (s) => SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              const ListTile(title: Text('Что окрасить?')),
              for (final t in candidates)
                ListTile(
                    title: Text(t.label), onTap: () => Navigator.pop(s, t)),
              TextButton(
                  onPressed: () => Navigator.pop(s),
                  child: const Text('Отмена'))
            ])));
    if (target == null ||
        !context.mounted ||
        scope.ctrl.studioMode != StudioMode.colors) return;
    final c = scope.ctrl;
    final pick = await pickElementColor(
        context, target.label, c.settings.interactions.colors[target.key]);
    if (pick != null && context.mounted && c.studioMode == StudioMode.colors)
      await c.updateSettings(c.settings.copyWith(
          interactions: c.settings.interactions.paint(target.key, pick.color)));
  }

  @override
  Widget build(BuildContext context) {
    final scope = StudioScope.of(context);
    if (scope == null) return builder(null);
    final path = '${scope.area}/$id', color = scope.style.colors['$path/bg'];
    final body =
        _BlockScope(path, child: builder(color == null ? null : Color(color)));
    if (scope.mode != StudioMode.colors)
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
              onTapUp: (d) =>
                  _pick(context, scope, content, d.globalPosition, path)))
    ]);
  }
}

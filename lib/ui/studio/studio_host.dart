import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import '../../core/models/app_settings.dart';
import '../../state/app_controller.dart';
import 'studio_actions.dart';
export 'studio_actions.dart' show StudioAction;

class StudioScope extends InheritedWidget {
  final AppController ctrl;
  final String area;
  final InteractionStyle style;
  final StudioMode mode;
  const StudioScope(this.ctrl, this.area, this.style, this.mode,
      {super.key, required super.child});
  static StudioScope? of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<StudioScope>();
  @override
  bool updateShouldNotify(StudioScope old) =>
      area != old.area ||
      style != old.style ||
      mode != old.mode ||
      ctrl != old.ctrl;
}

/// Install a recognizer only for training, custom actions or a default. Only
/// horizontal drags enter the arena: taps, vertical scrolling and long press
/// keep their ordinary owners. Child scrollables keep their own drag gestures.
class StudioHost extends StatefulWidget {
  final AppController ctrl;
  final String area;
  final List<StudioAction> local;
  final ValueChanged<SwipeSide>? onUnboundSwipe;
  final Widget child;
  const StudioHost(
      {super.key,
      required this.ctrl,
      required this.area,
      this.local = const [],
      this.onUnboundSwipe,
      required this.child});
  @override
  State<StudioHost> createState() => _StudioHostState();
}

class _StudioHostState extends State<StudioHost> {
  Offset? start;
  double dx = 0;
  BlockHit? hit;
  bool asking = false;
  void down(DragDownDetails d) {
    start = d.globalPosition;
    dx = 0;
    hit = null;
    final result = HitTestResult();
    GestureBinding.instance
        .hitTestInView(result, d.globalPosition, View.of(context).viewId);
    hit = result.path
        .map((e) => e.target)
        .whereType<RenderMetaData>()
        .map((m) => m.metaData)
        .whereType<BlockHit>()
        .firstOrNull;
  }

  Future<void> finish() async {
    if (start == null || dx.abs() < 40 || asking) return;
    start = null;
    final c = widget.ctrl,
        area = widget.area,
        side = dx > 0 ? SwipeSide.right : SwipeSide.left,
        block = hit;
    final choices = rankedActions(context,
        area: area, side: side, local: widget.local, hit: block);
    final saved = c.settings.interactions.binding(area, side, block?.role);
    if (c.studioMode != StudioMode.gestures) {
      if (c.studioMode == StudioMode.off) {
        final action = choices.where((a) => a.id == saved).firstOrNull;
        if (action == null) {
          widget.onUnboundSwipe?.call(side);
        } else {
          action.run();
        }
      }
      return;
    }
    asking = true;
    final picked = await showModalBottomSheet<String>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (sheet) => FractionallySizedBox(
            heightFactor: .72,
            child: Column(children: [
              ListTile(
                  title: Text(
                      'Свайп ${side == SwipeSide.right ? 'вправо' : 'влево'} — что сделать?'),
                  subtitle: const Text('Сначала действия для этого места')),
              Expanded(
                  child: ListView(children: [
                for (final a in choices)
                  ListTile(
                      title: Text(a.label),
                      trailing: a.id == saved ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.pop(sheet, a.id)),
                if (saved != null)
                  ListTile(
                      title: const Text('Снять назначение'),
                      onTap: () => Navigator.pop(sheet, 'reset'))
              ])),
              SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8))),
                          onPressed: () => Navigator.pop(sheet),
                          child: const Text('Отмена'))))
            ])));
    asking = false;
    if (!mounted ||
        picked == null ||
        c.studioMode != StudioMode.gestures ||
        widget.area != area) return;
    await c.updateSettings(c.settings.copyWith(
        interactions: c.settings.interactions
            .bind(area, side, block?.role, picked == 'reset' ? null : picked)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final c = widget.ctrl,
            style = c.settings.interactions,
            mode = c.studioMode;
        Widget child = widget.child;
        if (mode == StudioMode.gestures ||
            mode == StudioMode.off &&
                (style.hasArea(widget.area) || widget.onUnboundSwipe != null))
          child = GestureDetector(
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onHorizontalDragDown: down,
              onHorizontalDragUpdate: (d) =>
                  dx = d.globalPosition.dx - (start?.dx ?? d.globalPosition.dx),
              onHorizontalDragCancel: () {
                start = null;
              },
              onHorizontalDragEnd: (d) {
                if (start != null) dx = d.globalPosition.dx - start!.dx;
                finish();
              },
              child: child);
        if (mode != StudioMode.off)
          child = SafeArea(
              bottom: false,
              child: Column(children: [
                Material(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: Row(children: [
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(mode == StudioMode.gestures
                              ? 'Обучение: проведите влево или вправо'
                              : mode == StudioMode.labels
                                  ? 'Подписи: коснитесь названия или кнопки'
                                  : 'Цвет: коснитесь текста или плитки')),
                      TextButton(
                          onPressed: () => c.setStudioMode(StudioMode.off),
                          child: const Text('Готово'))
                    ])),
                Expanded(child: child)
              ]));
        return StudioScope(c, widget.area, style, mode, child: child);
      });
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

enum FrogPlatformKind { lesson, homework, mark, heading, book, shelf }

/// An ephemeral layout identity, never sent to the brain, logs or storage.
typedef FrogPlatformId = ({FrogPlatformKind kind, Object id});

@immutable
class FrogLanding {
  const FrogLanding(this.id, this.raw, this.visible, this.feet, this.clip);
  final FrogPlatformId id;
  final Rect raw, visible, clip;
  final List<Offset> feet;
}

class FrogWorldScope extends InheritedWidget {
  const FrogWorldScope({super.key, required this.world, required super.child});
  final FrogWorld? world;
  @override
  bool updateShouldNotify(FrogWorldScope old) => old.world != world;
}

/// Wrap an actual content widget, never insert layout space, alter semantics,
/// trigger scrolling, or paint a platform. Detached slivers immediately retire.
class FrogPlatform extends StatefulWidget {
  const FrogPlatform(this.kind, this.id, {super.key, required this.child});
  final FrogPlatformKind kind;
  final Object id;
  final Widget child;
  @override
  State<FrogPlatform> createState() => _PlatformState();
}

class _PlatformState extends State<FrogPlatform> {
  FrogWorld? _world;
  void _bind(FrogWorld? world) {
    if (identical(_world, world)) return;
    _world?._remove(this);
    _world = world;
    _world?._add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bind(context.dependOnInheritedWidgetOfExactType<FrogWorldScope>()?.world);
  }

  @override
  void didUpdateWidget(FrogPlatform old) {
    super.didUpdateWidget(old);
    _world?.schedule();
  }

  @override
  void deactivate() {
    _bind(null);
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _bind(context.getInheritedWidgetOfExactType<FrogWorldScope>()?.world);
  }

  @override
  Widget build(BuildContext context) =>
      _LayoutProbe(onLayout: () => _world?.schedule(), child: widget.child);
}

class _LayoutProbe extends SingleChildRenderObjectWidget {
  const _LayoutProbe({required this.onLayout, required super.child});
  final VoidCallback onLayout;
  @override
  RenderProxyBox createRenderObject(BuildContext context) =>
      _ProbeRender(onLayout);
  @override
  void updateRenderObject(BuildContext context, _ProbeRender renderObject) {
    renderObject.onLayout = onLayout;
  }
}

class _ProbeRender extends RenderProxyBox {
  _ProbeRender(this.onLayout);
  VoidCallback onLayout;
  @override
  void performLayout() {
    super.performLayout();
    onLayout();
  }
}

/// Holds only currently mounted production card elements and transient offsets.
/// Invalidated by layout, scroll, viewport metrics, route or date change.
/// There is no permanent ticker for an idle/hidden/off frog.
class FrogWorld {
  FrogWorld(this.schedule);
  final VoidCallback schedule;
  final _items = <_PlatformState>{};
  void _add(_PlatformState s) {
    _items.add(s);
    schedule();
  }

  void _remove(_PlatformState s) {
    _items.remove(s);
    schedule();
  }

  static const bodyWidth = 34.0, bodyHeight = 32.0;
  static Rect footprint(Offset f) => Rect.fromLTWH(
      f.dx - bodyWidth / 2, f.dy - bodyHeight, bodyWidth, bodyHeight);

  List<FrogLanding> measure(RenderBox viewport) {
    if (!viewport.attached || !viewport.hasSize || viewport.size.isEmpty)
      return [];
    Rect bounds(RenderBox b, Rect r) =>
        MatrixUtils.transformRect(b.getTransformTo(viewport), r);
    final scene = Offset.zero & viewport.size;
    final obstacles = <Rect>[];
    // Only interactive text/icon glyph extents, not a full-width text layout
    // rectangle. Never read or store the content string beyond length.
    var budget = 2300, exhausted = false;
    void collect(RenderObject o) {
      if (--budget < 0) {
        exhausted = true;
        return;
      }
      if (!o.attached || o is RenderOffstage && o.offstage) return;
      if (o is RenderBox && o.hasSize) {
        final raw = bounds(o, Offset.zero & o.size);
        if (!raw.isFinite || !raw.overlaps(scene)) return;
        if (o is RenderParagraph) {
          final length =
              o.text.toPlainText(includeSemanticsLabels: false).length;
          if (length > 0) {
            for (final b in o.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: length))) {
              final r = bounds(o, b.toRect());
              if (r.isFinite && !r.isEmpty) obstacles.add(r.inflate(1));
            }
          }
          return;
        }
        // Selectable reading text, entry fields, artwork and actual slider
        // tracks cannot be used as empty areas, even if they look blank.
        if (o is RenderEditable || o is RenderImage) {
          obstacles.add(raw);
          return;
        }
      }
      o.visitChildren(collect);
    }

    // Looking only at the actual content subtree excludes the frog itself.
    final child = viewport is RenderProxyBox ? viewport.child : null;
    if (child != null) collect(child);
    if (exhausted) return [];
    final found = <FrogLanding>[];
    for (final s in _items) {
      if (!s.mounted) continue;
      final r = s.context.findRenderObject();
      if (r is! RenderBox || !r.attached || !r.hasSize || r.size.isEmpty)
        continue;
      final raw = bounds(r, Offset.zero & r.size);
      if (!raw.isFinite || raw.width < 44) continue;
      var clip = scene;
      RenderObject? p = r.parent;
      while (p != null && p != viewport) {
        if (p is RenderOffstage && p.offstage) {
          clip = Rect.zero;
          break;
        }
        if (p is RenderBox && p is RenderAbstractViewport && p.hasSize) {
          clip = clip.intersect(bounds(p, Offset.zero & p.size));
        }
        p = p.parent;
      }
      if (p != viewport || clip.isEmpty) continue;
      final visible = raw.intersect(clip);
      // The top edge itself must still exist; do not land on the arbitrary
      // intersection produced when the upper part of a card is offscreen.
      if (visible.isEmpty ||
          visible.width < 44 ||
          visible.height < 12 ||
          (visible.top - raw.top).abs() > 1) continue;
      final inset = math.min(23.0, visible.width / 4);
      final left = visible.left + inset, right = visible.right - inset;
      final seats = <Offset>[];
      // Real top-edge seats, each checked against clipped text/controls.
      for (final f in const [0.0, 1.0, .22, .78, .39, .61, .5]) {
        final point = Offset(left + (right - left) * f, raw.top);
        final body = footprint(point);
        if (!clip.contains(body.topLeft) ||
            !clip.inflate(.01).contains(body.bottomRight)) continue;
        if (obstacles.any((r) => r.overlaps(body.deflate(.6)))) continue;
        seats.add(point);
      }
      if (seats.isNotEmpty)
        found.add(FrogLanding(
            (kind: s.widget.kind, id: s.widget.id), raw, visible, seats, clip));
    }
    found.sort((a, b) {
      final y = a.raw.top.compareTo(b.raw.top);
      return y != 0 ? y : a.raw.left.compareTo(b.raw.left);
    });
    return found;
  }
}

/// Explicit proxy giving the containing scene a common transform coordinate
/// system with every registered descendant. Has no paint/hit-test behavior.
class FrogViewportProbe extends SingleChildRenderObjectWidget {
  const FrogViewportProbe({super.key, required super.child});
  @override
  RenderProxyBox createRenderObject(BuildContext context) => RenderProxyBox();
}

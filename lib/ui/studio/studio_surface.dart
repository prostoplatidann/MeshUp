import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../core/models/app_settings.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../state/app_controller.dart';
import 'studio_pick.dart';

/// Wraps the whole diary (Navigator included) in coloring mode. Every tap is
/// intercepted first and asks what to do — paint the element or press the
/// button underneath — so app chrome outside diary blocks (bottom navigation,
/// app bars, pushed pages) stays reachable and paintable-by-choice.
class StudioSurface extends StatefulWidget {
  final AppController ctrl;
  final Widget child;
  const StudioSurface({super.key, required this.ctrl, required this.child});
  @override
  State<StudioSurface> createState() => _StudioSurfaceState();
}

class _StudioSurfaceState extends State<StudioSurface> {
  final GlobalKey _content = GlobalKey();
  bool _bypass = false;
  bool _asking = false;
  int _pointer = 0;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    return ListenableBuilder(
        listenable: ctrl,
        builder: (context, _) {
          if (ctrl.studioMode != StudioMode.colors || _bypass)
            return StudioChromeScope(
                ctrl: ctrl,
                child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    // Fallback long-press for captions without their own
                    // handler: inner handlers always win the arena, this one
                    // only answers where no widget answers.
                    onLongPressStart: _onLongPressStart,
                    child: RepaintBoundary(key: _content, child: widget.child)));
          // The lookup boundary wraps the child only: the interception layer
          // above it is opaque, so a boundary around the whole Stack would
          // never see the elements underneath when painting is picked.
          return StudioChromeScope(
              ctrl: ctrl,
              child: Stack(fit: StackFit.expand, children: [
                RepaintBoundary(key: _content, child: widget.child),
                Positioned.fill(
                    child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTapUp: (d) => _ask(context, d.globalPosition))),
                Positioned.fill(
                    child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onLongPressStart: _onLongPressStart)),
              ]));
        });
  }

  /// A context attached to a route-capable Navigator. The surface may sit
  /// BELOW the Navigator (tests, embedded use — its own context works) or
  /// ABOVE it in MaterialApp.builder, where sheets pushed with its own
  /// context fail with "context does not include a Navigator". In that case
  /// walk down the live element tree to the root Navigator and hand back the
  /// context of the element just UNDER it: Navigator.of() looks the Navigator
  /// up among ANCESTORS, so the Navigator's own context would throw.
  BuildContext? _sheetContext() {
    if (Navigator.maybeOf(context) != null) return context;
    BuildContext? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is NavigatorState) {
        e.visitChildElements((Element under) => found ??= under);
        return;
      }
      e.visitChildElements(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  /// Runs [action] with studio chrome safe: re-entrancy blocked and the
  /// interception layer removed for the whole action. Sheets opened on the
  /// root Navigator live INSIDE [child], i.e. UNDER that layer, and would
  /// otherwise swallow their own taps; the opaque layer would also stop a
  /// root hit test above the content, so the frame without it must land
  /// before any lookup.
  Future<void> _guarded(Future<void> Function() action) async {
    if (!mounted || _asking) return;
    _asking = true;
    setState(() => _bypass = true);
    await WidgetsBinding.instance.endOfFrame;
    try {
      await action();
    } finally {
      _asking = false;
      if (mounted) setState(() => _bypass = false);
    }
  }

  Future<void> _ask(BuildContext context, Offset global) async {
    await _guarded(() => _askInner(context, global));
  }

  /// Metadata elements hit at [global] in the live window, front to back. The
  /// lookup reuses the same hit test the working tap pipeline goes through,
  /// so it never depends on one boundary render object or its transforms.
  List<StudioElement> _elementsUnder(Offset global, {bool textOnly = false}) {
    final result = HitTestResult();
    GestureBinding.instance
        .hitTestInView(result, global, View.of(context).viewId);
    final seen = <String>{};
    return result.path
        .map((e) => e.target)
        .whereType<RenderMetaData>()
        .map((m) => m.metaData)
        .whereType<StudioElement>()
        .where((e) => (!textOnly || e.text) && seen.add(e.target.occurrence))
        .toList();
  }

  /// Long-press on a caption without its own handler: offer the rename editor
  /// for the text under the finger. Sites with their own long-press (diary
  /// blocks, chrome captions) never reach this — inner handlers win the arena.
  Future<void> _onLongPressStart(LongPressStartDetails d) async {
    await _guarded(() async {
      final elements = _elementsUnder(d.globalPosition, textOnly: true);
      if (!mounted || elements.isEmpty) return;
      final sheetContext = _sheetContext();
      if (sheetContext == null) return;
      final target = await pickStudioElement(sheetContext, elements,
          labelMode: true);
      if (target == null || !sheetContext.mounted) return;
      await showStudioEditor(sheetContext, widget.ctrl, target,
          labelMode: true);
    });
  }

  Future<void> _askInner(BuildContext context, Offset global) async {
    final sheetContext = _sheetContext();
    if (sheetContext == null) {
      showAppSnackBar(context, const SnackBar(
          content: Text('Режим окраски готов, но экран ещё не открылся. '
              'Попробуйте ещё раз.')));
      return;
    }
    // Capture the elements at the touched point BEFORE any route overlay
    // exists. After the sheet closes a mounted modal barrier would absorb
    // the hit test and the lookup would come back empty on the device.
    final elements = _elementsUnder(global);
    final choice = await showModalBottomSheet<String>(
        context: sheetContext,
        useSafeArea: true,
        builder: (s) => SafeArea(
            top: false,
            child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              const ListTile(
                  title: Text('Покрасить или нажать кнопку?'),
                  subtitle: Text(
                      'Сначала окраска, затем — обычное действие кнопки.')),
              ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Покрасить здесь…'),
                  onTap: () => Navigator.pop(s, 'paint')),
              ListTile(
                  leading: const Icon(Icons.touch_app_outlined),
                  title: const Text('Нажать кнопку под пальцем'),
                  onTap: () => Navigator.pop(s, 'press')),
              ListTile(
                  leading: const Icon(Icons.done_all_rounded),
                  title: const Text('Готово — выйти из режима'),
                  onTap: () => Navigator.pop(s, 'done')),
              ListTile(
                  leading: const Icon(Icons.close_rounded),
                  title: const Text('Отмена'),
                  onTap: () => Navigator.pop(s)),
            ]))));
    if (!mounted || !context.mounted || !sheetContext.mounted || choice == null) return;
    switch (choice) {
      case 'paint':
        if (!mounted) return;
        if (elements.isEmpty) {
          showAppSnackBar(context, const SnackBar(
              content: Text(
                  'Здесь нет подписей для окраски. Используйте «Нажать кнопку».')));
          return;
        }
        final element = await pickStudioElement(sheetContext, elements,
            labelMode: false);
        if (element == null || !sheetContext.mounted) return;
        await showStudioEditor(sheetContext, widget.ctrl, element,
            labelMode: false);
        return;
      case 'press':
        await _replayTap(global);
        return;
      case 'done':
        widget.ctrl.setStudioMode(StudioMode.off);
        return;
    }
  }

  /// Runs the tap the user chose to keep: removes the interception layer for
  /// one frame, then replays the pointer events onto the real widgets.
  Future<void> _replayTap(Offset global) async {
    if (!mounted) return;
    final pointer = ++_pointer;
    setState(() => _bypass = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final viewId = View.of(context).viewId;
    final result = HitTestResult();
    GestureBinding.instance.hitTestInView(result, global, viewId);
    GestureBinding.instance.dispatchEvent(
        PointerDownEvent(
            pointer: pointer,
            position: global,
            kind: PointerDeviceKind.touch),
        result);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    GestureBinding.instance.dispatchEvent(
        PointerUpEvent(
            pointer: pointer,
            position: global,
            kind: PointerDeviceKind.touch),
        result);
    if (!mounted) return;
    setState(() => _bypass = false);
  }
}

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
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
  int _pointer = 0;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    return ListenableBuilder(
        listenable: ctrl,
        builder: (context, _) {
          if (ctrl.studioMode != StudioMode.colors || _bypass)
            return RepaintBoundary(key: _content, child: widget.child);
          // The lookup boundary wraps the child only: the interception layer
          // above it is opaque, so a boundary around the whole Stack would
          // never see the elements underneath when painting is picked.
          return Stack(fit: StackFit.expand, children: [
            RepaintBoundary(key: _content, child: widget.child),
            Positioned.fill(
                child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTapUp: (d) => _ask(context, d.globalPosition))),
          ]);
        });
  }

  Future<void> _ask(BuildContext context, Offset global) async {
    final choice = await showModalBottomSheet<String>(
        context: context,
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
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'paint':
        final elements = studioElementsAt(_content, global);
        if (!mounted) return;
        if (elements.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Здесь нет подписей для окраски. Используйте «Нажать кнопку».')));
          return;
        }
        final element = await pickStudioElement(context, elements,
            labelMode: false);
        if (element == null || !mounted) return;
        await showStudioEditor(context, widget.ctrl, element, labelMode: false);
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

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'controller.dart';
import 'companion/behavior.dart';
import 'companion/board.dart';
import '../../core/models/frog_presence.dart';
import 'companion/events.dart';

/// Nested pages explicitly opt in; WebViews, native pickers, dialogs and Studio
/// sheets have no name on this allowlist and never get an overlay.
class FrogRoutes extends NavigatorObserver {
  Route<dynamic>? top;
  VoidCallback? changed;
  void Function(String)? action;
  VoidCallback? afterLesson;
  int _revision = 0;
  static const lesson = '/frog/lesson', olympiads = '/frog/olympiads';
  static const calendar = '/frog/calendar', reader = '/frog/reader';
  static const mark = '/frog/mark';
  static const _tabPrefix = '/frog/tab/';
  static String tabRoute(String tab) => '$_tabPrefix$tab';
  static const _tabNames = {'schedule', 'homeworks', 'marks', 'events',
    'school', 'profile', 'reader'};
  static bool _isTab(String? name) => name != null &&
      name.startsWith(_tabPrefix) &&
      _tabNames.contains(name.substring(_tabPrefix.length));
  int _departing = 0;
  FrogSurface? get companionSurface => _departing > 0
      ? null
      : top == null || (top!.isFirst && top!.settings.name == '/')
          ? FrogSurface.diary
          : _isTab(top!.settings.name)
              ? FrogSurface.diary
              : switch (top!.settings.name) {
              calendar => FrogSurface.calendar,
              reader => FrogSurface.reader,
              '/local-reader/library' => FrogSurface.reader,
              mark when top!.settings.arguments == FrogPlace.grades ||
                  top!.settings.arguments == FrogPlace.schedule
                => FrogSurface.mark,
              _ => null
            };
  bool get allowed =>
      top == null ||
      (top!.isFirst && top!.settings.name == '/') ||
      [lesson, olympiads].contains(top!.settings.name);
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _revision++;
    top = topRoute;
    changed?.call();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // The underlying route is current as soon as pop begins, but the outgoing
    // dialog/page can still be visibly on top throughout its reverse animation.
    if (route is TransitionRoute<dynamic>) {
      _departing++;
      changed?.call();
      route.completed.whenComplete(() {
        _departing--;
        changed?.call();
        // Only a completed return from this real card to its own root can react.
        if (route.settings.name == lesson &&
            identical(top, previousRoute) &&
            previousRoute?.settings.name == '/' &&
            companionSurface == FrogSurface.diary) {
          final generation = _revision;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (generation == _revision &&
                identical(top, previousRoute) &&
                companionSurface == FrogSurface.diary) afterLesson?.call();
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        }
      });
    }
    final event = switch (route.settings.name) {
      lesson => 'lesson.back',
      olympiads => 'olympiads.back',
      _ => null
    };
    if (event != null) action?.call(event);
  }

  bool allows(String? target) {
    if (!allowed) return false;
    return switch (top?.settings.name) {
      lesson => target == 'lesson.details',
      olympiads => target == 'olympiads.filters',
      _ => true
    };
  }
}

class FrogScope extends InheritedWidget {
  const FrogScope(
      {super.key,
      required this.guide,
      required this.targets,
      this.director,
      this.board,
      this.lifeOptions = const FrogLifeOptions(),
      this.ambientSurface,
      this.canSpeak,
      this.ambientScaler,
      required super.child});
  final FrogController guide;
  final FrogRegistry targets;
  final FrogDirector? director;
  final FrogBoard? board;
  final FrogLifeOptions lifeOptions;
  final TextScaler? ambientScaler;
  final FrogSurface? ambientSurface;
  final bool Function(FrogSurface)? canSpeak;
  static FrogScope? maybeOf(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<FrogScope>();
  static FrogController? read(BuildContext c) =>
      c.getInheritedWidgetOfExactType<FrogScope>()?.guide;

  /// Called from the original action, not a second hit region or pointer listener.
  static void act(BuildContext c, String id) {
    final s = c.getInheritedWidgetOfExactType<FrogScope>();
    if (s?.targets.acceptsActions != true) return;
    s!.guide.action(id);
    if (id == 'calculator.open' &&
        !s.guide.busy &&
        s.canSpeak?.call(FrogSurface.diary) == true) {
      s.board?.interaction(FrogPlace.grades, FrogCue.calculatorOpened);
    }
  }

  /// Typed edges from real UI handlers, not global taps or recorded data.
  static void react(BuildContext c, FrogPlace place, FrogCue cue) {
    final s = c.getInheritedWidgetOfExactType<FrogScope>();
    if (s == null || s.guide.busy ||
        c.getInheritedWidgetOfExactType<FrogArea>()?.visible == false ||
        ModalRoute.isCurrentOf(c) == false ||
        s.canSpeak?.call(place==FrogPlace.reader?s.ambientSurface??FrogSurface.reader:FrogSurface.diary) != true) return;
    s.board?.interaction(place, cue);
  }

  @override
  bool updateShouldNotify(FrogScope old) =>
      guide != old.guide ||
      targets != old.targets ||
      director != old.director ||
      board != old.board ||
      lifeOptions != old.lifeOptions ||
      ambientSurface != old.ambientSurface ||
      ambientScaler != old.ambientScaler;
}

class FrogArea extends InheritedWidget {
  const FrogArea({super.key, required this.visible, this.tabPulse = 0,
    required super.child});
  final bool visible;
  final int tabPulse;
  @override
  bool updateShouldNotify(FrogArea old) =>
      visible != old.visible || tabPulse != old.tabPulse;
}

class FrogTarget extends StatefulWidget {
  const FrogTarget(this.id, {super.key, required this.child});
  final String id;
  final Widget child;
  @override
  State<FrogTarget> createState() => _TargetState();
}

class _TargetState extends State<FrogTarget> {
  FrogRegistry? registry;
  ModalRoute<dynamic>? route;
  bool active = true;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = FrogScope.maybeOf(context)?.targets;
    if (next != registry) {
      registry?._remove(this);
      registry = next;
      next?._add(this);
    }
    active =
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible ?? true;
    route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    registry?._remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class FrogRegistry {
  final _items = <_TargetState>{};
  bool acceptsActions = false;
  final _rails = <_FrogRailState>{};
  bool seek(String id, int attempt) {
    for (final r in _rails) {
      if (!r.mounted ||
          !r.active ||
          r.route?.isCurrent == false ||
          !id.startsWith(r.widget.prefix) ||
          !r.scroll.hasClients) continue;
      final pos = r.scroll.position;
      if (!pos.hasContentDimensions || pos.isScrollingNotifier.value)
        return false;
      final step = pos.viewportDimension * .83;
      final to = (attempt == 0 ? pos.minScrollExtent : pos.pixels + step)
          .clamp(pos.minScrollExtent, pos.maxScrollExtent)
          .toDouble();
      if ((to - pos.pixels).abs() > .5) pos.jumpTo(to);
      return true;
    }
    return false;
  }

  void _add(_TargetState s) => _items.add(s);
  void _remove(_TargetState s) => _items.remove(s);
  Rect? locate(String id, Rect safe,
      {bool reveal = false, bool reduced = false, Offset? containing}) {
    _TargetState? hidden;
    for (final s in _items) {
      if (!s.mounted ||
          !s.active ||
          s.widget.id != id ||
          s.route?.isCurrent == false) continue;
      final r = s.context.findRenderObject();
      if (r is! RenderBox || !r.attached || !r.hasSize || r.size.isEmpty)
        continue;
      Rect bounds(RenderBox b) => MatrixUtils.transformRect(
          b.getTransformTo(null), Offset.zero & b.size);
      final raw = bounds(r);
      if (!raw.isFinite || (containing != null && !raw.contains(containing)))
        continue;
      Rect visible = raw.intersect(safe);
      RenderObject? p = r.parent;
      while (p != null) {
        if (p is RenderOffstage && p.offstage) {
          visible = Rect.zero;
          break;
        }
        if (p is RenderBox && p is RenderAbstractViewport && p.hasSize)
          visible = visible.intersect(bounds(p));
        p = p.parent;
      }
      if (visible.width >= 8 && visible.height >= 8) return visible;
      hidden ??= s;
    }
    if (reveal && hidden != null) {
      Scrollable.ensureVisible(hidden.context,
          alignment: .46,
          duration:
              reduced ? Duration.zero : const Duration(milliseconds: 220));
    }
    return null;
  }
}

/// Only a bounded, user-started tour may reveal a lazy section of this list.
class FrogScrollRail extends StatefulWidget {
  const FrogScrollRail(this.prefix, {super.key, required this.builder});
  final String prefix;
  final Widget Function(ScrollController) builder;
  @override
  State<FrogScrollRail> createState() => _FrogRailState();
}

class _FrogRailState extends State<FrogScrollRail> {
  final scroll = ScrollController();
  FrogRegistry? registry;
  bool active = true;
  ModalRoute<dynamic>? route;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = FrogScope.maybeOf(context)?.targets;
    if (r != registry) {
      registry?._rails.remove(this);
      registry = r;
      r?._rails.add(this);
    }
    active =
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible ?? true;
    route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    registry?._rails.remove(this);
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(scroll);
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderBox;
import 'package:flutter/scheduler.dart';

import 'board.dart';
import 'events.dart';
import 'world.dart';

enum FrogBodyState {
  entering,
  waiting,
  watching,
  preparing,
  jumping,
  landing,
  balancing,
  falling,
  resting,
  sleeping,
  reading,
  listening,
  talking,
  reacting,
  leaving,
  returning,
  hidden
}

/// Layout-independent state machine. An intent can request a semantic action;
/// only this controller may choose a registered destination or draw the body.
class FrogBodyViewport extends StatefulWidget {
  const FrogBodyViewport(
      {super.key,
      required this.enabled,
      required this.moving,
      required this.jumps,
      required this.idle,
      required this.reading,
      required this.place,
      required this.board,
      required this.onTap,
      required this.child});
  final bool enabled, moving, jumps, idle, reading;
  final FrogPlace place;
  final FrogBoard? board;
  final VoidCallback onTap;
  final Widget child;
  @override
  State<FrogBodyViewport> createState() => FrogBodyViewportState();
}

class FrogBodyViewportState extends State<FrogBodyViewport>
    with SingleTickerProviderStateMixin {
  final _viewport = GlobalKey();
  late final FrogWorld _world = FrogWorld(_schedule);
  late final AnimationController _anim = AnimationController(vsync: this)
    ..addStatusListener(_end);
  List<FrogLanding> _lands = [];
  FrogPlatformId? _at, _from, _to;
  int _seat = 0, _nextSeat = 0, _direction = 1, _visits = 0, _serial = -1;
  bool _queued = false, _portal = false, _away = false, _active = false;
  Offset? _lastFeet, _startFeet;
  Timer? _next;
  FrogBodyState _phase = FrogBodyState.hidden;
  FrogGesture _gesture = FrogGesture.idle;
  int? _pointer;
  Offset? _down;
  FrogBodyState get phase => _phase;
  FrogPlatformId? get platform => _at;
  List<FrogLanding> get visiblePlatforms => List.unmodifiable(_lands);
  Offset? get feet => _feet();
  bool get _eligible =>
      widget.enabled &&
      widget.board?.dock?.place == widget.place &&
      widget.board?.hushed == false;
  bool get _allowsMotion =>
      widget.moving &&
      (SchedulerBinding.instance.lifecycleState == null ||
          SchedulerBinding.instance.lifecycleState ==
              AppLifecycleState.resumed);
  @override
  void initState() {
    super.initState();
    widget.board?.addListener(_schedule);
    _schedule();
  }

  @override
  void didUpdateWidget(FrogBodyViewport old) {
    super.didUpdateWidget(old);
    if (old.board != widget.board) {
      old.board?.removeListener(_schedule);
      widget.board?.addListener(_schedule);
    }
    if (!widget.enabled) _clear();
    _schedule();
  }

  @override
  void dispose() {
    widget.board?.removeListener(_schedule);
    _next?.cancel();
    _anim.dispose();
    super.dispose();
  }

  void _clear() {
    _next?.cancel();
    _next = null;
    _anim.stop();
    _active = false;
    _away = false;
    _at = _from = _to = null;
    _lastFeet = null;
    _startFeet = null;
    _lands = [];
    _phase = FrogBodyState.hidden;
    _pointer = null;
  }

  void _schedule() {
    if (!mounted || _queued) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (mounted) _measure();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  FrogLanding? _find(FrogPlatformId? id) =>
      _lands.where((x) => x.id == id).firstOrNull;
  Offset? _seatOf(FrogPlatformId? id, int side) {
    final a = _find(id);
    if (a == null || a.feet.isEmpty) return null;
    return a.feet[side % a.feet.length];
  }

  void _measure() {
    if (!_eligible) {
      final had = _active || _phase != FrogBodyState.hidden;
      _clear();
      if (had) setState(() {});
      return;
    }
    final vp = _viewport.currentContext?.findRenderObject();
    if (vp is! RenderBox || !vp.attached || !vp.hasSize) return;
    final oldFoot = _feet(), oldState = _phase;
    _lands = _world.measure(vp);
    _active = true;
    final b = widget.board!;
    if (_serial != b.performance) {
      _serial = b.performance;
      _gesture = b.gesture;
      if (_at != null &&
          !_anim.isAnimating &&
          _allowsMotion &&
          _gesture == FrogGesture.happyHop &&
          widget.jumps) {
        _start(FrogBodyState.reacting, 550);
        return;
      }
      if (_at != null &&
          !_anim.isAnimating &&
          _allowsMotion &&
          (_gesture == FrogGesture.music ||
              (_gesture == FrogGesture.read && widget.reading))) {
        _start(_idleState(), 1150);
        return;
      }
    }
    if (!_allowsMotion && _anim.isAnimating) {
      _anim.stop();
      _at = _find(_to)?.id ?? _find(_at)?.id;
      _to = _from = null;
      _phase = FrogBodyState.waiting;
    }
    if (_phase == FrogBodyState.leaving ||
        _phase == FrogBodyState.balancing ||
        _phase == FrogBodyState.falling) {
      if (oldFoot != _feet()) setState(() {});
      return;
    }
    if (b.gesture == FrogGesture.depart || !b.visible) {
      if (!_away && _at != null) {
        _startFeet = oldFoot ?? _lastFeet;
        _away = true;
        _portal = _visits.isOdd;
        _start(FrogBodyState.leaving, 1450);
      }
      return;
    }
    if (_away) {
      _away = false;
      _at = null;
      _phase = FrogBodyState.hidden;
    }
    if ((_at != null && _find(_at) == null) ||
        (_to != null && _find(_to) == null)) {
      _startFeet = oldFoot ?? _lastFeet;
      _from = _to = _at = null;
      _next?.cancel();
      if (_startFeet != null && _allowsMotion) {
        _start(FrogBodyState.balancing, 130);
        return;
      }
      _phase = FrogBodyState.hidden;
    }
    if (_at == null && _lands.isNotEmpty) {
      _at = _lands.first.id;
      _seat = 0;
      _startFeet = _seatOf(_at, _seat);
      _lastFeet = _startFeet;
      _portal = _visits.isOdd;
      if (_allowsMotion && widget.idle) {
        _start(_visits == 0 ? FrogBodyState.entering : FrogBodyState.returning,
            1300);
        return;
      }
      _phase = FrogBodyState.waiting;
      _arm();
    } else if (_lands.isEmpty && _phase != FrogBodyState.balancing) {
      _phase = FrogBodyState.hidden;
      _at = null;
      _next?.cancel();
    }
    if (_at != null && !_anim.isAnimating) {
      _phase = _idleState();
      _arm();
    }
    final newFoot = _feet();
    if (newFoot != null) _lastFeet = newFoot;
    if (oldFoot != newFoot ||
        oldState != _phase ||
        _gesture != FrogGesture.idle) setState(() {});
  }

  FrogBodyState _idleState() => switch (widget.board?.gesture) {
        FrogGesture.peek => FrogBodyState.watching,
        FrogGesture.rest =>
          _visits.isEven ? FrogBodyState.resting : FrogBodyState.sleeping,
        FrogGesture.read when widget.reading => FrogBodyState.reading,
        FrogGesture.music => FrogBodyState.listening,
        FrogGesture.happy ||
        FrogGesture.happyHop ||
        FrogGesture.sad ||
        FrogGesture.ponder ||
        FrogGesture.surprised ||
        FrogGesture.salute =>
          FrogBodyState.reacting,
        _ when widget.board?.line != null => FrogBodyState.talking,
        _ => FrogBodyState.waiting
      };
  void _arm() {
    if (_next?.isActive == true || _anim.isAnimating) return;
    if (!_allowsMotion ||
        !widget.jumps ||
        widget.reading ||
        !widget.idle ||
        _lands.length < 2 ||
        !_eligible) return;
    final ms = widget.board?.options.lively == true ? 2750 : 7200;
    _next = Timer(Duration(milliseconds: ms + (_visits % 3) * 410), () {
      _next = null;
      if (mounted && _eligible) hop();
    });
  }

  /// Deterministic production traversal (the inspector can also request one
  /// step). Never scrolls cards into view and never invents coordinates.
  bool hop() {
    if (!_eligible ||
        !_allowsMotion ||
        !widget.jumps ||
        widget.reading ||
        _anim.isAnimating ||
        _lands.length < 2) return false;
    final i = _lands.indexWhere((e) => e.id == _at);
    if (i < 0) return false;
    if (i == 0) _direction = 1;
    if (i == _lands.length - 1) _direction = -1;
    final dest = _lands[i + _direction];
    _from = _at;
    _to = dest.id;
    _nextSeat = 1 - _seat;
    _startFeet = _feet() ?? _lastFeet;
    _start(FrogBodyState.preparing, 170);
    return true;
  }

  void _start(FrogBodyState next, int ms) {
    _next?.cancel();
    _next = null;
    _phase = next;
    if (!_allowsMotion) {
      _phase = next == FrogBodyState.leaving
          ? FrogBodyState.hidden
          : FrogBodyState.waiting;
      if (mounted) setState(() {});
      return;
    }
    _anim.duration = Duration(milliseconds: ms);
    _anim.forward(from: 0);
    if (mounted) setState(() {});
  }

  void _end(AnimationStatus st) {
    if (st != AnimationStatus.completed || !mounted) return;
    switch (_phase) {
      case FrogBodyState.preparing:
        _start(FrogBodyState.jumping, 540);
        return;
      case FrogBodyState.jumping:
        _at = _to;
        _seat = _nextSeat;
        _to = _from = null;
        _visits++;
        _start(FrogBodyState.landing, 190);
        return;
      case FrogBodyState.balancing:
        _start(FrogBodyState.falling, 340);
        return;
      case FrogBodyState.falling:
        _phase = FrogBodyState.hidden;
        _schedule();
        break;
      case FrogBodyState.leaving:
        _phase = FrogBodyState.hidden;
        _at = null;
        final b = widget.board;
        final d = b?.dock;
        if (b != null && d != null) b.completed(d, _serial);
        break;
      default:
        _phase = _idleState();
        _arm();
    }
    setState(() {});
  }

  Offset? _feet() {
    final t = _anim.value;
    if (_phase == FrogBodyState.hidden) return null;
    if (_phase == FrogBodyState.balancing)
      return _startFeet?.translate(3 * math.sin(math.pi * t), 0);
    if (_phase == FrogBodyState.falling)
      return _startFeet?.translate(_direction * (7 + 24 * t), 5 + 135 * t * t);
    if (_phase == FrogBodyState.leaving)
      return _seatOf(_at, _seat) ?? _startFeet;
    if (_phase == FrogBodyState.jumping) {
      final a = _seatOf(_from, _seat) ?? _startFeet,
          b = _seatOf(_to, _nextSeat);
      if (a == null || b == null) return _lastFeet;
      final p = Offset.lerp(a, b, Curves.easeInOut.transform(t))!;
      final h = math.min(74.0, math.max(30, (a - b).distance * .25));
      return p.translate(0, -4 * h * t * (1 - t));
    }
    final seat = _seatOf(_at, _seat);
    if (_phase == FrogBodyState.reacting &&
        _gesture == FrogGesture.happyHop &&
        _anim.isAnimating)
      return seat?.translate(0, -21 * math.sin(math.pi * t));
    return seat;
  }

  bool get _tapAllowed =>
      _eligible &&
      _at != null &&
      !_anim.isAnimating &&
      _phase != FrogBodyState.hidden;
  void _pointerDown(PointerDownEvent e) {
    final f = _feet();
    if (_tapAllowed &&
        f != null &&
        FrogWorld.footprint(f).contains(e.localPosition)) {
      _pointer = e.pointer;
      _down = e.localPosition;
    }
  }

  void _pointerUp(PointerUpEvent e) {
    final f = _feet(), p = _down;
    final ok = e.pointer == _pointer &&
        p != null &&
        _tapAllowed &&
        (p - e.localPosition).distance < 6 &&
        f != null &&
        FrogWorld.footprint(f).contains(e.localPosition);
    _pointer = null;
    _down = null;
    if (ok) widget.onTap();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<
          ScrollMetricsNotification>(
      onNotification: (_) {
        if (widget.enabled) _schedule();
        return false;
      },
      child: NotificationListener<ScrollNotification>(
          onNotification: (_) {
            if (widget.enabled) _schedule();
            return false;
          },
          child: Listener(
              behavior: HitTestBehavior.deferToChild,
              onPointerDown: _pointerDown,
              onPointerUp: _pointerUp,
              onPointerCancel: (_) {
                _pointer = null;
              },
              onPointerMove: (e) {
                if (_down != null && (e.localPosition - _down!).distance > 6)
                  _pointer = null;
              },
              child: Stack(clipBehavior: Clip.hardEdge, children: [
                FrogViewportProbe(
                    key: _viewport,
                    child: FrogWorldScope(
                        world: widget.enabled ? _world : null,
                        child: widget.child)),
                if (widget.enabled && _phase != FrogBodyState.hidden)
                  Positioned.fill(
                      child: IgnorePointer(
                          child: AnimatedBuilder(
                              animation: _anim,
                              builder: (ctx, _) {
                                final f = _feet();
                                if (f == null ||
                                    !f.dx.isFinite ||
                                    !f.dy.isFinite)
                                  return const SizedBox.shrink();
                                final a = FrogBodyArt.forState(
                                    _phase,
                                    _anim.value,
                                    widget.board?.gesture ?? FrogGesture.idle,
                                    pixel: widget.board?.options.pixel ?? false,
                                    portal: _portal);
                                return Stack(
                                    clipBehavior: Clip.hardEdge,
                                    children: [
                                      Positioned(
                                          left: f.dx - a.anchor.dx,
                                          top: f.dy - a.anchor.dy,
                                          width: a.side,
                                          height: a.side,
                                          child: Image.asset(a.asset,
                                              key: const ValueKey(
                                                  'frog.world.art'),
                                              fit: BoxFit.fill,
                                              cacheWidth:
                                                  widget.board?.options.pixel ==
                                                          true
                                                      ? 44
                                                      : 176,
                                              filterQuality:
                                                  widget.board?.options.pixel ==
                                                          true
                                                      ? FilterQuality.none
                                                      : FilterQuality.low,
                                              gaplessPlayback: true,
                                              excludeFromSemantics: true)),
                                      Positioned(
                                          left: f.dx,
                                          top: f.dy,
                                          width: 1,
                                          height: 1,
                                          child: const SizedBox(
                                              key: ValueKey('frog.world.feet')))
                                    ]);
                              }))),
              ]))));
}

class FrogBodyArt {
  const FrogBodyArt(this.asset, this.side, this.anchor);
  final String asset;
  final double side;
  final Offset anchor;
  static FrogBodyArt forState(FrogBodyState s, double t, FrogGesture g,
      {required bool pixel, bool portal = false}) {
    if ([FrogBodyState.entering, FrogBodyState.returning, FrogBodyState.leaving]
        .contains(s)) {
      final back = s != FrogBodyState.leaving;
      if (!portal && !back) {
        final frame = (t * 4).floor().clamp(0, 3) + 1;
        return FrogBodyArt('assets/frog_transit/secret_door/0$frame.png', 70,
            const Offset(40.625, 51.5625));
      }
      final mode =
          portal ? (back ? 'portal_return' : 'portal_exit') : 'door_return';
      final frame = (t * 24).floor().clamp(0, 23).toString().padLeft(3, '0');
      return FrogBodyArt(
          'assets/frog_transit/$mode/$frame.png', 72, const Offset(36, 54.375));
    }
    final (pose, frame) = switch (s) {
      FrogBodyState.preparing => ('jump', 1),
      FrogBodyState.jumping => (
          'jump',
          t < .22
              ? 2
              : t < .75
                  ? 3
                  : 4
        ),
      FrogBodyState.landing => ('jump', 4),
      FrogBodyState.balancing || FrogBodyState.falling => ('surprised', 1),
      FrogBodyState.resting => ('rest', 2),
      FrogBodyState.sleeping => ('rest', 4),
      FrogBodyState.watching => ('surprised', 1),
      FrogBodyState.talking => ('happy', 1),
      FrogBodyState.reading => ('read', 1 + (t * 3).round()),
      FrogBodyState.listening => ('music', 1 + (t * 3).round()),
      FrogBodyState.reacting =>
        g == FrogGesture.happy || g == FrogGesture.happyHop
            ? ('happy', 1)
            : g == FrogGesture.sad || g == FrogGesture.ponder
                ? ('sad', 1)
                : ('surprised', 1),
      _ => ('idle', 1)
    };
    final use = 'assets/frog_life/' +
        (pixel && pose == 'idle' ? 'pixel_idle' : pose) +
        '/0' +
        frame.toString() +
        '.png';
    return FrogBodyArt(use, 49, const Offset(24.5, 42.875));
  }
}

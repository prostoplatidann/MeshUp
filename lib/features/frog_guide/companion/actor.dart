import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../sprite_player.dart';
import 'asset_catalog.dart';
import 'events.dart';

/// Fits a dedicated, bounded header pocket; never handles taps elsewhere in it.
class FrogActor extends StatefulWidget {
  const FrogActor({
    super.key,
    required this.gesture,
    required this.pixel,
    required this.reduceMotion,
    required this.performance,
    required this.onTap,
  });

  final FrogGesture gesture;
  final bool pixel, reduceMotion;
  final int performance;
  final VoidCallback onTap;

  @override
  State<FrogActor> createState() => _FrogActorState();
}

class _FrogActorState extends State<FrogActor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _jump = AnimationController(vsync: this)
    ..addListener(_paint)
    ..addStatusListener(_jumpStatus);
  AssetBundle? _bundle;
  FrogAssetCatalog? _catalog;
  FrogArtAnimation? _animation;
  Timer? _step;
  int _frame = 0, _cycles = 0, _generation = 0;
  bool _enabled = false, _right = false, _moving = false, _broken = false;
  bool _focused = false;
  String _pose = 'idle';
  String? _precachePath;

  bool get _hop =>
      widget.gesture == FrogGesture.hop ||
      widget.gesture == FrogGesture.happyHop;

  String get _requested => switch (widget.gesture) {
        FrogGesture.hop || FrogGesture.happyHop => 'jump',
        FrogGesture.peek ||
        FrogGesture.ponder ||
        FrogGesture.surprised =>
          'surprised',
        FrogGesture.salute || FrogGesture.happy => 'happy',
        FrogGesture.sad => 'sad',
        FrogGesture.stretch || FrogGesture.rest => 'rest',
        FrogGesture.music => 'music',
        FrogGesture.read => 'read',
        FrogGesture.idle => 'idle',
      };

  String get _settled => switch (_requested) {
        'jump' => widget.gesture == FrogGesture.happyHop ? 'happy' : 'idle',
        'rest' => 'rest_hold',
        _ => _requested,
      };

  void _paint() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    final enabled = !widget.reduceMotion &&
        TickerMode.of(context) &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context);
    if (_bundle != bundle) {
      _stop();
      _bundle = bundle;
      _precachePath = null;
      _catalog = null;
      _broken = false;
      final generation = ++_generation;
      FrogAssetCatalog.load(bundle).then((catalog) {
        if (!mounted || generation != _generation) return;
        setState(() {
          _catalog = catalog;
          _restart();
        });
      });
    }
    if (_enabled != enabled) {
      _enabled = enabled;
      // A lifecycle/ accessibility change alone is not a new performance.
      _restart(play: false);
    }
  }

  @override
  void didUpdateWidget(FrogActor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion != oldWidget.reduceMotion) {
      _enabled = !widget.reduceMotion &&
          TickerMode.of(context) &&
          !MediaQuery.disableAnimationsOf(context) &&
          !MediaQuery.accessibleNavigationOf(context);
    }
    final newPerformance = widget.performance != oldWidget.performance ||
        widget.gesture != oldWidget.gesture ||
        widget.pixel != oldWidget.pixel;
    if (newPerformance || widget.reduceMotion != oldWidget.reduceMotion) {
      _broken = false;
      _restart(play: newPerformance);
    }
  }

  void _stop() {
    _step?.cancel();
    _step = null;
    _jump.stop();
    _moving = false;
  }

  void _choose(String pose) {
    _pose = pose;
    _animation = _catalog?.animation(pose, pixel: widget.pixel);
    _frame = 0;
  }

  void _restart({bool play = true}) {
    _stop();
    _cycles = 0;
    _choose(_enabled && play ? _requested : _settled);
    if (!_enabled || !play || _broken || _animation == null) return;
    if (_hop && !widget.pixel && _animation!.frames.length == 4) {
      _jump.duration = _animation!.duration;
      _moving = true;
      _jump.forward(from: 0);
    } else {
      _schedule();
    }
  }

  void _jumpStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_moving || !mounted) return;
    setState(() {
      _right = !_right;
      _moving = false;
      _choose(_settled);
    });
  }

  // At most two loops per actual performance. No repeating timer, no idle
  // ticker. A new performance can restart the sequence; rebuilds cannot.
  void _schedule() {
    final animation = _animation;
    if (!_enabled ||
        _broken ||
        animation == null ||
        animation.frames.length < 2) return;
    _step = Timer(animation.frames[_frame].duration, () {
      _step = null;
      if (!mounted || !_enabled || _broken) return;
      setState(() {
        if (_frame + 1 < animation.frames.length) {
          _frame++;
        } else if (animation.loop && ++_cycles < 2) {
          _frame = 0;
        } else {
          // Music/reading have finite cycles; then keep their first pose quiet.
          if (_pose == 'rest' && !widget.pixel)
            _choose('rest_hold');
          else if (animation.loop) _frame = 0;
          return;
        }
        _schedule();
      });
    });
  }

  void _assetFailed() {
    if (_broken) return;
    final bundle = _bundle;
    final serial = widget.performance;
    final pixel = widget.pixel;
    final gesture = widget.gesture;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          bundle != _bundle ||
          serial != widget.performance ||
          pixel != widget.pixel ||
          gesture != widget.gesture ||
          _broken) return;
      setState(() {
        _broken = true;
        _stop();
      });
    });
  }

  @override
  void dispose() {
    _generation++;
    _step?.cancel();
    _jump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (!c.maxWidth.isFinite ||
            !c.maxHeight.isFinite ||
            c.maxWidth < 20 ||
            c.maxHeight < 20) return const SizedBox.shrink();
        final w = c.maxWidth, h = c.maxHeight;
        // A single common source scale keeps the foot anchor stable across all
        // poses, even when individual alpha bounding boxes change dimensions.
        final arc = math.min(8.0, h * .15);
        final scale = math.min((h - arc - 2) / 462, (w - 4) / 516);
        final inset = 258 * scale + 2;
        final left = inset;
        final right = math.max(left, w - inset);
        var x = _right ? right : left;
        var y = h - 1;
        var index = _frame;
        final animation = _animation;
        if (_moving && animation != null) {
          final ms = _jump.value * animation.duration.inMilliseconds;
          final t = ((ms -
                      animation.frames[0].duration.inMilliseconds -
                      animation.frames[1].duration.inMilliseconds) /
                  animation.frames[2].duration.inMilliseconds)
              .clamp(0.0, 1.0);
          x += (_right ? left - right : right - left) * t;
          y -= 4 * arc * t * (1 - t);
          index = animation.indexAt(Duration(milliseconds: ms.round()));
        }
        final anchor = Offset(x, y);
        final frame =
            _broken || animation == null ? null : animation.frames[index];
        if (frame != null &&
            _enabled &&
            animation != null &&
            index + 1 < animation.frames.length) {
          final next = animation.frames[index + 1];
          if (next.path != _precachePath) {
            _precachePath = next.path;
            final bundle = _bundle!;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted &&
                  _bundle == bundle &&
                  _precachePath == next.path &&
                  _enabled &&
                  !_broken) {
                unawaited(precacheImage(next.image(bundle), context,
                    onError: (_, __) {}));
              }
            });
          }
        }
        final bounds = frame?.bounds ?? const Rect.fromLTRB(112, 160, 592, 616);
        final body = Rect.fromLTRB(
          x + (bounds.left - FrogAssetCatalog.anchor.dx) * scale,
          y + (bounds.top - FrogAssetCatalog.anchor.dy) * scale,
          x + (bounds.right - FrogAssetCatalog.anchor.dx) * scale,
          y + (bounds.bottom - FrogAssetCatalog.anchor.dy) * scale,
        );
        // The accessible zone is modestly expanded up to 44 logical px, clipped
        // to the slot. There is no gesture detector on the PNG canvas or pocket.
        final tapWidth = math.min(w, math.max(44.0, body.width));
        final tapHeight = math.min(h, math.max(44.0, body.height));
        final tap = Rect.fromLTWH(
          (body.center.dx - tapWidth / 2).clamp(0.0, w - tapWidth),
          (body.center.dy - tapHeight / 2).clamp(0.0, h - tapHeight),
          tapWidth,
          tapHeight,
        );
        final side = FrogAssetCatalog.canvas * scale;
        final imageRect = Rect.fromLTWH(
          anchor.dx - FrogAssetCatalog.anchor.dx * scale,
          anchor.dy - FrogAssetCatalog.anchor.dy * scale,
          side,
          side,
        );
        return SizedBox(
            width: w,
            height: h,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                if (frame == null)
                  Positioned.fromRect(
                      rect: body,
                      child: const FittedBox(
                        child: FrogSprite('idle', left: false, tilt: 0),
                      ))
                else
                  Positioned.fromRect(
                      rect: imageRect,
                      child: IgnorePointer(
                        child: RepaintBoundary(
                            child: Image(
                          image: frame.image(_bundle!),
                          fit: BoxFit.fill,
                          gaplessPlayback: true,
                          filterQuality: widget.pixel
                              ? FilterQuality.none
                              : FilterQuality.low,
                          excludeFromSemantics: true,
                          errorBuilder: (_, __, ___) {
                            _assetFailed();
                            return const FittedBox(
                                child:
                                    FrogSprite('idle', left: false, tilt: 0));
                          },
                        )),
                      )),
                Positioned.fromRect(
                    rect: tap,
                    child: Semantics(
                      label: 'Лягушка',
                      button: true,
                      onTap: widget.onTap,
                      child: FocusableActionDetector(
                        onShowFocusHighlight: (value) =>
                            setState(() => _focused = value),
                        shortcuts: const {
                          SingleActivator(LogicalKeyboardKey.enter):
                              ActivateIntent(),
                          SingleActivator(LogicalKeyboardKey.space):
                              ActivateIntent(),
                        },
                        actions: {
                          ActivateIntent:
                              CallbackAction<ActivateIntent>(onInvoke: (_) {
                            widget.onTap();
                            return null;
                          }),
                        },
                        child: GestureDetector(
                          key: const ValueKey('frog.actor.hit'),
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTap: widget.onTap,
                          child: DecoratedBox(
                              decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: _focused
                                ? Border.all(
                                    color:
                                        Theme.of(context).colorScheme.primary)
                                : null,
                          )),
                        ),
                      ),
                    )),
              ],
            ));
      });
}

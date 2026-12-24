import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../sprite_player.dart';
import 'asset_catalog.dart';
import 'events.dart';

enum _Movement { none, hop, roamHop, arrive, depart, breath, smile, nod }

/// Fits one explicitly reserved header pocket or body rail. The rail itself
/// never listens to pointers; only the moving body has a small hit target.
class FrogActor extends StatefulWidget {
  const FrogActor({
    super.key,
    required this.gesture,
    required this.pixel,
    required this.reduceMotion,
    required this.performance,
    required this.onTap,
    this.onLongPress,
    this.onPerformanceComplete,
    this.roaming = false,
  });

  final FrogGesture gesture;
  final bool pixel, reduceMotion, roaming;
  final int performance;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onPerformanceComplete;

  @override
  State<FrogActor> createState() => _FrogActorState();
}

class _FrogActorState extends State<FrogActor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this)
    ..addListener(_paint)
    ..addStatusListener(_motionStatus);
  AssetBundle? _bundle;
  FrogAssetCatalog? _catalog;
  FrogArtAnimation? _animation;
  Timer? _step;
  int _frame = 0, _cycles = 0, _generation = 0;
  bool _enabled = false, _active = true, _right = false, _broken = false;
  _Movement _movement = _Movement.none;
  Timer? _idleWait;
  int _idlePulse = 0, _completionToken = 0;
  static const _perches = 4;
  double _roamPosition = 0, _roamStart = 0;
  int _roamTarget = 0, _roamDirection = 1;

  int _nextPerch() {
    if (_roamPosition <= .001) _roamDirection = 1;
    if (_roamPosition >= _perches - 1.001) _roamDirection = -1;
    final next = _roamDirection > 0
        ? _roamPosition.floor() + 1
        : _roamPosition.ceil() - 1;
    return next.clamp(0, _perches - 1).toInt();
  }

  double _hopPhase(double phase) =>
      ((phase * 700 - 300) / 240).clamp(0.0, 1.0).toDouble();
  bool _transitionComplete = false;
  bool get _transition =>
      widget.gesture == FrogGesture.arrive ||
      widget.gesture == FrogGesture.depart;
  bool get _departing => widget.gesture == FrogGesture.depart;
  bool _focused = false;
  String _pose = 'idle';
  String? _precachePath;

  bool get _hop =>
      widget.gesture == FrogGesture.hop ||
      widget.gesture == FrogGesture.happyHop;

  String get _requested => switch (widget.gesture) {
        FrogGesture.hop ||
        FrogGesture.happyHop ||
        FrogGesture.arrive ||
        FrogGesture.depart =>
          'jump',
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
    _active = TickerMode.of(context);
    final enabled = !widget.reduceMotion &&
        _active &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context);
    if (_bundle != bundle) {
      _stop();
      _bundle = bundle;
      _precachePath = null;
      _catalog = null;
      _broken = false;
      final generation = ++_generation;
      if (_active && !enabled && _transition) _completeTransition();
      FrogAssetCatalog.load(bundle).then((catalog) {
        if (!mounted || generation != _generation) return;
        setState(() {
          _catalog = catalog;
          _broken = catalog == null;
          if (!_transitionComplete) {
            _restart();
          } else {
            _choose(_settled);
          }
        });
      });
    }
    if (!_active) {
      // A covered route cannot spend a pending visual completion or ticker.
      _completionToken++;
      if (_transition) _transitionComplete = true;
    }
    if (_enabled != enabled) {
      _enabled = enabled;
      // A lifecycle/ accessibility change alone is not a new performance.
      if (_catalog != null || !_enabled) _restart(play: false);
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
        widget.gesture != oldWidget.gesture;
    final newSkin = widget.pixel != oldWidget.pixel;
    final newRail = widget.roaming != oldWidget.roaming;
    if (newPerformance ||
        newSkin ||
        newRail ||
        widget.reduceMotion != oldWidget.reduceMotion) {
      _broken = false;
      if (newPerformance) {
        _completionToken++;
        _transitionComplete = false;
      }
      _restart(play: newPerformance || newSkin || newRail);
    }
  }

  void _stop() {
    _step?.cancel();
    _step = null;
    _idleWait?.cancel();
    _idleWait = null;
    if (widget.roaming &&
        (_movement == _Movement.hop || _movement == _Movement.roamHop)) {
      // If an actual event interrupts mid-hop, preserve its current rail
      // coordinate instead of teleporting to the previous perch.
      _roamPosition =
          _roamStart + (_roamTarget - _roamStart) * _hopPhase(_motion.value);
    }
    _motion.stop();
    _movement = _Movement.none;
  }

  void _choose(String pose) {
    _pose = pose;
    _animation = _catalog?.animation(pose, pixel: widget.pixel);
    _frame = 0;
  }

  void _startMovement(_Movement movement, Duration duration) {
    if (widget.roaming &&
        (movement == _Movement.hop || movement == _Movement.roamHop)) {
      _roamStart = _roamPosition;
      _roamTarget = _nextPerch();
    }
    _movement = movement;
    _motion.duration = duration;
    _motion.forward(from: 0);
  }

  /// A transition can be safely completed without a ticker, including the
  /// original-art fallback. Never deliver a stale completion to a new dock.
  void _completeTransition() {
    if (!_active || !_transition || _transitionComplete) return;
    _transitionComplete = true;
    final token = _completionToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _active && token == _completionToken && _transition) {
        widget.onPerformanceComplete?.call();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _restart({bool play = true}) {
    _stop();
    _cycles = 0;
    _idlePulse = 0;
    if (!_active && _transition) _transitionComplete = true;
    if (_transitionComplete && _transition) {
      _choose(_settled);
      return;
    }
    _choose(_enabled && play ? _requested : _settled);
    // Initial asynchronous catalog acquisition must not prematurely complete
    // a valid reveal. A reduced-motion actor is intentionally immediate.
    if (!_enabled || !play || _broken || _animation == null) {
      if (_transition && (!_enabled || _broken || _catalog != null)) {
        _completeTransition();
      }
      return;
    }
    if (_transition) {
      _startMovement(
        _departing ? _Movement.depart : _Movement.arrive,
        const Duration(milliseconds: 650),
      );
    } else if (_hop && _animation!.frames.length == 4) {
      _startMovement(_Movement.hop, const Duration(milliseconds: 700));
    } else if (widget.roaming && widget.gesture == FrogGesture.idle) {
      // The visible rail includes four safe anchor points, not a header-sized
      // hop. One actual idle episode traverses three adjacent anchors, with
      // pauses and no continuous ticker. A later policy event may restart it.
      _planIdlePulse();
    } else {
      _schedule();
      if (widget.pixel && widget.gesture != FrogGesture.idle) {
        // Missing pixel props stay pixel art; a tiny discrete bob complements
        // the original blink/pose frames without resampling the outline.
        _startMovement(_Movement.nod, const Duration(milliseconds: 320));
      } else if (!widget.pixel && _animation!.frames.length == 1) {
        // Real closed-eye smiling frame, not a fabricated eyelid. Each
        // ordinary idle performance has three short, non-periodic gestures.
        if (widget.gesture == FrogGesture.idle) {
          _planIdlePulse();
        } else {
          _startMovement(_Movement.nod, const Duration(milliseconds: 380));
        }
      }
    }
  }

  void _planIdlePulse() {
    if (!_enabled || _broken || _idlePulse >= 3 || _departing) return;
    final roamingIdle = widget.roaming && widget.gesture == FrogGesture.idle;
    final gaps = roamingIdle ? const [420, 1150, 780] : const [320, 1380, 730];
    final jitter = (widget.performance.abs() % 3) * 90;
    _idleWait = Timer(Duration(milliseconds: gaps[_idlePulse] + jitter), () {
      _idleWait = null;
      if (!mounted || !_enabled || _broken) return;
      setState(() {
        final pulse = _idlePulse++;
        if (roamingIdle) {
          _choose('jump');
          _startMovement(_Movement.roamHop, const Duration(milliseconds: 700));
          return;
        }
        _startMovement(
            switch (pulse) {
              0 => _Movement.breath,
              1 => _Movement.smile,
              _ => _Movement.nod,
            },
            Duration(milliseconds: pulse == 1 ? 340 : 480));
      });
    });
  }

  void _motionStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed ||
        _movement == _Movement.none ||
        !mounted) return;
    setState(() {
      final finished = _movement;
      _movement = _Movement.none;
      if (finished == _Movement.hop || finished == _Movement.roamHop) {
        if (widget.roaming) {
          _roamPosition = _roamTarget.toDouble();
        } else {
          _right = !_right;
        }
        _choose(_settled);
        if (finished == _Movement.roamHop) _planIdlePulse();
      } else if (finished == _Movement.arrive || finished == _Movement.depart) {
        _choose(_settled);
        _completeTransition();
      } else if (widget.gesture == FrogGesture.idle || _pose == 'rest_hold') {
        _planIdlePulse();
      }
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
          if (_pose == 'rest' && !widget.pixel) {
            _choose('rest_hold');
            _idlePulse = 2;
            _planIdlePulse();
          } else if (animation.loop) _frame = 0;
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
        _completeTransition();
      });
    });
  }

  @override
  void dispose() {
    _generation++;
    _step?.cancel();
    _idleWait?.cancel();
    _completionToken++;
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          if (!_active ||
              !c.maxWidth.isFinite ||
              !c.maxHeight.isFinite ||
              c.maxWidth < 20 ||
              c.maxHeight < 20) return const SizedBox.shrink();
          final w = c.maxWidth, h = c.maxHeight;
          // A single common source scale keeps the foot anchor stable across all
          // poses, even when individual alpha bounding boxes change dimensions.
          final normalArc = math.min(8.0, h * .15);
          final arc = widget.roaming ? math.min(13.0, h * .25) : normalArc;
          final scale = math.min((h - normalArc - 2) / 462, (w - 4) / 516);
          double boundedLift(Rect bounds) =>
              math.min(arc, math.max(0.0, h - 2 - bounds.height * scale));
          final inset = 258 * scale + 2;
          final left = inset;
          final right = math.max(left, w - inset);
          double perch(num index) =>
              left + (right - left) * index / (_perches - 1);
          var x =
              widget.roaming ? perch(_roamPosition) : (_right ? right : left);
          var y = h - 1;
          var index = _frame;
          final animation = _animation;
          var sy = 1.0, opacity = 1.0;
          final phase = _motion.value;
          final direction = widget.roaming
              ? (_roamPosition >= _perches - 1 ? -1.0 : 1.0)
              : (_right ? -1.0 : 1.0);
          FrogArtFrame? alternate;
          if ((_movement == _Movement.hop || _movement == _Movement.roamHop) &&
              animation != null) {
            // Pixel art uses the same physical path, but only its approved poses.
            final ms = phase * 700;
            final t = _hopPhase(phase);
            x += (widget.roaming
                    ? perch(_roamTarget) - perch(_roamStart)
                    : (_right ? left - right : right - left)) *
                t;
            index = widget.pixel
                ? (ms < 180
                    ? 0
                    : ms < 300
                        ? 1
                        : ms < 540
                            ? 3
                            : 0)
                : animation.indexAt(Duration(milliseconds: ms.round()));
            final lift = boundedLift(animation.frames[index].bounds);
            y -= 4 * lift * t * (1 - t);
          } else if (_movement == _Movement.arrive ||
              _movement == _Movement.depart) {
            // Reveal only inside a dedicated header pocket: enter/exit past its
            // nearest edge, rather than flying across other diary controls.
            final entering = _movement == _Movement.arrive;
            final t = entering ? phase : 1 - phase;
            final eased = Curves.easeOutCubic.transform(t);
            final outside = math.min(18.0, inset * .7);
            if (widget.roaming) {
              // Depart toward the nearest rail edge, not a random interior
              // point. Arrival begins at its new rail's nearest safe endpoint.
              final edge = _roamPosition < (_perches - 1) / 2 ? left : right;
              final edgeSign = edge == left ? -1.0 : 1.0;
              x = x * eased + (edge + edgeSign * outside) * (1 - eased);
            } else {
              x -= direction * outside * (1 - eased);
            }
            opacity = (t / .46).clamp(0.0, 1.0);
            if (animation != null) {
              index = widget.pixel
                  ? (t < .25
                      ? 0
                      : t < .66
                          ? 3
                          : 0)
                  : t < .22
                      ? 1
                      : t < .69
                          ? 2
                          : 3;
            }
            final lift = animation == null
                ? normalArc
                : boundedLift(animation.frames[index].bounds);
            y -= lift * math.sin(math.pi * t);
          } else if (_movement != _Movement.none) {
            final pulse = math.sin(math.pi * phase);
            // Keep the feet on their original anchor; only tiny squash/lean.
            // Pixel contours are not deformed. Normal contours retain canonical
            // proportions at rest and use at most 5.5% squash during a gesture.
            if (widget.pixel) {
              y -= pulse > .60 ? 1.0 : 0.0;
            } else {
              sy = 1 - (_movement == _Movement.nod ? .055 : .035) * pulse;
              x += direction * 1.4 * pulse;
              if (_movement == _Movement.smile && phase > .25 && phase < .77) {
                alternate =
                    _catalog?.animation('happy', pixel: false)?.frames.first;
              }
            }
          }
          if (_departing && _transitionComplete ||
              _transition &&
                  _enabled &&
                  _catalog == null &&
                  !_transitionComplete) {
            opacity = 0;
          }
          final anchor = Offset(x, y);
          final frame = _broken || animation == null
              ? null
              : alternate ?? animation.frames[index];
          if (frame != null && _enabled && animation != null) {
            FrogArtFrame? next;
            if (widget.gesture == FrogGesture.idle &&
                !widget.roaming &&
                !widget.pixel &&
                _idlePulse < 3 &&
                alternate == null) {
              // Warm only the next actual expression: the short smile must not
              // wait for first-time PNG decoding while it is already playing.
              next = _catalog?.animation('happy', pixel: false)?.frames.first;
            } else {
              final nextIndex = _movement == _Movement.depart
                  ? index - 1
                  : (_movement == _Movement.hop ||
                              _movement == _Movement.roamHop) &&
                          widget.pixel &&
                          index == 1
                      ? 3
                      : index + 1;
              if (nextIndex >= 0 && nextIndex < animation.frames.length) {
                next = animation.frames[nextIndex];
              }
            }
            if (next != null &&
                next.path != frame.path &&
                next.path != _precachePath) {
              final upcoming = next;
              _precachePath = upcoming.path;
              final bundle = _bundle!;
              final token = _completionToken;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted &&
                    _bundle == bundle &&
                    token == _completionToken &&
                    _precachePath == upcoming.path &&
                    _enabled &&
                    !_broken) {
                  unawaited(
                    precacheImage(
                      upcoming.image(bundle),
                      context,
                      onError: (_, __) {},
                    ),
                  );
                }
              });
            }
          }
          final bounds =
              frame?.bounds ?? const Rect.fromLTRB(112, 160, 592, 616);
          final body = Rect.fromLTRB(
            x + (bounds.left - FrogAssetCatalog.anchor.dx) * scale,
            y + (bounds.top - FrogAssetCatalog.anchor.dy) * scale * sy,
            x + (bounds.right - FrogAssetCatalog.anchor.dx) * scale,
            y + (bounds.bottom - FrogAssetCatalog.anchor.dy) * scale * sy,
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
            anchor.dy - FrogAssetCatalog.anchor.dy * scale * sy,
            side,
            side * sy,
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
                    child: Opacity(
                      key: const ValueKey('frog.actor.art'),
                      opacity: opacity,
                      child: const FittedBox(
                        child: FrogSprite('idle', left: false, tilt: 0),
                      ),
                    ),
                  )
                else
                  Positioned.fromRect(
                    rect: imageRect,
                    child: IgnorePointer(
                      child: Opacity(
                        key: const ValueKey('frog.actor.art'),
                        opacity: opacity,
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
                                child: FrogSprite('idle', left: false, tilt: 0),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!_departing &&
                    (_movement != _Movement.arrive) &&
                    opacity > 0)
                  Positioned.fromRect(
                    rect: tap,
                    child: Semantics(
                      label: 'Лягушка МЭШапа',
                      hint: widget.onLongPress == null
                          ? 'Поприветствовать'
                          : 'Поприветствовать; удержание открывает настройки',
                      button: true,
                      onTap: widget.onTap,
                      onLongPress: widget.onLongPress,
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
                          ActivateIntent: CallbackAction<ActivateIntent>(
                            onInvoke: (_) {
                              widget.onTap();
                              return null;
                            },
                          ),
                        },
                        child: GestureDetector(
                          key: const ValueKey('frog.actor.hit'),
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTap: widget.onTap,
                          onLongPress: widget.onLongPress,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: _focused
                                  ? Border.all(
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
}

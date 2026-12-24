import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'bubble.dart';
import 'companion/behavior.dart';
import 'companion/ambient_policy.dart';
import 'companion/board.dart';
import '../../core/models/frog_presence.dart';
import 'companion/events.dart';
import 'companion/local_behaviors.dart';
import 'controller.dart';
import 'motion.dart';
import 'progress_store.dart';
import 'sprite_player.dart';
import 'target.dart';

class FrogHost extends StatefulWidget {
  const FrogHost(
      {super.key,
      required this.child,
      required this.routes,
      required this.enabled,
      required this.demo,
      required this.version,
      this.guideScaler,
      this.companionEnabled = false,
      this.lifeOptions = const FrogLifeOptions(),
      this.director,
      this.ambientPolicy,
      this.mediaProbe,
      this.now});
  final Widget child;
  final bool enabled, demo;
  final String version;
  final TextScaler? guideScaler;
  final bool companionEnabled;
  final FrogLifeOptions lifeOptions;
  final FrogDirector? director;
  final FrogAmbientPolicy? ambientPolicy;
  final Future<bool?> Function()? mediaProbe;
  final Duration Function()? now;
  final FrogRoutes routes;
  @override
  State<FrogHost> createState() => _FrogHostState();
}

class _FrogHostState extends State<FrogHost> with WidgetsBindingObserver {
  late final guide =
      FrogController(FrogProgressStore(demo: widget.demo), widget.version);
  final registry = FrogRegistry();
  late final board = FrogBoard(
      ambient: widget.ambientPolicy,
      mediaProbe: widget.mediaProbe,
      now: widget.now);
  int routeRevision = 0;
  FrogDirector? localDirector;
  FrogDirector? get activeDirector => widget.director ?? localDirector;
  bool canSpeak(FrogSurface surface) =>
      mounted &&
      widget.enabled &&
      foreground &&
      !keyboardOpen &&
      widget.companionEnabled &&
      (widget.routes.companionSurface == surface ||
          (surface == FrogSurface.reader &&
              widget.routes.companionSurface == FrogSurface.diary)) &&
      !guide.busy;
  void guideChanged() {
    if (guide.busy) {
      routeRevision++;
      board.interrupt();
    }
  }

  bool foreground = true, keyboardOpen = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final open = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (open && !keyboardOpen) {
      routeRevision++;
      board.interrupt();
    }
    keyboardOpen = open;
  }

  bool get allowed => widget.enabled && foreground && widget.routes.allowed;
  @override
  void initState() {
    super.initState();
    final initial = WidgetsBinding.instance.lifecycleState;
    foreground = initial == null || initial == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    guide.addListener(guideChanged);
    bindRoutes();
  }

  void bindRoutes() {
    widget.routes.changed = routeChanged;
    widget.routes.afterLesson = () {
      final generation = routeRevision;
      void afterFrame(int left) {
        if (!mounted ||
            generation != routeRevision ||
            !canSpeak(FrogSurface.diary)) return;
        if (board.visible && board.dock?.place == FrogPlace.schedule) {
          board.interaction(FrogPlace.schedule, FrogCue.lessonOpened);
        } else if (left > 0) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => afterFrame(left - 1));
          WidgetsBinding.instance.scheduleFrame();
        }
      }

      // Wait until the public registration and the app-return animation both
      // settle; any intervening route/lifecycle/keyboard change invalidates it.
      afterFrame(18);
    };
    widget.routes.action = (event) {
      if (widget.enabled && foreground) guide.action(event);
    };
  }

  void routeChanged() {
    routeRevision++;
    board.interrupt();
    registry.acceptsActions = allowed;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(FrogHost old) {
    super.didUpdateWidget(old);
    if (old.routes != widget.routes) {
      old.routes.changed = null;
      old.routes.action = null;
      old.routes.afterLesson = null;
      bindRoutes();
    }
    if ((old.enabled && !widget.enabled) ||
        (old.companionEnabled && !widget.companionEnabled)) {
      routeRevision++;
      board.interrupt();
      if (!widget.companionEnabled) localDirector = null;
    }
    if (old.enabled && !widget.enabled) guide.pause();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final next = state == AppLifecycleState.resumed;
    if (!next) {
      routeRevision++;
      board.interrupt();
    }
    if (next && !foreground) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && foreground && widget.enabled)
          board.systemCue(FrogCue.appResume);
      });
    }
    if (next != foreground && mounted) {
      setState(() => foreground = next);
      registry.acceptsActions = allowed;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.routes.changed = null;
    widget.routes.action = null;
    widget.routes.afterLesson = null;
    activeDirector?.interrupt();
    board.dispose();
    guide.removeListener(guideChanged);
    guide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    registry.acceptsActions = allowed;
    return FrogScope(
        guide: guide,
        targets: registry,
        board: widget.enabled && widget.companionEnabled ? board : null,
        lifeOptions: widget.lifeOptions,
        director: widget.enabled && widget.companionEnabled
            ? (widget.director ?? (localDirector ??= localFrogDirector()))
            : null,
        ambientSurface: widget.enabled &&
                widget.companionEnabled &&
                foreground &&
                !keyboardOpen
            ? widget.routes.companionSurface
            : null,
        canSpeak: canSpeak,
        ambientScaler: widget.guideScaler,
        child: Stack(fit: StackFit.expand, children: [
          widget.child,
          if (allowed)
            MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: widget.guideScaler),
                child: ListenableBuilder(
                    listenable: guide,
                    builder: (c, _) => guide.busy &&
                            widget.routes.allows(guide.phase == FrogPhase.step
                                ? guide.step.target
                                : null)
                        ? _FrogLayer(
                            guide: guide,
                            registry: registry,
                            routes: widget.routes)
                        : const SizedBox.shrink())),
        ]));
  }
}

class _FrogLayer extends StatefulWidget {
  const _FrogLayer(
      {required this.guide, required this.registry, required this.routes});
  final FrogController guide;
  final FrogRegistry registry;
  final FrogRoutes routes;
  @override
  State<_FrogLayer> createState() => _LayerState();
}

class _LayerState extends State<_FrogLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController anim =
      AnimationController(vsync: this, duration: FrogMotion.duration)
        ..addStatusListener(ended);
  Timer? missing, reaction, blink, seek;
  int attempts = 0;
  bool framePending = false,
      ready = false,
      warming = false,
      reduced = false,
      recipientLeft = false,
      hasFoot = false,
      revealed = false;
  String stamp = '', rest = 'idle';
  Offset start = Offset.zero, end = Offset.zero;
  Rect? target;
  GuideLayout? place;
  Rect safe = Rect.zero;
  FrogController get guide => widget.guide;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (!warming) {
      warming = true;
      FrogSprite.warm(context).then((_) {
        if (mounted) {
          setState(() => ready = true);
          queueFrame();
        }
      });
    }
    if (reduced) {
      anim.stop();
      anim.value = 1;
      blink?.cancel();
      reaction?.cancel();
    }
    queueFrame();
  }

  void ended(AnimationStatus s) {
    if (s != AnimationStatus.completed || !mounted) return;
    if (guide.phase == FrogPhase.farewell) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && guide.phase == FrogPhase.farewell) guide.pause();
      });
      return;
    }
    restCycle();
    setState(() {});
  }

  void restCycle() {
    reaction?.cancel();
    blink?.cancel();
    String pose() => guide.phase == FrogPhase.step ? guide.step.pose : 'idle';
    rest = pose();
    if (reduced || guide.phase == FrogPhase.farewell) return;
    if (rest == 'point_side' || rest == 'point_up') {
      rest = 'look';
      reaction = Timer(const Duration(milliseconds: 170), () {
        if (mounted) setState(() => rest = pose());
      });
    }
    if (rest == 'happy') {
      reaction = Timer(const Duration(milliseconds: 240), () {
        if (mounted) setState(() => rest = 'celebrate');
      });
    }
    void nextBlink() {
      blink = Timer(const Duration(milliseconds: 3600), () {
        if (!mounted) return;
        setState(() => rest = 'blink');
        blink = Timer(const Duration(milliseconds: 105), () {
          if (mounted) {
            setState(() => rest = pose());
            nextBlink();
          }
        });
      });
    }

    nextBlink();
  }

  void queueFrame() {
    if (framePending || !mounted) return;
    framePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      framePending = false;
      if (!mounted) return;
      measure();
      queueFrame(); // Passive: does not request another frame or keep the engine awake.
    });
  }

  void measure() {
    final g = guide;
    if (safe.isEmpty || !ready || !g.busy) return;
    final id = g.phase == FrogPhase.step ? g.step.target : null;
    final key = '${g.phase.name}/${g.tour.id}/${g.index}';
    final changed = stamp != key;
    if (changed) {
      missing?.cancel();
      missing = null;
      seek?.cancel();
      seek = null;
      attempts = 0;
      revealed = false;
      reaction?.cancel();
      blink?.cancel();
    }
    // The real UI may already be expanded before the mini-tour starts.
    final actual = g.phase == FrogPhase.step
        ? switch (g.step.event) {
            'calculator.open' => 'marks.virtual',
            'settings.appearanceGroup' => 'settings.palette',
            'settings.updatesGroup' => 'settings.updateLink',
            _ => null
          }
        : null;
    if (actual != null && widget.registry.locate(actual, safe) != null) {
      g.action(g.step.event!);
      return;
    }
    final r = id == null
        ? null
        : widget.registry.locate(id, safe, reveal: !revealed, reduced: reduced);
    if (id != null &&
        r == null &&
        MediaQuery.of(context).viewInsets.bottom > 0) {
      missing?.cancel();
      missing = null;
      seek?.cancel();
      seek = null;
      if (place != null || target != null)
        setState(() {
          place = null;
          target = null;
        });
      return;
    }
    if (id != null && r == null) {
      if (changed || target != null || place != null)
        setState(() {
          stamp = key;
          target = null;
          place = null;
        });
      revealed = true;
      seek ??= Timer.periodic(const Duration(milliseconds: 230), (t) {
        if (!mounted ||
            stamp != key ||
            attempts >= 5 ||
            !widget.registry.acceptsActions) {
          t.cancel();
          return;
        }
        if (widget.registry.locate(id, safe, reveal: true, reduced: reduced) ==
            null) {
          widget.registry.seek(id, attempts++);
        } else {
          t.cancel();
        }
      });
      missing ??= Timer(const Duration(milliseconds: 1450), () {
        if (mounted &&
            stamp == key &&
            widget.routes.allows(id) &&
            widget.registry.acceptsActions &&
            guide.phase == FrogPhase.step) {
          if (widget.registry.locate(id, safe) != null) {
            missing = null;
            setState(() {});
            return;
          }
          guide.advance();
        }
      });
      return;
    }
    missing?.cancel();
    missing = null;
    seek?.cancel();
    seek = null;
    final avoid = id == 'schedule.lesson' && r != null
        ? widget.registry.locate('schedule.card', safe, containing: r.center)
        : null;
    final position = (avoid == null ? null : GuideLayout.place(safe, avoid)) ??
        GuideLayout.place(safe, r);
    if (position == null) {
      if (place != null) setState(() => place = null);
      return;
    }
    if (!changed && target == r && place?.bubble == position.bubble) return;
    final old = hasFoot
        ? FrogMotion.at(start, end, anim.value).foot
        : Offset(safe.left + 16, safe.bottom - 6);
    final dest = g.phase == FrogPhase.farewell
        ? Offset(safe.right + 100, safe.bottom - 10)
        : position.foot;
    final jump = changed || (dest - end).distance > 44;
    setState(() {
      target = r;
      place = position;
      stamp = key;
      if (jump) {
        start = old;
        end = dest;
        hasFoot = true;
        recipientLeft = end.dx < start.dx;
      } else {
        end = dest;
        if (!anim.isAnimating) start = end;
      }
    });
    if (!jump) return;
    if (reduced) {
      anim.stop();
      anim.value = 1;
      restCycle();
      if (g.phase == FrogPhase.farewell) g.pause();
    } else {
      anim.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(_FrogLayer old) {
    super.didUpdateWidget(old);
    queueFrame();
  }

  @override
  void dispose() {
    seek?.cancel();
    missing?.cancel();
    reaction?.cancel();
    blink?.cancel();
    anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context),
        p = mq.viewPadding,
        inset = mq.viewInsets;
    safe = Rect.fromLTRB(
        math.max(p.left, inset.left) + 8,
        math.max(p.top, inset.top) + 8,
        mq.size.width - math.max(p.right, inset.right) - 8,
        mq.size.height - math.max(p.bottom, inset.bottom) - 8);
    queueFrame();
    final l = place, g = guide;
    final current = '${g.phase.name}/${g.tour.id}/${g.index}';
    if (l == null || !ready || safe.width < 96 || safe.height < 74)
      return const SizedBox.shrink();
    return Stack(fit: StackFit.expand, children: [
      if (target != null && stamp == current)
        Positioned.fromRect(
            rect: target!.inflate(2),
            child: IgnorePointer(
                child: ExcludeSemantics(
                    child: DecoratedBox(
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                                width: 2,
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: .68))))))),
      AnimatedBuilder(
          animation: anim,
          builder: (context, _) {
            final m = FrogMotion.at(start, end, anim.value),
                flying = anim.isAnimating;
            final farewell = g.phase == FrogPhase.farewell;
            final pose = farewell
                ? 'goodbye'
                : flying
                    ? m.pose
                    : rest;
            final hop = !flying && !reduced && pose == 'celebrate' ? 5.0 : 0.0;
            final foot = m.foot; // Common source pivot (192,310) on 384×384.
            return Stack(fit: StackFit.expand, children: [
              Positioned(
                  left: foot.dx - 38,
                  top: foot.dy - 76 * 310 / 384 - hop,
                  child: Opacity(
                      opacity: farewell
                          ? (1 - ((anim.value - .52) / .48).clamp(0, 1))
                              .toDouble()
                          : 1,
                      child: FrogSprite(pose,
                          left: flying ? recipientLeft : !l.right,
                          tilt: flying ? m.tilt : 0))),
              if (!flying && !farewell && stamp == current)
                Positioned.fromRect(
                    rect: l.bubble,
                    child: FrogBubble(
                      text: switch (g.phase) {
                        FrogPhase.offer => g.offerText,
                        FrogPhase.notes => g.notes,
                        _ => g.step.text
                      },
                      tailOffset: l.foot.dx - l.bubble.left,
                      tailTop: l.below,
                      actions: switch (g.phase) {
                        FrogPhase.offer => [
                            (label: 'Показать', press: g.accept),
                            (label: 'Не сейчас', press: g.decline)
                          ],
                        FrogPhase.notes => [(label: 'Закрыть', press: g.pause)],
                        _ => [
                            (
                              label: g.index == g.tour.steps.length - 1
                                  ? 'Готово'
                                  : g.step.event == null
                                      ? 'Далее'
                                      : 'Пропустить шаг',
                              press: g.advance
                            ),
                            if (g.index != g.tour.steps.length - 1)
                              (label: 'Пропустить всё', press: g.decline)
                          ]
                      },
                    )),
            ]);
          })
    ]);
  }
}

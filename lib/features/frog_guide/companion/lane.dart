import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../state/app_controller.dart';
import '../target.dart';
import 'preferences.dart';
import 'actor.dart';
import 'board.dart';
import 'diary_signals.dart';
import 'events.dart';
import 'scene.dart';

FrogSurface _surface(FrogPlace place) => switch (place) {
      FrogPlace.calendar => FrogSurface.calendar,
      FrogPlace.reader => FrogSurface.reader,
      _ => FrogSurface.diary
    };

/// A passive, clear patch inside an existing toolbar, never a second pet. The
/// shell owns the only rendered actor. Transparent space remains pass-through.
class FrogMomentLane extends StatefulWidget {
  const FrogMomentLane(
      {super.key,
      required this.ctrl,
      required this.place,
      this.calendarDate,
      this.calendarLoading = false,
      this.calendarError = false,
      this.chapterTick = 0});
  final AppController ctrl;
  final FrogPlace place;
  final DateTime? calendarDate;
  final bool calendarLoading, calendarError;
  final int chapterTick;
  @override
  State<FrogMomentLane> createState() => _PerchState();
}

class _PerchState extends State<FrogMomentLane> {
  late FrogDock site;
  FrogBoard? lastBoard;
  bool active = false;
  int revision = 0;
  bool get allowedNow {
    if (!mounted || !active) return false;
    final s = context.getInheritedWidgetOfExactType<FrogScope>();
    return ModalRoute.of(context)?.isCurrent != false &&
        context.getInheritedWidgetOfExactType<FrogArea>()?.visible != false &&
        s?.guide.busy == false &&
        s?.canSpeak?.call(_surface(widget.place)) == true;
  }

  FrogDock _newSite() => FrogDock(widget.place, () => allowedNow, () {
        final board = lastBoard;
        if (allowedNow &&
            board != null &&
            board.dock == site &&
            board.visible) {
          unawaited(showFrogPreferences(context, widget.ctrl));
        }
      });
  @override
  void initState() {
    super.initState();
    site = _newSite();
  }

  @override
  void didUpdateWidget(FrogMomentLane old) {
    super.didUpdateWidget(old);
    if (old.place != widget.place) {
      lastBoard?.detach(site);
      site = _newSite();
      revision++;
    }
  }

  @override
  void dispose() {
    active = false;
    revision++;
    lastBoard?.detach(site);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = FrogScope.maybeOf(context);
    final board = scope?.board, dir = scope?.director;
    if (lastBoard != board) {
      lastBoard?.detach(site);
      lastBoard = board;
    }
    final area =
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible ?? true;
    final mq = MediaQuery.of(context), surface = _surface(widget.place);
    final scaler = scope?.ambientScaler ?? mq.textScaler;
    final current = ModalRoute.isCurrentOf(context) != false;
    bool base() =>
        scope != null &&
        dir != null &&
        board != null &&
        area &&
        current &&
        scope.ambientSurface == surface &&
        mq.viewInsets.bottom == 0 &&
        mq.size.height >= 330 &&
        mq.size.width >= 290 &&
        scaler.scale(12) <= 28;
    if (!base()) {
      active = false;
      revision++;
      board?.detach(site);
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
        listenable: scope!.guide,
        builder: (context, _) {
          active = !scope.guide.busy && scope.canSpeak?.call(surface) == true;
          if (!active) {
            revision++;
            board!.detach(site);
            return const SizedBox.shrink();
          }
          final prefs = scope.lifeOptions;
          final obs = prefs.quiet || !board!.acceptsObservations
              ? null
              : widget.place == FrogPlace.reader
                  ? FrogObservation.reader(widget.chapterTick > 0
                      ? FrogCue.chapterCompleted
                      : FrogCue.readerOpened)
                  : readFrogObservation(widget.ctrl, widget.place,
                      gradeReactions: prefs.gradeReactions,
                      calendarDate: widget.calendarDate,
                      calendarLoading: widget.calendarLoading,
                      calendarError: widget.calendarError);
          return LayoutBuilder(builder: (context, box) {
            final h =
                math.min(50.0, box.maxHeight.isFinite ? box.maxHeight : 50.0);
            final wanted = mq.size.width < 350
                ? 58.0
                : mq.size.width < 410
                    ? 72.0
                    : 96.0;
            final width =
                math.min(wanted, box.maxWidth.isFinite ? box.maxWidth : wanted);
            if (h < 34 || width < 48) {
              active = false;
              revision++;
              board!.detach(site);
              return const SizedBox.shrink();
            }
            final id = ++revision, sz = Size(width, h);
            final changed = site.size != sz;
            site.size = sz;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && id == revision && allowedNow) {
                board!.engage(site, dir!, obs, prefs, mq.accessibleNavigation,
                    landscape: mq.orientation == Orientation.landscape,
                    pulse: widget.place == FrogPlace.reader
                        ? widget.chapterTick
                        : 0);
                if (changed) board.geometryChanged();
              }
            });
            return CompositedTransformTarget(
                link: site.link,
                child: SizedBox(
                    key: ValueKey('frog.perch.${widget.place.name}'),
                    width: width,
                    height: h));
          });
        });
  }
}

/// Singular shell painter. The follower's parent covers the screen but has no
/// gesture recognizer; only the actor's small visible body is a hit target.
class FrogStage extends StatelessWidget {
  const FrogStage({super.key, required this.board});
  final FrogBoard board;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: board,
      builder: (ctx, _) {
        final d = board.dock, serial = board.performance;
        if (d == null || !board.visible) return const SizedBox.shrink();
        return Stack(fit: StackFit.expand, children: [
          Positioned(
              left: 0,
              top: 0,
              child: CompositedTransformFollower(
                  link: d.link,
                  showWhenUnlinked: false,
                  child: SizedBox.fromSize(
                      size: d.size,
                      child: FrogActor(
                          key: ObjectKey(d),
                          gesture: board.gesture,
                          pixel: board.options.pixel,
                          reduceMotion: board.options.reduceMotion ||
                              board.options.quiet ||
                              MediaQuery.disableAnimationsOf(ctx) ||
                              MediaQuery.accessibleNavigationOf(ctx),
                          performance: serial,
                          onPerformanceComplete: () =>
                              board.completed(d, serial),
                          onTap: () => board.greet(d),
                          onLongPress: d.openSettings)))),
        ]);
      });
}

class FrogCaption extends StatelessWidget {
  const FrogCaption({super.key, required this.place});
  final FrogPlace place;
  @override
  Widget build(BuildContext context) {
    final sc = FrogScope.maybeOf(context), board = sc?.board;
    if (board == null ||
        sc?.ambientSurface != _surface(place) ||
        ModalRoute.isCurrentOf(context) == false ||
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible ==
            false) return const SizedBox.shrink();
    return ListenableBuilder(
        listenable: board,
        builder: (context, _) {
          final line = board.line;
          if (line == null ||
              !board.visible ||
              board.dock?.place != place ||
              !board.options.speech) return const SizedBox.shrink();
          return FrogScene(
              line: line,
              close: board.hideForTenMinutes,
              capability: board.invitation,
              invoke: board.invokeInvitation);
        });
  }
}

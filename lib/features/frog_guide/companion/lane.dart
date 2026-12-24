import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../state/app_controller.dart';
import '../target.dart';
import 'actor.dart';
import 'board.dart';
import 'diary_signals.dart';
import 'events.dart';
import 'preferences.dart';
import 'scene.dart';

FrogSurface _surface(FrogPlace place) => switch (place) {
      FrogPlace.calendar => FrogSurface.calendar,
      FrogPlace.reader => FrogSurface.reader,
      _ => FrogSurface.diary
    };

/// Explicit marker for the reader when it is a visible tab on the diary root.
class FrogReaderSurface extends InheritedWidget {
  const FrogReaderSurface({super.key, required super.child});
  @override
  bool updateShouldNotify(FrogReaderSurface oldWidget) => false;
}

class _RailRegion extends InheritedWidget {
  const _RailRegion({required this.ownsDock, required super.child});
  final bool ownsDock;
  @override
  bool updateShouldNotify(_RailRegion oldWidget) =>
      ownsDock != oldWidget.ownsDock;
}

/// The reader tab is a real foreground diary destination, not a separate
/// overlay. A hidden IndexedStack child or a covered route never qualifies.
FrogSurface? _effectiveSurface(FrogScope? scope, FrogSurface requested,
    FrogArea? area, bool readerMarker) {
  if (scope == null || area?.visible == false) return null;
  if (scope.ambientSurface == requested) return requested;
  if (requested == FrogSurface.reader &&
      scope.ambientSurface == FrogSurface.diary &&
      area?.visible == true &&
      readerMarker) return FrogSurface.diary;
  return null;
}

bool _common(BuildContext context, FrogScope? scope, FrogArea? area,
    FrogSurface requested, bool readerMarker) {
  final effective = _effectiveSurface(scope, requested, area, readerMarker);
  final mq = MediaQuery.of(context);
  final scaler = scope?.ambientScaler ?? mq.textScaler;
  return scope?.board != null &&
      scope?.director != null &&
      effective != null &&
      ModalRoute.isCurrentOf(context) != false &&
      mq.viewInsets.bottom == 0 &&
      mq.size.height >= 330 &&
      mq.size.width >= 290 &&
      scaler.scale(12) <= 28 &&
      (requested != FrogSurface.mark || scope!.lifeOptions.gradeReactions);
}

bool _canSpeak(
    FrogScope scope, FrogSurface requested, FrogArea? area, bool readerMarker) {
  final effective = _effectiveSurface(scope, requested, area, readerMarker);
  return effective != null &&
      !scope.guide.busy &&
      scope.canSpeak?.call(effective) == true;
}

bool _motion(BuildContext context, FrogScope scope, FrogPlace place) {
  final mq = MediaQuery.of(context);
  final prefs = scope.lifeOptions;
  return prefs.movementAllowed(place.name) &&
      !prefs.quiet &&
      !prefs.reduceMotion &&
      !mq.disableAnimations &&
      !mq.accessibleNavigation;
}

/// A narrow, explicitly reserved edge of the real tab/body. This is not a
/// floating overlay, scroll listener, second actor, or an input surface.
/// Contents keep their own layout and scrolling; the rail is its sibling.
/// The singular shell follower remains attached to only this approved dock.
class FrogRoamingBody extends StatelessWidget {
  const FrogRoamingBody({
    super.key,
    required this.ctrl,
    required this.place,
    required this.child,
    this.surface,
    this.atTop = false,
    this.staticFallback = false,
    this.ownCaption = false,
    this.calendarDate,
    this.calendarLoading = false,
    this.calendarError = false,
    this.chapterTick = 0,
    this.reading = false,
    this.uiCue,
    this.uiPulse = 0,
  });

  final AppController ctrl;
  final FrogPlace place;
  final Widget child;
  final FrogSurface? surface;
  final bool atTop, staticFallback, ownCaption;
  final DateTime? calendarDate;
  final bool calendarLoading, calendarError, reading;
  final int chapterTick, uiPulse;
  final FrogCue? uiCue;

  static const railHeight = 48.0;

  static final _idle = Listenable.merge(const []);

  @override
  Widget build(BuildContext context) {
    final scope = FrogScope.maybeOf(context);
    final area = context.dependOnInheritedWidgetOfExactType<FrogArea>();
    final readerMarker =
        context.dependOnInheritedWidgetOfExactType<FrogReaderSurface>() != null;
    final requested = surface ?? _surface(place);
    return ListenableBuilder(
      listenable: scope?.guide ?? _idle,
      builder: (context, _) => LayoutBuilder(builder: (context, box) {
        // Keep the task's child in the same element slot when rail visibility,
        // preferences, keyboard, dialogs or guide state changes. This preserves
        // text fields, scroll controllers and tab-local widget state.
        if (!box.hasBoundedHeight || !box.hasBoundedWidth) {
          return _RailRegion(ownsDock: false, child: child);
        }
        final usable = box.maxWidth >= 220 &&
            box.maxHeight >= 170 &&
            _common(context, scope, area, requested, readerMarker) &&
            _canSpeak(scope!, requested, area, readerMarker);
        final movementAllowed =
            scope?.lifeOptions.movementAllowed(place.name) == true;
        final speechAllowed =
            scope?.lifeOptions.speechAllowed(place.name) == true;
        final moving = usable && _motion(context, scope, place);
        final ownsDock = usable &&
            (movementAllowed || speechAllowed) &&
            (moving || staticFallback);
        Widget rail = const SizedBox.shrink();
        Widget caption = const SizedBox.shrink();
        if (ownsDock) {
          final lane = FrogMomentLane(
            ctrl: ctrl,
            place: place,
            surface: surface,
            roaming: moving,
            calendarDate: calendarDate,
            calendarLoading: calendarLoading,
            calendarError: calendarError,
            chapterTick: chapterTick,
            reading: reading,
            uiCue: uiCue,
            uiPulse: uiPulse,
          );
          // SafeArea includes only the rail's own device edge, never insets
          // across existing scroll content or action rows.
          rail = ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: SafeArea(
              top: atTop,
              bottom: !atTop,
              child: SizedBox(
                key: ValueKey('frog.rail.${place.name}'),
                height: railHeight,
                width: double.infinity,
                child: moving
                    ? lane
                    : Align(alignment: Alignment.centerRight, child: lane),
              ),
            ),
          );
          if (ownCaption) caption = FrogCaption(place: place, surface: surface);
        }
        return _RailRegion(
          ownsDock: ownsDock,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              atTop ? rail : const SizedBox.shrink(),
              atTop ? caption : const SizedBox.shrink(),
              Expanded(child: child),
              atTop ? const SizedBox.shrink() : caption,
              atTop ? const SizedBox.shrink() : rail,
            ],
          ),
        );
      }),
    );
  }
}

/// One passive dock inside a header or body rail. The original toolbar remains
/// a stationary/reduced fallback only when a real enclosing rail owns no dock.
class FrogMomentLane extends StatefulWidget {
  const FrogMomentLane({
    super.key,
    required this.ctrl,
    required this.place,
    this.surface,
    this.preferBody = false,
    this.roaming = false,
    this.calendarDate,
    this.calendarLoading = false,
    this.calendarError = false,
    this.chapterTick = 0,
    this.reading = false,
    this.uiCue,
    this.uiPulse = 0,
  });
  final AppController ctrl;
  final FrogPlace place;
  final FrogSurface? surface;
  final DateTime? calendarDate;
  final bool calendarLoading, calendarError, reading, preferBody, roaming;
  final int chapterTick, uiPulse;
  final FrogCue? uiCue;
  @override
  State<FrogMomentLane> createState() => _PerchState();
}

class _PerchState extends State<FrogMomentLane> {
  late FrogDock site;
  FrogBoard? lastBoard;
  bool active = false;
  int revision = 0;

  FrogSurface get requested => widget.surface ?? _surface(widget.place);

  bool get allowedNow {
    if (!mounted || !active) return false;
    final s = context.getInheritedWidgetOfExactType<FrogScope>();
    final area = context.getInheritedWidgetOfExactType<FrogArea>();
    final readerMarker =
        context.getInheritedWidgetOfExactType<FrogReaderSurface>() != null;
    if (s == null ||
        ModalRoute.of(context)?.isCurrent == false ||
        MediaQuery.viewInsetsOf(context).bottom != 0 ||
        widget.preferBody &&
            context.getInheritedWidgetOfExactType<_RailRegion>()?.ownsDock ==
                true) {
      return false;
    }
    final prefs = s.lifeOptions;
    if (requested == FrogSurface.mark && !prefs.gradeReactions) return false;
    if (!prefs.movementAllowed(widget.place.name) &&
        !prefs.speechAllowed(widget.place.name)) return false;
    return _canSpeak(s, requested, area, readerMarker);
  }

  FrogDock _newSite() => FrogDock(widget.place, () => allowedNow, () {
        final board = lastBoard;
        if (allowedNow &&
            board != null &&
            board.dock == site &&
            board.visible) {
          unawaited(showFrogPreferences(context, widget.ctrl));
        }
      }, roaming: widget.roaming);

  @override
  void initState() {
    super.initState();
    site = _newSite();
  }

  @override
  void didUpdateWidget(FrogMomentLane old) {
    super.didUpdateWidget(old);
    if (old.place != widget.place ||
        old.roaming != widget.roaming ||
        old.surface != widget.surface) {
      lastBoard?.detach(site);
      site = _newSite();
      revision++;
    }
  }

  void _detach() {
    active = false;
    revision++;
    lastBoard?.detach(site);
  }

  @override
  void deactivate() {
    // During a tab/sheet tree update a newly built caption may query the
    // board before the previous lane's dispose. Revoke the old dock before
    // its State can perform any inherited-widget lookup while deactivated.
    _detach();
    super.deactivate();
  }

  @override
  void dispose() {
    _detach();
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
    final area = context.dependOnInheritedWidgetOfExactType<FrogArea>();
    final readerMarker =
        context.dependOnInheritedWidgetOfExactType<FrogReaderSurface>() != null;
    final region = context.dependOnInheritedWidgetOfExactType<_RailRegion>();
    final mq = MediaQuery.of(context);
    if (!_common(context, scope, area, requested, readerMarker) ||
        widget.preferBody && region?.ownsDock == true) {
      _detach();
      return const SizedBox.shrink();
    }
    final prefs = scope!.lifeOptions;
    final movementAllowed = prefs.movementAllowed(widget.place.name);
    final speechAllowed = prefs.speechAllowed(widget.place.name);
    if (!movementAllowed && !speechAllowed ||
        widget.roaming && !_motion(context, scope, widget.place)) {
      _detach();
      return const SizedBox.shrink();
    }

    return ListenableBuilder(
      listenable: scope.guide,
      builder: (context, _) {
        active = _canSpeak(scope, requested, area, readerMarker);
        if (!active) {
          _detach();
          return const SizedBox.shrink();
        }
        FrogObservation? observation;
        if (!prefs.quiet &&
            board!.acceptsObservations &&
            requested != FrogSurface.mark) {
          if (widget.place == FrogPlace.reader) {
            if (widget.reading || widget.chapterTick > 0) {
              observation = FrogObservation.reader(widget.chapterTick > 0
                  ? FrogCue.chapterCompleted
                  : FrogCue.readerOpened);
            }
          } else if (const {
            FrogPlace.schedule,
            FrogPlace.grades,
            FrogPlace.homework,
            FrogPlace.calendar,
          }.contains(widget.place)) {
            observation = readFrogObservation(widget.ctrl, widget.place,
                gradeReactions: prefs.gradeReactions,
                calendarDate: widget.calendarDate,
                calendarLoading: widget.calendarLoading,
                calendarError: widget.calendarError);
          }
        }
        // Explicit UI events take precedence over a fresh, coarse tab-open
        // signal; pulses never contain titles, grades, dates or document data.
        final tabPulse = area?.tabPulse ?? 0;
        final cue = widget.uiCue ?? (tabPulse > 0 ? FrogCue.tabOpened : null);
        final cuePulse = widget.uiCue == null ? tabPulse : widget.uiPulse;

        return LayoutBuilder(builder: (context, box) {
          final h = math.min(widget.roaming ? FrogRoamingBody.railHeight : 50.0,
              box.maxHeight.isFinite ? box.maxHeight : 50.0);
          final wanted = widget.roaming && box.maxWidth.isFinite
              ? box.maxWidth
              : mq.size.width < 350
                  ? 58.0
                  : mq.size.width < 410
                      ? 72.0
                      : 96.0;
          final width =
              math.min(wanted, box.maxWidth.isFinite ? box.maxWidth : wanted);
          if (h < 34 || width < (widget.roaming ? 180 : 48)) {
            _detach();
            return const SizedBox.shrink();
          }
          final id = ++revision, sz = Size(width, h);
          final changed = site.size != sz;
          site.size = sz;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && id == revision && allowedNow) {
              board!.engage(
                  site, dir!, observation, prefs, mq.accessibleNavigation,
                  landscape: mq.orientation == Orientation.landscape,
                  pulse:
                      widget.place == FrogPlace.reader ? widget.chapterTick : 0,
                  reading: widget.reading,
                  uiCue: cue,
                  uiPulse: cuePulse,
                  movementAllowed: movementAllowed,
                  speechAllowed: speechAllowed);
              if (changed) board.geometryChanged();
            }
          });
          return CompositedTransformTarget(
            link: site.link,
            child: SizedBox(
              key: ValueKey('frog.perch.${widget.place.name}'),
              width: width,
              height: h,
            ),
          );
        });
      },
    );
  }
}

/// Singular shell painter. The follower's screen-sized ancestor does not
/// register any gesture; the actor's small alpha-bounds hit target is the only
/// actionable surface, even while travelling down the reserved body rail.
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
                          roaming: d.roaming,
                          reduceMotion:
                              !board.options.movementAllowed(d.place.name) ||
                                  board.options.reduceMotion ||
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
  const FrogCaption({super.key, required this.place, this.surface});
  final FrogPlace place;
  final FrogSurface? surface;
  @override
  Widget build(BuildContext context) {
    final sc = FrogScope.maybeOf(context), board = sc?.board;
    final area = context.dependOnInheritedWidgetOfExactType<FrogArea>();
    final readerMarker =
        context.dependOnInheritedWidgetOfExactType<FrogReaderSurface>() != null;
    final requested = surface ?? _surface(place);
    if (!_common(context, sc, area, requested, readerMarker) ||
        board == null ||
        !sc!.lifeOptions.speechAllowed(place.name)) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
        listenable: board,
        builder: (context, _) {
          final line = board.line;
          if (line == null ||
              !board.visible ||
              board.dock?.place != place ||
              !board.options.speechAllowed(place.name)) {
            return const SizedBox.shrink();
          }
          return FrogScene(
              line: line,
              close: board.hideForTenMinutes,
              capability: board.invitation,
              invoke: board.invokeInvitation);
        });
  }
}

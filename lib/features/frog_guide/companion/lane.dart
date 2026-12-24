import 'dart:async';

import 'package:flutter/material.dart';

import '../../../state/app_controller.dart';
import '../../../core/models/frog_presence.dart';
import '../target.dart';
import 'body.dart';
import 'sensors.dart';
import 'conversation.dart';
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

class _WorldOwner extends InheritedWidget {
  const _WorldOwner({required this.ownsDock, required super.child});
  final bool ownsDock;
  @override
  bool updateShouldNotify(_WorldOwner oldWidget) =>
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

/// A transparent, input-passive layer over the unmodified production body.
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

  // Historical size for the standalone sprite-test canvas only. The actual
  // application does not allocate this rail or use this value for any layout.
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
        builder: (context, _) {
          final usable = !ctrl.isAppLocked &&
              ctrl.signOut == SignOutState.idle &&
              ctrl.settings.frogPresence == FrogPresence.companion &&
              _common(context, scope, area, requested, readerMarker) &&
              _canSpeak(scope!, requested, area, readerMarker) &&
              scope.lifeOptions.presenceAllowed(place.name) &&
              (scope.lifeOptions.movementAllowed(place.name) ||
                  scope.lifeOptions.speechAllowed(place.name));
          return _WorldOwner(
              ownsDock: true,
              child: FrogBodyViewport(
                  enabled: usable,
                  moving: usable && _motion(context, scope, place),
                  jumps: scope?.lifeOptions.jumpsAllowed(place.name) == true,
                  idle: scope?.lifeOptions.idleAllowed(place.name) == true,
                  board: scope?.board,
                  place: place,
                  reading: reading,
                  onTap: () {
                    if (usable) showFrogConversation(context, ctrl);
                  },
                  child: Stack(fit: StackFit.passthrough, children: [
                    if (ownCaption)
                      Column(children: [
                        // A temporary speech bubble only (zero when silent).
                        // The character always stays over the real, unaltered cards.
                        // A visible sentence must not steal taps on other controls.
                        usable
                            ? FrogCaption(place: place, surface: surface)
                            : const SizedBox.shrink(),
                        Expanded(child: child),
                      ])
                    else
                      child,
                    if (usable)
                      Positioned(
                          left: 0,
                          top: 0,
                          width: 0,
                          height: 0,
                          child: FrogMomentLane(
                              ctrl: ctrl,
                              place: place,
                              surface: surface,
                              calendarDate: calendarDate,
                              calendarLoading: calendarLoading,
                              calendarError: calendarError,
                              chapterTick: chapterTick,
                              reading: reading,
                              uiCue: uiCue,
                              uiPulse: uiPulse)),
                  ])));
        });
  }
}

/// Pure observation bridge. In the actual application world it occupies zero space;
/// existing header entries delegate ownership to the overlay.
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
  final sensors = FrogSensors();
  int extraPulse = 0;
  Brightness? lastTheme;
  Orientation? lastOrientation;
  bool seenStart = false;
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
            context.getInheritedWidgetOfExactType<_WorldOwner>()?.ownsDock ==
                true) {
      return false;
    }
    final prefs = s.lifeOptions;
    if (widget.ctrl.isAppLocked ||
        widget.ctrl.signOut != SignOutState.idle ||
        !prefs.presenceAllowed(widget.place.name)) return false;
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
    sensors.reset();
    lastTheme = null;
    lastOrientation = null;
    seenStart = false;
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
    final region = context.dependOnInheritedWidgetOfExactType<_WorldOwner>();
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
                gradeReactions: prefs.gradeReactions && prefs.newMarks,
                gradeValues: prefs.gradeValues,
                calendarDate: widget.calendarDate,
                calendarLoading: widget.calendarLoading,
                calendarError: widget.calendarError);
          }
        }
        // Explicit UI events take precedence over a fresh, coarse tab-open
        // signal; pulses never contain titles, grades, dates or document data.
        final tabPulse = area?.tabPulse ?? 0;
        final extra =
            sensors.sample(widget.ctrl, widget.place, prefs, DateTime.now());
        final theme = Theme.of(context).brightness;
        final orient = mq.orientation;
        final environ = lastTheme != null && theme != lastTheme
            ? FrogCue.themeChanged
            : lastOrientation != null && lastOrientation != orient
                ? FrogCue.orientationChanged
                : null;
        lastTheme = theme;
        lastOrientation = orient;
        final life = !seenStart ? FrogCue.appStart : null;
        seenStart = true;
        final cue = widget.uiCue ??
            extra ??
            environ ??
            (tabPulse > 0 ? FrogCue.tabOpened : life);
        final cuePulse = widget.uiCue != null
            ? widget.uiPulse
            : extra != null || environ != null || life != null
                ? ++extraPulse
                : tabPulse;

        final id = ++revision;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || id != revision || !allowedNow) return;
          board!.engage(site, dir!, observation, prefs, mq.accessibleNavigation,
              landscape: mq.orientation == Orientation.landscape,
              pulse: widget.place == FrogPlace.reader ? widget.chapterTick : 0,
              reading: widget.reading,
              uiCue: cue,
              uiPulse: cuePulse,
              movementAllowed: movementAllowed,
              speechAllowed: speechAllowed);
        });
        return const SizedBox.shrink();
      },
    );
  }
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

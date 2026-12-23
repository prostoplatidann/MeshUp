import 'dart:async';
import 'package:flutter/material.dart';
import '../../../state/app_controller.dart';
import '../target.dart';
import 'behavior.dart';
import 'diary_signals.dart';
import 'events.dart';
import 'scene.dart';

/// Inline, above the navigation or inside the calendar list, never a floating
/// obstruction. No subscription or diary read on disabled/hidden/sensitive routes.
class FrogMomentLane extends StatelessWidget {
  const FrogMomentLane(
      {super.key,
      required this.ctrl,
      required this.place,
      this.calendarDate,
      this.calendarLoading = false,
      this.calendarError = false});
  final AppController ctrl;
  final FrogPlace place;
  final DateTime? calendarDate;
  final bool calendarLoading, calendarError;
  @override
  Widget build(BuildContext context) {
    final scope = FrogScope.maybeOf(context);
    if (scope == null || scope.director == null) return const SizedBox.shrink();
    final surface =
        place == FrogPlace.calendar ? FrogSurface.calendar : FrogSurface.diary;
    final mq = MediaQuery.of(context);
    final scaler = scope.ambientScaler ?? mq.textScaler;
    if (scope.ambientSurface != surface ||
        ModalRoute.isCurrentOf(context) == false ||
        mq.viewInsets.bottom > 0 ||
        mq.size.height < 330 ||
        mq.size.width < 230 ||
        scaler.scale(12) > 31) return const SizedBox.shrink();
    return MediaQuery(
        data: mq.copyWith(textScaler: scaler),
        child: ListenableBuilder(
            listenable: scope.guide,
            builder: (context, _) {
              bool current() =>
                  !scope.guide.busy && scope.canSpeak?.call(surface) == true;
              if (!current()) return const SizedBox.shrink();
              final obs = readFrogObservation(ctrl, place,
                  calendarDate: calendarDate,
                  calendarLoading: calendarLoading,
                  calendarError: calendarError);
              return _Encounter(
                  director: scope.director!,
                  obs: obs,
                  current: current,
                  accessible: mq.accessibleNavigation);
            }));
  }
}

class _Encounter extends StatefulWidget {
  const _Encounter(
      {required this.director,
      required this.obs,
      required this.current,
      required this.accessible});
  final FrogDirector director;
  final FrogObservation obs;
  final bool Function() current;
  final bool accessible;
  @override
  State<_Encounter> createState() => _EncounterState();
}

class _EncounterState extends State<_Encounter> {
  Timer? dwell, expiry;
  int ticket = 0;
  FrogLine? line;
  FrogEvent? candidate;
  int? lastGrades;
  // Known counts survive a brief load on this tab, not a tab/account change.
  @override
  void initState() {
    super.initState();
    widget.director.watch(interrupt);
    observe(null);
  }

  bool invalidatePending = false;
  void interrupt() {
    _cancel();
    if (!invalidatePending && mounted) {
      invalidatePending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        invalidatePending = false;
        if (mounted) setState(() {});
      });
    }
  }

  void _cancel() {
    ticket++;
    dwell?.cancel();
    expiry?.cancel();
    candidate = null;
    line = null;
    lastGrades = null;
  }

  @override
  void didUpdateWidget(_Encounter old) {
    super.didUpdateWidget(old);
    if (old.director != widget.director) {
      old.director.unwatch(interrupt);
      interrupt();
      widget.director.watch(interrupt);
      observe(null);
    } else if (old.obs != widget.obs || candidate == null) {
      observe(old.obs);
    }
    if (old.accessible != widget.accessible && line != null) armExpiry(ticket);
  }

  void observe(FrogObservation? old) {
    var previous = old;
    if (old?.event.place != widget.obs.event.place) lastGrades = null;
    if (widget.obs.event.place == FrogPlace.grades && lastGrades != null) {
      previous = (
        event: (place: FrogPlace.grades, cue: FrogCue.grades),
        markCount: lastGrades
      );
    }
    final e = eventForTransition(previous, widget.obs);
    if (widget.obs.markCount != null) lastGrades = widget.obs.markCount;
    if (candidate == e) return;
    dwell?.cancel();
    expiry?.cancel();
    line = null;
    candidate = e;
    final id = ++ticket;
    final director = widget.director;
    if (!director.eligible(e.cue))
      return; // No queue of later or stale prompts.
    final wait = e.cue == FrogCue.waiting || e.cue == FrogCue.unavailable
        ? director.timing.slowDwell
        : director.timing.dwell;
    dwell = Timer(wait, () async {
      bool current() => mounted && ticket == id && widget.current();
      if (!current()) return;
      final reply = await director.choose(e, current);
      if (!current() || reply == null) return;
      setState(() => line = reply);
      armExpiry(id);
    });
  }

  void armExpiry(int id) {
    expiry?.cancel();
    if (widget.accessible) return; // no time limit for assistive navigation.
    expiry = Timer(widget.director.timing.visible, () {
      if (mounted && ticket == id) setState(() => line = null);
    });
  }

  void dismiss({bool hush = true}) {
    if (!widget.current()) return;
    dwell?.cancel();
    expiry?.cancel();
    ticket++;
    if (hush) widget.director.hush();
    setState(() => line = null);
  }

  @override
  void dispose() {
    widget.director.unwatch(interrupt);
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = line;
    if (shown == null || !widget.current()) return const SizedBox.shrink();
    final capability = widget.director.invitation(shown);
    return FrogScene(
        key: ObjectKey(shown),
        line: shown,
        close: dismiss,
        capability: capability,
        invoke: capability == null
            ? null
            : () {
                if (!mounted || line != shown || !widget.current()) return;
                dismiss(hush: false);
                try {
                  capability.activate();
                } catch (_) {
                  // An optional capability must not interrupt the diary.
                }
              });
  }
}

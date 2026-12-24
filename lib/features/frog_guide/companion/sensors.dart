import '../../../core/models/frog_presence.dart';
import '../../../core/utils/date_utils.dart';
import '../../../state/app_controller.dart';
import 'event_bus.dart';
import 'events.dart';

/// Observes only snapshots already accepted by the diary. Never refreshes an
/// API, starts network monitoring, or stores values, names or dates on disk.
class FrogSensors {
  final delta = FrogDeltaTracker();
  bool? _offline;
  int? _owner;
  void reset() {
    delta.reset();
    _offline = null;
    _owner = null;
  }

  FrogCue? sample(
      AppController c, FrogPlace p, FrogLifeOptions o, DateTime now) {
    if (!c.isAuthenticated ||
        c.isAppLocked ||
        c.signOut != SignOutState.idle ||
        !o.eventsAllowed(p.name) ||
        o.quiet) {
      reset();
      return null;
    }
    final owner = Object.hash(c.dayOrderOwner, c.activeChild?.id, c.isDemo);
    if (owner != _owner) {
      reset();
      _owner = owner;
    }
    final prev = _offline;
    _offline = c.isOfflineBanner;
    if (prev != null && prev != _offline)
      return _offline == true ? FrogCue.networkLost : FrogCue.networkRestored;
    if (_offline == true || c.isLoading || c.lastError != null) return null;
    final today = MeshDateUtils.toIsoDate(now);
    if (p == FrogPlace.grades &&
        o.gradeReactions &&
        !c.isDemo &&
        (o.avgMarks || o.newMarks)) {
      final vals = <int, int>{}, av = <int, double>{};
      for (final s in c.subjects.take(96)) {
        if (s.subjectId <= 0) continue;
        final period = s.activePeriod(now);
        final sk = Object.hash(s.subjectId, period?.startIso, period?.endIso);
        if (o.avgMarks &&
            s.serverAverage.isFinite &&
            s.serverAverage > 0 &&
            s.serverAverage <= 5) av[sk] = s.serverAverage;
        if (o.newMarks)
          for (final m in s.marks) {
            if (m.isVirtual ||
                m.isPoint ||
                m.id.isEmpty ||
                m.numericValue == null ||
                !o.respondsValue(m.numericValue!)) continue;
            final k = Object.hash(s.subjectId, m.id);
            vals[k] = m.numericValue!;
            if (vals.length > 512) break;
          }
      }
      return delta.grades(owner, vals, av);
    }
    if (p == FrogPlace.homework) {
      final h = c.homeworks;
      if (h.length > 600) return null;
      // Do not call an incompletely loaded empty array evidence of no work.
      if (h.isEmpty)
        return c.verifiedHomeworkWindow ? FrogCue.noHomework : null;
      final ids = {
        for (final a in h)
          if (a.id.isNotEmpty) Object.hash(a.id, a.subjectId)
      };
      final assigned = {
        for (final a in h)
          if (a.assignedDate == today && a.id.isNotEmpty)
            Object.hash(a.id, a.subjectId)
      };
      final fresh = delta.homework(owner, ids, assignedToday: assigned);
      if (fresh != null) return fresh;
      if (h.any((v) => v.dueDate == today && !v.isDone))
        return FrogCue.homeworkDue;
    }
    if (p == FrogPlace.schedule &&
        MeshDateUtils.toIsoDate(c.selectedDate) == today &&
        c.hasScheduleEvidence(c.selectedDate)) {
      final lessons = c
          .lessonsForDate(today)
          .where((l) => !l.isCanceled && !l.isExtraEvent)
          .toList();
      final starts = lessons
          .map((l) => MeshDateUtils.minutesFromHhMm(l.startTime))
          .whereType<int>()
          .toList()
        ..sort();
      final ends = lessons
          .map((l) => MeshDateUtils.minutesFromHhMm(l.endTime))
          .whereType<int>()
          .toList()
        ..sort();
      if (starts.isNotEmpty &&
          ends.length == lessons.length &&
          starts.length == lessons.length)
        return delta.time(
            today, now.hour * 60 + now.minute, starts.first, ends.last);
    }
    return null;
  }
}

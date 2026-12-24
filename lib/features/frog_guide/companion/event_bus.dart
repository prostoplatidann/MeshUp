import '../../../core/models/frog_presence.dart';
import 'events.dart';

/// One synchronous, in-process ingress. No stream subscription, network, disk,
/// raw school payloads, backlog or synthetic replay when a screen is resumed.
class FrogEventBus {
  const FrogEventBus();
  bool accepts(FrogEvent e, FrogLifeOptions o) {
    if (o.quiet || !o.eventsAllowed(e.place.name)) return false;
    final c = e.cue;
    if (c.isGradeReaction ||
        const {
          FrogCue.virtualMarkOpened,
          FrogCue.gradeChanged,
          FrogCue.performanceImproved,
          FrogCue.averageChanged
        }.contains(c)) {
      if (!o.gradeReactions || (!o.gradeText && !o.gradeMotion)) return false;
      if (c == FrogCue.virtualMarkOpened) return o.virtualMarks;
      if (c == FrogCue.averageChanged || c == FrogCue.performanceImproved)
        return o.avgMarks;
      if (const {
            FrogCue.gradeDetailJoy,
            FrogCue.gradeDetailWarm,
            FrogCue.gradeDetailSteady,
            FrogCue.gradeDetailSupport
          }.contains(c) &&
          !o.openMarks) return false;
      if (const {
            FrogCue.gradeJoy,
            FrogCue.gradeWarm,
            FrogCue.gradeSteady,
            FrogCue.gradeSupport,
            FrogCue.gradeChanged
          }.contains(c) &&
          !o.newMarks) return false;
      return switch (c) {
        FrogCue.gradeJoy || FrogCue.gradeDetailJoy => o.respondsValue(5),
        FrogCue.gradeWarm || FrogCue.gradeDetailWarm => o.respondsValue(4),
        FrogCue.gradeSteady || FrogCue.gradeDetailSteady => o.respondsValue(3),
        FrogCue.gradeSupport ||
        FrogCue.gradeDetailSupport =>
          o.respondsValue(2) || o.respondsValue(1),
        _ => true
      };
    }
    if (c == FrogCue.bookRecommendation && !o.recommendations) return false;
    return true;
  }
}

/// Compare complete same-owner snapshots; the hashed row keys only live in
/// this visible widget. A first read, switched filter, profile or partial load
/// is never called a new mark or a new assignment.
class FrogDeltaTracker {
  int? _owner;
  Map<int, int> _marks = {};
  Map<int, double> _averages = {};
  Set<int> _homework = {};
  bool _hasMarks = false, _hasHw = false;
  String? _day;
  int? _minute;
  void reset() {
    _owner = null;
    _marks = {};
    _averages = {};
    _homework = {};
    _hasMarks = false;
    _hasHw = false;
    _day = null;
    _minute = null;
  }

  void _scope(int owner) {
    if (_owner != owner) {
      reset();
      _owner = owner;
    }
  }

  FrogCue? grades(
      int owner, Map<int, int> corrected, Map<int, double> averages) {
    _scope(owner);
    if (corrected.length > 512 || averages.length > 96) {
      reset();
      return null;
    }
    FrogCue? out;
    if (_hasMarks) {
      if (corrected.entries
          .any((e) => _marks.containsKey(e.key) && _marks[e.key] != e.value))
        out = FrogCue.gradeChanged;
      for (final x in averages.entries) {
        final old = _averages[x.key];
        if (old != null && (old - x.value).abs() >= .01) {
          out ??= x.value > old
              ? FrogCue.performanceImproved
              : FrogCue.averageChanged;
          break;
        }
      }
    }
    _marks = Map.of(corrected);
    _averages = Map.of(averages);
    _hasMarks = true;
    return out;
  }

  FrogCue? homework(int owner, Set<int> ids,
      {required Set<int> assignedToday}) {
    _scope(owner);
    if (ids.length > 600) {
      reset();
      return null;
    }
    final fresh = _hasHw &&
        assignedToday.any((id) => ids.contains(id) && !_homework.contains(id));
    _homework = Set.of(ids);
    _hasHw = true;
    return fresh ? FrogCue.homeworkNew : null;
  }

  FrogCue? time(String day, int minute, int first, int last) {
    final previous = _minute, same = _day == day;
    _day = day;
    _minute = minute;
    if (!same ||
        previous == null ||
        minute <= previous ||
        minute - previous > 5) return null;
    if (previous < first && minute >= first) return FrogCue.dayStarted;
    if (previous < last && minute >= last) return FrogCue.dayFinished;
    return null;
  }
}

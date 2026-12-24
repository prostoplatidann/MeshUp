import '../../../core/models/mesh_models.dart';
import '../../../core/models/schedule_freshness.dart';
import '../../../core/models/native_section.dart';
import '../../../core/utils/date_utils.dart';
import '../../../state/app_controller.dart';
import 'events.dart';

const _maxFingerprints = 2048;
typedef _MarkClue = ({FrogCue? cue, DateTime? created});

/// UI-only, opaque observation. No raw marks, names, account keys or remote
/// records are retained. The behavior layer receives only [event].
class FrogObservation {
  const FrogObservation._(
    this.event,
    this.markCount, [
    this._owner,
    this._marks,
    this._at,
    this._schedule,
  ]);

  factory FrogObservation.reader(FrogCue cue) {
    if (cue != FrogCue.readerOpened && cue != FrogCue.chapterCompleted) {
      throw ArgumentError('Not a reader cue');
    }
    return FrogObservation._((place: FrogPlace.reader, cue: cue), null);
  }

  final FrogEvent event;
  final int? markCount;
  final int? _owner;
  final Map<int, _MarkClue>? _marks;
  final DateTime? _at;
  final ScheduleFreshStamp? _schedule;

  @override
  bool operator ==(Object other) {
    if (other is! FrogObservation ||
        other.event != event ||
        other.markCount != markCount ||
        other._owner != _owner ||
        other._schedule != _schedule) {
      return false;
    }
    final a = _marks, b = other._marks;
    if (a == null || b == null) return a == b;
    return a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
  }

  @override
  int get hashCode => Object.hash(
        event,
        markCount,
        _owner,
        _schedule,
        _marks == null
            ? null
            : Object.hashAllUnordered(
                _marks.entries.map((e) => Object.hash(e.key, e.value)),
              ),
      );
}

bool _validDay(String value) {
  if (value.length != 10) return false;
  final d = DateTime.tryParse(value);
  return d != null && MeshDateUtils.toIsoDate(d) == value;
}

bool _covers(SectionRecord r, String day) {
  final end = r.until.isEmpty ? r.day : r.until;
  return _validDay(r.day) &&
      _validDay(end) &&
      r.day.compareTo(day) <= 0 &&
      end.compareTo(day) >= 0;
}

/// A dated observation is only evidence of a newly *posted* grade if the
/// server has supplied a full, timezone-qualified creation timestamp. A lesson
/// date, date-only value, corrected mark, virtual mark or point is not evidence.
DateTime? _created(MarkItem mark) {
  final raw = mark.createdAt;
  if (!_validDay(mark.date) ||
      !RegExp(
        r'^\d{4}-\d{2}-\d{2}[T ](?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d+)?(?:Z|[+-](?:0\d|1[0-4]):?[0-5]\d)$',
      ).hasMatch(raw) ||
      !_validDay(raw.substring(0, 10))) {
    return null;
  }
  return DateTime.tryParse(raw)?.toUtc();
}

FrogCue? _gradeCue(MarkItem m) {
  if (m.isVirtual || m.isPoint || m.hasCorrection) return null;
  // Only an already normalized numeric grade in the five-point vocabulary.
  // Never infer a grade by reading an arbitrary raw label or comment.
  switch (m.numericValue) {
    case 5:
      return FrogCue.gradeJoy;
    case 4:
      return FrogCue.gradeWarm;
    case 3:
      return FrogCue.gradeSteady;
    case 2:
    case 1:
      return FrogCue.gradeSupport;
    default:
      return null;
  }
}

FrogObservation _grades(
    AppController ctrl, DateTime observedAt, int allowedValues) {
  const e = (place: FrogPlace.grades, cue: FrogCue.grades);
  final subjectRows = ctrl.subjects;
  final count = subjectRows.fold<int>(
    0,
    (n, s) => n + s.marks.where((mark) => !mark.isVirtual).length,
  );
  // Demo/unknown account never produces a new-grade event.
  if (!ctrl.isAuthenticated ||
      ctrl.isDemo ||
      ctrl.activeChild == null ||
      subjectRows.isEmpty) {
    return FrogObservation._(e, count);
  }
  final owner = Object.hash(ctrl.dayOrderOwner, ctrl.activeChild!.id);
  final marks = <int, _MarkClue>{};
  final today = MeshDateUtils.toIsoDate(observedAt);
  final earliest = MeshDateUtils.toIsoDate(
    observedAt.subtract(const Duration(days: 7)),
  );
  bool valid = true;
  for (final s in subjectRows) {
    final active = s.periods.where(
      (p) =>
          _validDay(p.startIso) &&
          _validDay(p.endIso) &&
          p.containsDate(observedAt),
    );
    final activePeriod = active.length == 1 ? active.single : null;
    void add(MarkItem m, bool relevant) {
      if (m.isVirtual || !valid) return;
      final id = m.id.trim();
      if (s.subjectId <= 0 || id.isEmpty || id == 'null' || id == '0') {
        // Partial/anonymous list cannot establish completeness or novelty.
        valid = false;
        return;
      }
      final key = Object.hash(s.subjectId, id);
      final previous = marks[key];
      final value = m.numericValue;
      final canReact = relevant &&
          value != null &&
          value >= 1 &&
          value <= 5 &&
          (allowedValues & (1 << value)) != 0 &&
          m.date.compareTo(earliest) >= 0 &&
          m.date.compareTo(today) <= 0;
      final clue = (
        cue: canReact ? _gradeCue(m) : null,
        created: canReact ? _created(m) : null,
      );
      // Duplicate default/period rows must agree on any active evidence.
      // In particular, a corrected row cannot be upgraded by an older copy.
      if (previous != null && previous != clue) {
        valid = false;
      } else if (marks.length >= _maxFingerprints && previous == null) {
        valid = false;
      } else if (previous == null) {
        marks[key] = clue;
      }
    }

    bool inActive(MarkItem m) =>
        s.periods.isEmpty ||
        (activePeriod != null &&
            m.date.compareTo(activePeriod.startIso) >= 0 &&
            m.date.compareTo(activePeriod.endIso) <= 0);
    for (final m in s.marks) {
      add(m, inActive(m));
    }
    for (final p in s.periods) {
      for (final m in p.marks) {
        add(m, identical(p, activePeriod) && inActive(m));
      }
    }
  }
  return FrogObservation._(
    e,
    count,
    owner,
    valid ? Map.unmodifiable(marks) : null,
    observedAt.toUtc(),
  );
}

int? _minute(String value) {
  final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(value);
  return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

FrogCue _lessonCue(AppController ctrl, List<LessonItem> lessons, String day) {
  final times = <({int start, int end, bool pe})>[];
  for (final lesson in lessons) {
    final start = _minute(lesson.startTime), end = _minute(lesson.endTime);
    if (lesson.date != day || start == null || end == null || end <= start) {
      return FrogCue.lessons;
    }
    final subject = lesson.subjectName.trim().toLowerCase();
    times.add((
      start: start,
      end: end,
      pe: subject == 'физкультура' || subject == 'физическая культура',
    ));
  }
  times.sort((a, b) => a.start.compareTo(b.start));
  for (var i = 1; i < times.length; i++) {
    // Duplicate/overlapping rows do not establish lesson count or gaps.
    if (times[i].start < times[i - 1].end) return FrogCue.lessons;
  }
  final food = ctrl.settings.food;
  final lunch = food.lunchBreak;
  // Explicit cached lunch and configured position, not a time-of-day guess.
  // Only the immediate following curricular lesson qualifies.
  if (food.enabled &&
      lunch > 0 &&
      lunch < times.length &&
      times[lunch].pe &&
      times[lunch].start > times[lunch - 1].end &&
      ctrl.mealsForDate(day).any((m) => m.kind == 'lunch')) {
    return FrogCue.peAfterLunch;
  }
  for (var i = 1; i < times.length; i++) {
    if (times[i].start - times[i - 1].end >= 50) return FrogCue.scheduleGap;
  }
  if (times.length >= 7) return FrogCue.longDay;
  if (times.length <= 3) return FrogCue.shortDay;
  return FrogCue.lessons;
}

/// Reads already available presentation state only. It never refreshes an API,
/// starts a request, opens a card or copies an error message.
FrogObservation readFrogObservation(
  AppController ctrl,
  FrogPlace place, {
  DateTime? calendarDate,
  bool calendarLoading = false,
  bool calendarError = false,
  DateTime? now,
  FrogCue readerCue = FrogCue.readerOpened,
  bool gradeReactions = true,
  int gradeValues = 62,
}) {
  if (place == FrogPlace.reader) return FrogObservation.reader(readerCue);
  FrogObservation obs(FrogCue cue) => FrogObservation._(
        (place: place, cue: cue),
        null,
        null,
        null,
        null,
        place == FrogPlace.schedule
            ? ctrl.freshScheduleStamp(ctrl.selectedDate)
            : null,
      );
  if (place == FrogPlace.events ||
      place == FrogPlace.school ||
      place == FrogPlace.profile) return obs(FrogCue.timetable);
  // Opt-out always invalidates a grade baseline, including while loading.
  // Never reach ctrl.subjects or other grade data before this guard.
  if (place == FrogPlace.grades && !gradeReactions) {
    return obs(FrogCue.grades);
  }
  final schedule = place == FrogPlace.schedule,
      calendar = place == FrogPlace.calendar;
  final observedAt = now ?? DateTime.now();
  final date = calendar ? calendarDate ?? observedAt : ctrl.selectedDate;
  final loading = calendar
      ? calendarLoading
      : ctrl.isLoading || (schedule && ctrl.isWeekLoading(date));
  final error = calendar
      ? calendarError
      : ctrl.isOfflineBanner ||
          (schedule ? ctrl.scheduleError != null : ctrl.lastError != null);
  if (loading) return obs(FrogCue.waiting);
  if (error) return obs(FrogCue.unavailable);
  if (place == FrogPlace.grades) return _grades(ctrl, observedAt, gradeValues);
  if (place == FrogPlace.homework) return obs(FrogCue.homework);
  final iso = MeshDateUtils.toIsoDate(date);
  final lessons = ctrl
      .lessonsForDate(iso)
      .where((l) => !l.isExtraEvent && !l.isCanceled)
      .toList();
  // Real timetable evidence always wins over a general holiday/weekend rule.
  if (lessons.isNotEmpty) {
    return obs(
      !schedule
          ? FrogCue.calendar
          : ctrl.hasScheduleEvidence(date)
              ? _lessonCue(ctrl, lessons, iso)
              : FrogCue.lessons,
    );
  }
  final holidays = ctrl.cachedFeed(MeshFeed.holidays, date, 0, 1)?.records ??
      const <SectionRecord>[];
  final transferred = holidays.any(
    (r) => r.kind == 'Перенос' && _covers(r, iso),
  );
  if (!transferred) {
    final periods = ctrl.cachedFeed(MeshFeed.calendar, date, 0, 1)?.records ??
        const <SectionRecord>[];
    if (periods.any((r) => r.kind == 'Каникулы' && _covers(r, iso))) {
      return obs(FrogCue.vacation);
    }
    if (holidays.any((r) => r.kind == 'Праздник' && _covers(r, iso))) {
      return obs(FrogCue.holiday);
    }
  }
  if (calendar) return obs(FrogCue.calendar);
  if (transferred || !ctrl.hasScheduleEvidence(date)) {
    return obs(FrogCue.timetable);
  }
  return obs(
    date.weekday >= DateTime.saturday ? FrogCue.weekend : FrogCue.emptyDay,
  );
}

/// Local, bounded edge detector. No pending queue, storage or logging. Reset
/// on foreground/route/profile/guide/keyboard revocation. A short in-tab load
/// is allowed to finish; errors/other places invalidate the baseline.
class FrogEventTracker {
  int? _owner;
  DateTime? _lastAt;
  Set<int> _previous = {};
  final Set<int> _seen = {};
  ScheduleFreshStamp? _schedulePrevious;

  void reset() {
    _schedulePrevious = null;
    _resetGrades();
  }

  void _resetGrades() {
    _owner = null;
    _lastAt = null;
    _previous.clear();
    _seen.clear();
  }

  FrogEvent observe(FrogObservation snapshot) {
    final e = snapshot.event;
    if (e.place == FrogPlace.schedule) {
      _resetGrades();
      final stamp = snapshot._schedule, previous = _schedulePrevious;
      final same = stamp != null &&
          previous != null &&
          stamp.epoch == previous.epoch &&
          stamp.dayToken == previous.dayToken;
      if (e.cue == FrogCue.waiting) {
        if (!same) _schedulePrevious = null;
        return e;
      }
      if (e.cue == FrogCue.unavailable || stamp == null) {
        _schedulePrevious = null;
        return e;
      }
      _schedulePrevious = stamp;
      if (same &&
          stamp.changed &&
          stamp.revision != previous.revision &&
          stamp.previousRevision == previous.revision) {
        return (place: FrogPlace.schedule, cue: FrogCue.scheduleChanged);
      }
      return e;
    }
    _schedulePrevious = null;
    if (e.place == FrogPlace.grades && e.cue == FrogCue.waiting) return e;
    final marks = snapshot._marks, at = snapshot._at;
    if (marks == null ||
        at == null ||
        snapshot._owner == null ||
        e.place != FrogPlace.grades) {
      reset();
      return e;
    }
    final lastAt = _lastAt;
    final same =
        _owner == snapshot._owner && lastAt != null && !at.isBefore(lastAt);
    if (!same || _seen.union(marks.keys.toSet()).length > _maxFingerprints) {
      reset();
      _owner = snapshot._owner;
      _lastAt = at;
      _previous = marks.keys.toSet();
      _seen.addAll(_previous);
      return e;
    }
    // A reduced/replaced snapshot never merits a new-grade reaction. Remember
    // all identified IDs anyway, so a later reappearance is not a new mark.
    final full = marks.keys.toSet().containsAll(_previous);
    final candidates = <FrogCue>{};
    if (full) {
      for (final entry in marks.entries) {
        final clue = entry.value;
        final created = clue.created, cue = clue.cue;
        if (!_seen.contains(entry.key) &&
            cue != null &&
            created != null &&
            created.isAfter(lastAt) &&
            !created.isAfter(at) &&
            at.difference(created) <= const Duration(minutes: 10)) {
          candidates.add(cue);
        }
      }
    }
    _lastAt = at;
    _previous = marks.keys.toSet();
    _seen.addAll(_previous);
    // One coherent reaction only. Support wins for simultaneous mixed marks.
    for (final cue in const [
      FrogCue.gradeSupport,
      FrogCue.gradeSteady,
      FrogCue.gradeJoy,
      FrogCue.gradeWarm,
    ]) {
      if (candidates.contains(cue)) return (place: FrogPlace.grades, cue: cue);
    }
    return e;
  }
}

/// Compatibility helper. Count growth alone cannot establish novelty.
FrogEvent eventForTransition(FrogObservation? old, FrogObservation next) =>
    next.event;

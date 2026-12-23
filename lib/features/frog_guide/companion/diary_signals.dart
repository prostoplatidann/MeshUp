import '../../../core/models/native_section.dart';
import '../../../core/utils/date_utils.dart';
import '../../../state/app_controller.dart';
import 'events.dart';

/// Internal edge detector input. Only the coarse [FrogEvent] reaches a behavior.
/// Count is for the currently visible marks tab; never stored or sent out.
typedef FrogObservation = ({FrogEvent event, int? markCount});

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

/// UI adapter: reads already available presentation state. Never refreshes an
/// API, starts a request, examines a numeric grade or copies an error message.
FrogObservation readFrogObservation(
  AppController ctrl,
  FrogPlace place, {
  DateTime? calendarDate,
  bool calendarLoading = false,
  bool calendarError = false,
}) {
  FrogObservation obs(FrogCue cue, [int? count]) =>
      (event: (place: place, cue: cue), markCount: count);
  final schedule = place == FrogPlace.schedule,
      calendar = place == FrogPlace.calendar;
  final date = calendar ? calendarDate ?? DateTime.now() : ctrl.selectedDate;
  final loading = calendar
      ? calendarLoading
      : ctrl.isLoading || (schedule && ctrl.isWeekLoading(date));
  final error = calendar
      ? calendarError
      : ctrl.isOfflineBanner ||
          (schedule ? ctrl.scheduleError != null : ctrl.lastError != null);
  if (loading) return obs(FrogCue.waiting);
  if (error) return obs(FrogCue.unavailable);
  if (place == FrogPlace.grades) {
    final count = ctrl.subjects.fold<int>(
        0, (n, s) => n + s.marks.where((mark) => !mark.isVirtual).length);
    return obs(FrogCue.grades, count);
  }
  if (place == FrogPlace.homework) return obs(FrogCue.homework);
  final iso = MeshDateUtils.toIsoDate(date);
  final hasLessons =
      ctrl.lessonsForDate(iso).any((l) => !l.isExtraEvent && !l.isCanceled);
  // Real timetable evidence always wins over a general holiday/weekend rule.
  if (hasLessons) return obs(schedule ? FrogCue.lessons : FrogCue.calendar);
  final holidays = ctrl.cachedFeed(MeshFeed.holidays, date, 0, 1)?.records ??
      const <SectionRecord>[];
  final transferred =
      holidays.any((r) => r.kind == 'Перенос' && _covers(r, iso));
  if (!transferred) {
    final periods = ctrl.cachedFeed(MeshFeed.calendar, date, 0, 1)?.records ??
        const <SectionRecord>[];
    if (periods.any((r) => r.kind == 'Каникулы' && _covers(r, iso)))
      return obs(FrogCue.vacation);
    if (holidays.any((r) => r.kind == 'Праздник' && _covers(r, iso)))
      return obs(FrogCue.holiday);
  }
  if (calendar) return obs(FrogCue.calendar);
  if (transferred || !ctrl.hasScheduleEvidence(date))
    return obs(FrogCue.timetable);
  return obs(
      date.weekday >= DateTime.saturday ? FrogCue.weekend : FrogCue.emptyDay);
}

FrogEvent eventForTransition(FrogObservation? old, FrogObservation next) {
  final before = old?.markCount, after = next.markCount;
  if (old?.event.place == FrogPlace.grades &&
      next.event.place == FrogPlace.grades &&
      before != null &&
      before > 0 &&
      after != null &&
      after > before) {
    return (place: FrogPlace.grades, cue: FrogCue.gradeListGrew);
  }
  return next.event;
}

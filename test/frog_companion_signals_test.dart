import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/native_section.dart';
import 'package:meshup_app/features/frog_guide/companion/diary_signals.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/state/app_controller.dart';

class _Clues extends AppController {
  DateTime selected = DateTime(2026, 1, 3);
  bool known = false, loading = false, offline = false;
  String? failure;
  List<LessonItem> timetable = [];
  List<MarkItem> grades = [];
  final feeds = <MeshFeed, List<SectionRecord>>{};
  @override
  DateTime get selectedDate => selected;
  @override
  bool hasScheduleEvidence(DateTime d) => known;
  @override
  bool get isLoading => loading;
  @override
  bool get isOfflineBanner => offline;
  @override
  String? get scheduleError => failure;
  @override
  bool isWeekLoading(DateTime anchor) => false;
  @override
  List<LessonItem> lessonsForDate(String isoDate) => timetable;
  @override
  List<SubjectMarksSummary> get subjects => [
        SubjectMarksSummary(
            subjectId: 99, subjectName: 'fixture private name', marks: grades)
      ];
  @override
  SectionSnapshot? cachedFeed(MeshFeed f, DateTime d, int group, int page) {
    expect(group, 0);
    expect(page, 1);
    final rows = feeds[f];
    return rows == null ? null : SectionSnapshot(rows, 0);
  }

  @override
  Future<void> refreshNativeFeed(MeshFeed f, DateTime d, int group, int page) =>
      throw StateError('No new requests allowed');
}

void main() {
  test(
      'Saturday alone is not proof: unknown, weekend, working Saturday and official transfer',
      () {
    final c = _Clues();
    addTearDown(c.dispose);
    FrogCue cue() => readFrogObservation(c, FrogPlace.schedule).event.cue;
    expect(cue(), FrogCue.timetable);
    c.known = true;
    expect(cue(), FrogCue.weekend);
    c.timetable = [
      const LessonItem(
          id: 'demo',
          subjectName: 'Not exported',
          date: '2026-01-03',
          startTime: '10:00',
          endTime: '10:45')
    ];
    expect(cue(), FrogCue.lessons);
    c.timetable = [];
    c.feeds[MeshFeed.holidays] = [
      const SectionRecord('ignored', kind: 'Перенос', day: '2026-01-03')
    ];
    expect(cue(), FrogCue.timetable);
    c.selected = DateTime(2026, 1, 5);
    expect(cue(), FrogCue.emptyDay);
  });
  test(
      'vacation requires a valid cached school period with inclusive dates; holiday distinct',
      () {
    final c = _Clues();
    addTearDown(c.dispose);
    c.feeds[MeshFeed.calendar] = [
      const SectionRecord('ignored',
          kind: 'Каникулы', day: '2026-01-03', until: '2026-01-07')
    ];
    FrogCue cue(DateTime d) =>
        readFrogObservation(c, FrogPlace.calendar, calendarDate: d).event.cue;
    expect(cue(DateTime(2026, 1, 2)), FrogCue.calendar);
    expect(cue(DateTime(2026, 1, 3)), FrogCue.vacation);
    expect(cue(DateTime(2026, 1, 7)), FrogCue.vacation);
    expect(cue(DateTime(2026, 1, 8)), FrogCue.calendar);
    c.feeds[MeshFeed.calendar] = [
      const SectionRecord('ignored',
          kind: 'Каникулы', day: '2026-02-31', until: '2026-05-01')
    ];
    expect(cue(DateTime(2026, 3, 4)), FrogCue.calendar);
    c.feeds[MeshFeed.holidays] = [
      const SectionRecord('ignored', kind: 'Праздник', day: '2026-01-08')
    ];
    expect(cue(DateTime(2026, 1, 8)), FrogCue.holiday);
  });
  test(
      'waiting/errors never include raw response or stale vacation; homework has its own signal',
      () {
    final c = _Clues();
    addTearDown(c.dispose);
    c.loading = true;
    c.failure = 'SYNTHETIC secret error text';
    expect(
        readFrogObservation(c, FrogPlace.schedule).event.cue, FrogCue.waiting);
    c.loading = false;
    final err = readFrogObservation(c, FrogPlace.schedule).event;
    expect(err.cue, FrogCue.unavailable);
    expect(err.toString(), isNot(contains('SYNTHETIC')));
    expect(
        readFrogObservation(c, FrogPlace.homework).event.cue, FrogCue.homework);
    c.offline = true;
    expect(readFrogObservation(c, FrogPlace.homework).event.cue,
        FrogCue.unavailable);
    expect(
        readFrogObservation(c, FrogPlace.calendar, calendarError: true)
            .event
            .cue,
        FrogCue.unavailable);
  });
  test(
      'a change in real list size reacts without evaluating marks; virtual additions and first load do not',
      () {
    final c = _Clues();
    addTearDown(c.dispose);
    FrogObservation read() => readFrogObservation(c, FrogPlace.grades);
    final empty = read();
    c.grades = [const MarkItem(rawValue: '2', comment: 'synthetic PRIVATE')];
    final low = read();
    expect(eventForTransition(empty, low).cue, FrogCue.grades);
    c.grades = [const MarkItem(rawValue: '5')];
    final high = read();
    expect(high, low);
    c.grades.add(const MarkItem(rawValue: '4', isVirtual: true));
    expect(read(), high);
    c.grades.add(const MarkItem(rawValue: '3'));
    final grown = read();
    expect(eventForTransition(high, grown).cue, FrogCue.gradeListGrew);
    expect(eventForTransition(null, grown).cue, FrogCue.grades);
    expect(grown.event.toString(), isNot(contains('PRIVATE')));
  });
}

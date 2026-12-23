import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/native_section.dart';
import 'package:meshup_app/features/frog_guide/companion/diary_signals.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/state/app_controller.dart';

class _Clues extends AppController {
  DateTime selected = DateTime(2026, 1, 3);
  bool known = false, loading = false, offline = false, demo = false;
  int childId = 1;
  int subjectReads = 0;
  List<MealComplex> meals = [];
  List<SubjectPeriodInfo> periods = [];
  @override
  bool get isAuthenticated => true;
  @override
  bool get isDemo => demo;
  @override
  ChildAccount get activeChild => ChildAccount(
    id: childId,
    contingentGuid: 'fixture',
    firstName: 'fixture',
    lastName: '',
  );
  @override
  List<MealComplex> mealsForDate(String isoDate) => meals;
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
  List<SubjectMarksSummary> get subjects {
    subjectReads++;
    return [
      SubjectMarksSummary(
        subjectId: 99,
        subjectName: 'fixture private name',
        marks: grades,
        periods: periods,
      ),
    ];
  }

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
    'grade opt-out does not read subject data; enabling makes a fresh baseline',
    () {
      final c = _Clues();
      addTearDown(c.dispose);
      final tracker = FrogEventTracker();
      final t = DateTime.utc(2026, 1, 3, 10);
      FrogCue read(bool enabled, DateTime now) => tracker
          .observe(
            readFrogObservation(
              c,
              FrogPlace.grades,
              gradeReactions: enabled,
              now: now,
            ),
          )
          .cue;
      expect(read(false, t), FrogCue.grades);
      expect(c.subjectReads, 0);
      c.grades = [
        MarkItem(
          id: 'fixture-a',
          rawValue: '5',
          numericValue: 5,
          date: '2026-01-03',
          createdAt: t.toIso8601String(),
        ),
      ];
      expect(read(true, t), FrogCue.grades);
      expect(c.subjectReads, 1);
      expect(read(false, t), FrogCue.grades);
      final next = t.add(const Duration(minutes: 1));
      c.grades.add(
        MarkItem(
          id: 'fixture-b',
          rawValue: '5',
          numericValue: 5,
          date: '2026-01-03',
          createdAt: next.toIso8601String(),
        ),
      );
      expect(read(false, next), FrogCue.grades);
      expect(c.subjectReads, 1);
      expect(read(true, next), FrogCue.grades);
      expect(c.subjectReads, 2);
    },
  );
  test('Saturday alone is not proof: unknown, weekend, working Saturday and official transfer', () {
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
        endTime: '10:45',
      ),
    ];
    expect(cue(), FrogCue.shortDay);
    c.timetable = [];
    c.feeds[MeshFeed.holidays] = [
      const SectionRecord('ignored', kind: 'Перенос', day: '2026-01-03'),
    ];
    expect(cue(), FrogCue.timetable);
    c.selected = DateTime(2026, 1, 5);
    expect(cue(), FrogCue.emptyDay);
  });
  test('vacation requires a valid cached school period with inclusive dates; holiday distinct', () {
    final c = _Clues();
    addTearDown(c.dispose);
    c.feeds[MeshFeed.calendar] = [
      const SectionRecord(
        'ignored',
        kind: 'Каникулы',
        day: '2026-01-03',
        until: '2026-01-07',
      ),
    ];
    FrogCue cue(DateTime d) =>
        readFrogObservation(c, FrogPlace.calendar, calendarDate: d).event.cue;
    expect(cue(DateTime(2026, 1, 2)), FrogCue.calendar);
    expect(cue(DateTime(2026, 1, 3)), FrogCue.vacation);
    expect(cue(DateTime(2026, 1, 7)), FrogCue.vacation);
    expect(cue(DateTime(2026, 1, 8)), FrogCue.calendar);
    c.feeds[MeshFeed.calendar] = [
      const SectionRecord(
        'ignored',
        kind: 'Каникулы',
        day: '2026-02-31',
        until: '2026-05-01',
      ),
    ];
    expect(cue(DateTime(2026, 3, 4)), FrogCue.calendar);
    c.feeds[MeshFeed.holidays] = [
      const SectionRecord('ignored', kind: 'Праздник', day: '2026-01-08'),
    ];
    expect(cue(DateTime(2026, 1, 8)), FrogCue.holiday);
  });
  test('waiting/errors never include raw response or stale vacation; homework has its own signal', () {
    final c = _Clues();
    addTearDown(c.dispose);
    c.loading = true;
    c.failure = 'SYNTHETIC secret error text';
    expect(
      readFrogObservation(c, FrogPlace.schedule).event.cue,
      FrogCue.waiting,
    );
    c.loading = false;
    final err = readFrogObservation(c, FrogPlace.schedule).event;
    expect(err.cue, FrogCue.unavailable);
    expect(err.toString(), isNot(contains('SYNTHETIC')));
    expect(
      readFrogObservation(c, FrogPlace.homework).event.cue,
      FrogCue.homework,
    );
    c.offline = true;
    expect(
      readFrogObservation(c, FrogPlace.homework).event.cue,
      FrogCue.unavailable,
    );
    expect(
      readFrogObservation(c, FrogPlace.calendar, calendarError: true).event.cue,
      FrogCue.unavailable,
    );
  });
  final base = DateTime.utc(2026, 1, 3, 10);
  MarkItem mark(
    String id,
    int value,
    DateTime at, {
    bool virtual = false,
    String? date,
    String? created,
  }) => MarkItem(
    id: id,
    numericValue: value,
    rawValue: '$value',
    date: date ?? '2026-01-03',
    createdAt: created ?? at.toIso8601String(),
    isVirtual: virtual,
    comment: 'SYNTHETIC PRIVATE',
  );
  test('new, dated, stable grade IDs normalize locally; repeats and order changes do not', () {
    final c = _Clues();
    addTearDown(c.dispose);
    final tracker = FrogEventTracker();
    FrogCue read(DateTime at) =>
        tracker.observe(readFrogObservation(c, FrogPlace.grades, now: at)).cue;
    c.grades = [mark('a', 5, base)];
    expect(read(base), FrogCue.grades);
    var at = base;
    for (final (val, cue) in [
      (5, FrogCue.gradeJoy),
      (4, FrogCue.gradeWarm),
      (3, FrogCue.gradeSteady),
      (2, FrogCue.gradeSupport),
      (1, FrogCue.gradeSupport),
    ]) {
      at = at.add(const Duration(minutes: 1));
      c.grades.add(mark('grade-$val', val, at));
      expect(read(at), cue);
      expect(read(at), FrogCue.grades);
    }
    c.grades = c.grades.reversed.toList();
    expect(read(at), FrogCue.grades);
    final obs = readFrogObservation(c, FrogPlace.grades, now: at);
    expect(obs.event.toString(), isNot(contains('PRIVATE')));
    expect(obs.toString(), isNot(contains('grade-')));
    c.grades.add(mark('virtual', 5, at, virtual: true));
    expect(read(at), FrogCue.grades);
  });
  test('historical, partial, missing ID/date, demo and switched profiles remain neutral', () {
    final c = _Clues();
    addTearDown(c.dispose);
    final tracker = FrogEventTracker();
    FrogCue read(DateTime at) =>
        tracker.observe(readFrogObservation(c, FrogPlace.grades, now: at)).cue;
    final a = mark('a', 5, base);
    c.grades = [a];
    expect(read(base), FrogCue.grades);
    var at = base.add(const Duration(minutes: 1));
    c.grades.add(mark('old', 4, base.subtract(const Duration(days: 1))));
    expect(read(at), FrogCue.grades);
    c.grades = [mark('replacement', 2, at)];
    expect(read(at), FrogCue.grades);
    c.grades.add(a);
    expect(read(at), FrogCue.grades);
    at = at.add(const Duration(minutes: 1));
    c.grades.add(mark('date-only', 5, at, created: '2026-01-03'));
    expect(read(at), FrogCue.grades);
    c.grades.add(mark('', 5, at));
    expect(read(at), FrogCue.grades);
    c.childId++;
    c.grades = [mark('new-child', 5, at)];
    expect(read(at), FrogCue.grades);
    c.demo = true;
    at = at.add(const Duration(minutes: 1));
    c.grades.add(mark('demo', 5, at));
    expect(read(at), FrogCue.grades);
    c.demo = false;
    tracker.reset();
    expect(read(at), FrogCue.grades);
  });
  test('older period material and corrections cannot fake a new grade', () {
    final c = _Clues();
    addTearDown(c.dispose);
    final tracker = FrogEventTracker();
    FrogCue read(DateTime at) =>
        tracker.observe(readFrogObservation(c, FrogPlace.grades, now: at)).cue;
    c.periods = [
      const SubjectPeriodInfo(
        title: 'current',
        startIso: '2026-01-01',
        endIso: '2026-01-30',
      ),
    ];
    expect(read(base), FrogCue.grades);
    final at = base.add(const Duration(minutes: 1));
    c.periods.add(
      SubjectPeriodInfo(
        title: 'old',
        startIso: '2025-11-01',
        endIso: '2025-12-30',
        marks: [mark('old', 5, at, date: '2025-12-20')],
      ),
    );
    expect(read(at), FrogCue.grades);
    c.grades.add(
      MarkItem(
        id: 'corrected',
        numericValue: 5,
        rawValue: '5*',
        date: '2026-01-03',
        createdAt: at.add(const Duration(minutes: 1)).toIso8601String(),
        hasCorrection: true,
      ),
    );
    expect(read(at.add(const Duration(minutes: 1))), FrogCue.grades);
  });
  test('day cues require full evidence and exact lunch assignment', () {
    final c = _Clues()..known = true;
    addTearDown(c.dispose);
    LessonItem lesson(int n, {String subject = 'fixture', int offset = 0}) =>
        LessonItem(
          id: '$n',
          subjectName: subject,
          date: '2026-01-03',
          startTime: '${8 + n + offset}:00'.padLeft(5, '0'),
          endTime: '${8 + n + offset}:45'.padLeft(5, '0'),
        );
    FrogCue cue() => readFrogObservation(c, FrogPlace.schedule).event.cue;
    c.timetable = List.generate(7, lesson);
    expect(cue(), FrogCue.longDay);
    c.timetable = [lesson(0), lesson(1, offset: 1)];
    expect(cue(), FrogCue.scheduleGap);
    c.timetable = List.generate(3, lesson);
    expect(cue(), FrogCue.shortDay);
    c.timetable = [
      lesson(0),
      lesson(1),
      lesson(2),
      lesson(3),
      lesson(4, subject: 'Физическая культура'),
    ];
    expect(cue(), FrogCue.lessons);
    c.meals = [const MealComplex(id: 'meal', name: 'fixture', kind: 'lunch')];
    expect(cue(), FrogCue.peAfterLunch);
    c.known = false;
    expect(cue(), FrogCue.lessons);
  });
  test('reader observation exposes only its two closed cues', () {
    for (final cue in [FrogCue.readerOpened, FrogCue.chapterCompleted]) {
      final obs = FrogObservation.reader(cue);
      expect(obs.event, (place: FrogPlace.reader, cue: cue));
      expect(obs.markCount, isNull);
    }
    expect(() => FrogObservation.reader(FrogCue.gradeJoy), throwsArgumentError);
  });
}

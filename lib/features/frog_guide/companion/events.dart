/// Closed, coarse event vocabulary. No arbitrary payload, IDs, numeric marks,
/// error strings, credentials, names, subjects or dates leave the UI adapter.
enum FrogPlace {
  schedule,
  grades,
  homework,
  calendar,
  reader,
  events,
  school,
  profile,
}

enum FrogSurface { diary, calendar, reader, mark }

enum FrogCue {
  timetable,
  lessons,
  longDay,
  shortDay,
  scheduleGap,
  scheduleChanged,
  peAfterLunch,
  emptyDay,
  weekend,
  vacation,
  holiday,
  calendar,
  grades,
  gradeListGrew, // Legacy generic cue; the adapter no longer emits it.
  gradeJoy,
  gradeWarm,
  gradeSteady,
  gradeSupport,
  gradeDetailJoy,
  gradeDetailWarm,
  gradeDetailSteady,
  gradeDetailSupport,
  tabOpened,
  dayBrowsed,
  homeworkChecked,
  readerPageTurned,
  readerCatalogOpened,
  lessonOpened,
  calculatorOpened,
  readerOpened,
  chapterCompleted,
  homework,
  waiting,
  unavailable,
}

/// A generic screen snapshot is not in itself a reason to interrupt the
/// student. Only concrete contextual or explicit UI events may be offered to
/// the board; this vocabulary carries no record values or metadata.
extension FrogCuePolicy on FrogCue {
  bool get isGradeReaction => switch (this) {
        FrogCue.gradeJoy ||
        FrogCue.gradeWarm ||
        FrogCue.gradeSteady ||
        FrogCue.gradeSupport ||
        FrogCue.gradeDetailJoy ||
        FrogCue.gradeDetailWarm ||
        FrogCue.gradeDetailSteady ||
        FrogCue.gradeDetailSupport ||
        FrogCue.gradeListGrew =>
          true,
        _ => false,
      };

  bool get isUiReaction => switch (this) {
        FrogCue.gradeDetailJoy ||
        FrogCue.gradeDetailWarm ||
        FrogCue.gradeDetailSteady ||
        FrogCue.gradeDetailSupport ||
        FrogCue.tabOpened ||
        FrogCue.dayBrowsed ||
        FrogCue.homeworkChecked ||
        FrogCue.readerPageTurned ||
        FrogCue.readerCatalogOpened ||
        FrogCue.calculatorOpened ||
        FrogCue.lessonOpened =>
          true,
        _ => false,
      };

  bool get isActualReaction => switch (this) {
        FrogCue.longDay ||
        FrogCue.shortDay ||
        FrogCue.scheduleGap ||
        FrogCue.scheduleChanged ||
        FrogCue.peAfterLunch ||
        FrogCue.weekend ||
        FrogCue.vacation ||
        FrogCue.holiday ||
        FrogCue.gradeJoy ||
        FrogCue.gradeWarm ||
        FrogCue.gradeSteady ||
        FrogCue.gradeSupport ||
        FrogCue.lessonOpened ||
        FrogCue.calculatorOpened ||
        FrogCue.readerOpened ||
        FrogCue.chapterCompleted ||
        FrogCue.waiting ||
        FrogCue.unavailable =>
          true,
        _ => false,
      };
}

typedef FrogEvent = ({FrogPlace place, FrogCue cue});

enum FrogGesture {
  peek,
  hop,
  ponder,
  salute,
  stretch,
  idle,
  happy,
  sad,
  surprised,
  rest,
  music,
  read,
  happyHop,
  arrive,
  depart,
}

class FrogLine {
  const FrogLine(this.text, this.gesture, {this.invite});
  final String text;
  final FrogGesture gesture;

  /// Optional locally registered capability. Presentation alone never runs it.
  final String? invite;
}

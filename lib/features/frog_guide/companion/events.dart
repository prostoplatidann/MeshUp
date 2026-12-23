/// Closed, coarse event vocabulary. No arbitrary payload, IDs, numeric marks,
/// error strings, credentials, names, subjects or dates leave the UI adapter.
enum FrogPlace { schedule, grades, homework, calendar, reader }

enum FrogSurface { diary, calendar, reader }

enum FrogCue {
  timetable,
  lessons,
  longDay,
  shortDay,
  scheduleGap,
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
  readerOpened,
  chapterCompleted,
  homework,
  waiting,
  unavailable,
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
}

class FrogLine {
  const FrogLine(this.text, this.gesture, {this.invite});
  final String text;
  final FrogGesture gesture;

  /// Optional locally registered capability. Presentation alone never runs it.
  final String? invite;
}

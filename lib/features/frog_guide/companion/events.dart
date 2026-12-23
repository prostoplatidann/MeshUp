/// Closed, coarse event vocabulary. No arbitrary payload, IDs, numeric marks,
/// error strings, credentials, names, subjects or dates leave the UI adapter.
enum FrogPlace { schedule, grades, homework, calendar }

enum FrogSurface { diary, calendar }

enum FrogCue {
  timetable,
  lessons,
  emptyDay,
  weekend,
  vacation,
  holiday,
  calendar,
  grades,
  gradeListGrew,
  homework,
  waiting,
  unavailable
}

typedef FrogEvent = ({FrogPlace place, FrogCue cue});

enum FrogGesture { peek, hop, ponder, salute, stretch }

class FrogLine {
  const FrogLine(this.text, this.gesture, {this.invite});
  final String text;
  final FrogGesture gesture;

  /// Optional locally registered capability. Presentation alone never runs it.
  final String? invite;
}

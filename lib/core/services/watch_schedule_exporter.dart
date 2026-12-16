import '../models/mesh_models.dart';
import '../utils/date_utils.dart';

/// Builds the compact JSON schedule consumed by the Band 10 quick-app
/// (`meshup-watch/src/common/live.js` and `src/common/schedule.js`).
///
/// Schema:
/// ```json
/// {
///   "type": "schedule",
///   "version": 1,
///   "generatedAt": "2026-12-16T22:38:00.000",
///   "days": [
///     {
///       "date": "2026-12-16",
///       "weekday": "Ср",
///       "lessons": [
///         {
///           "time": "08:30",
///           "subject": "Геометрия",
///           "room": "305",
///           "teacher": "Иванова И. И.",
///           "grade": 4,
///           "homework": "…"
///         }
///       ]
///     }
///   ]
/// }
/// ```
class WatchScheduleExporter {
  static const int schemaVersion = 1;
  static const int defaultDays = 7;

  const WatchScheduleExporter._();

  /// Exports [days] calendar days starting from the calendar day of [now].
  static Map<String, dynamic> build({
    required DateTime now,
    required List<LessonItem> Function(String isoDate) lessonsForDate,
    int days = defaultDays,
  }) {
    final start = MeshDateUtils.dateOnly(now);
    final count = days < 1 ? 1 : (days > 14 ? 14 : days);
    final outDays = <Map<String, dynamic>>[];
    for (var offset = 0; offset < count; offset++) {
      final day = start.add(Duration(days: offset));
      final iso = MeshDateUtils.toIsoDate(day);
      final lessons = <Map<String, dynamic>>[];
      for (final lesson in lessonsForDate(iso)) {
        final json = _lessonToJson(lesson);
        if (json != null) lessons.add(json);
      }
      outDays.add({
        'date': iso,
        'weekday': MeshDateUtils.shortWeekday(day),
        'lessons': lessons,
      });
    }
    return {
      'type': 'schedule',
      'version': schemaVersion,
      'generatedAt': now.toIso8601String(),
      'days': outDays,
    };
  }

  static Map<String, dynamic>? _lessonToJson(LessonItem lesson) {
    final subject = _cleanLine(lesson.subjectName);
    if (subject.isEmpty) return null;
    final homework = _cleanText(lesson.homeworkText);
    return {
      'time': _cleanTime(lesson.startTime, lesson.endTime),
      'subject': subject,
      'room': _cleanLine(lesson.room),
      'teacher': _cleanLine(lesson.teacherName),
      'grade': _lessonGrade(lesson.marks),
      'homework': homework.isEmpty ? null : homework,
    };
  }

  static String _cleanLine(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  static String _cleanText(String value) =>
      value.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();

  static String _cleanTime(String startTime, String endTime) {
    var time = startTime.trim();
    if (time.isEmpty) time = endTime.trim();
    // MESH may return "HH:mm:ss"; the watch shows "HH:mm".
    if (time.length >= 5 && time[2] == ':') time = time.substring(0, 5);
    return time;
  }

  /// Latest valid 1..5 mark of the lesson (points/bullets are not a grade).
  static int? _lessonGrade(List<MarkItem> marks) {
    if (marks.isEmpty) return null;
    final sorted = List<MarkItem>.from(marks)
      ..sort(MarkItem.compareChronological);
    for (var i = sorted.length - 1; i >= 0; i--) {
      final value = _markGrade(sorted[i]);
      if (value != null) return value;
    }
    return null;
  }

  static int? _markGrade(MarkItem mark) {
    if (mark.isPoint) return null;
    final numeric = mark.numericValue;
    if (numeric != null && numeric >= 1 && numeric <= 5) return numeric;
    final raw = mark.rawValue.replaceAll('*', '').trim();
    final parsed = int.tryParse(raw);
    if (parsed != null && parsed >= 1 && parsed <= 5) return parsed;
    return null;
  }
}

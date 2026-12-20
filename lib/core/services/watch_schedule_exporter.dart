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
    Iterable<HomeworkItem> homeworks = const [],
    int days = defaultDays,
  }) {
    final start = MeshDateUtils.dateOnly(now);
    final count = days < 1 ? 1 : (days > 14 ? 14 : days);
    final outDays = <Map<String, dynamic>>[];
    for (var offset = 0; offset < count; offset++) {
      final day = start.add(Duration(days: offset));
      final iso = MeshDateUtils.toIsoDate(day);
      final lessons = <Map<String, dynamic>>[];
      final seen = <(String, String, String, String, String, int?, String?)>{};
      final dayLessons = lessonsForDate(iso);
      final texts =
          homeworkForDay(dayLessons, homeworks.where((h) => h.dueDate == iso));
      for (final lesson in dayLessons) {
        final json = _lessonToJson(lesson, texts[lesson] ?? '');
        if (json == null) continue;
        final key = (
          json['time'] as String,
          json['endTime'] as String,
          json['subject'] as String,
          json['room'] as String,
          json['teacher'] as String,
          json['grade'] as int?,
          json['homework'] as String?,
        );
        if (seen.add(key)) lessons.add(json);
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

  // Some calendars carry only homework identifiers. A subject name alone
  // cannot distinguish two periods of the same subject on the same day.
  static Map<LessonItem, String> homeworkForDay(
      List<LessonItem> lessons, Iterable<HomeworkItem> homeworks) {
    final parts = {for (final l in lessons) l: <String, String>{}};
    void add(LessonItem lesson, String text) {
      final clean = _cleanText(text);
      if (clean.isNotEmpty) {
        parts[lesson]!.putIfAbsent(_cleanLine(clean), () => clean);
      }
    }

    for (final h in homeworks) {
      final candidates =
          lessons.where((l) => !l.isCanceled && l.date == h.dueDate).toList();
      int score(LessonItem l) {
        if ((h.homeworkEntryStudentId ?? 0) > 0 &&
            h.homeworkEntryStudentId == l.homeworkEntryStudentId) return 5;
        if ((h.homeworkEntryId ?? 0) > 0 &&
            h.homeworkEntryId == l.homeworkEntryId) return 4;
        if (l.subjectId > 0 && h.subjectId > 0 && l.subjectId != h.subjectId) {
          return 0;
        }
        if ((h.lessonId ?? 0) > 0 &&
            (l.sourceId == h.lessonId.toString() ||
                l.id == h.lessonId.toString() ||
                l.scheduleItemId == h.lessonId.toString())) return 3;
        if (h.subjectId > 0 && h.subjectId == l.subjectId) return 2;
        if (h.subjectName.trim().isNotEmpty &&
            _cleanLine(h.subjectName).toLowerCase() ==
                _cleanLine(l.subjectName).toLowerCase()) return 1;
        return 0;
      }

      final best =
          candidates.fold<int>(0, (n, l) => score(l) > n ? score(l) : n);
      if (best == 0) continue;
      final matches = candidates.where((l) => score(l) == best).toList();
      final first = matches.first;
      if (matches.any((l) =>
          l.startTime != first.startTime ||
          l.endTime != first.endTime ||
          l.subjectName != first.subjectName ||
          l.room != first.room)) continue;
      for (final l in matches) {
        add(l, h.description);
        if (h.description.trim().isEmpty) {
          for (final m in h.materials) {
            add(l, m.title.isEmpty ? 'ЦДЗ в МЭШ' : m.title);
          }
          for (final a in h.attachments) {
            add(l, a.name.isEmpty ? 'Вложение в МЭШ' : a.name);
          }
        }
      }
    }
    for (final l in lessons) {
      final original = _cleanText(l.homeworkText);
      if (original.isEmpty) continue;
      final key = _cleanLine(original);
      final existing = parts[l]!;
      if (existing.isEmpty || existing.containsKey(key)) {
        add(l, original);
      } else {
        for (final line in original.split('\n')) {
          if (!existing.values.any((text) =>
              text.split('\n').any((s) => _cleanLine(s) == _cleanLine(line)))) {
            add(l, line);
          }
        }
      }
    }
    return {for (final e in parts.entries) e.key: e.value.values.join('\n')};
  }

  static Map<String, dynamic>? _lessonToJson(
      LessonItem lesson, String homework) {
    final subject = _cleanLine(lesson.subjectName);
    if (subject.isEmpty) return null;
    return {
      'time': _cleanTime(lesson.startTime, lesson.endTime),
      'endTime': _cleanTime(lesson.endTime, ''),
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

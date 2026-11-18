import '../utils/date_utils.dart';
import 'custom_event.dart';
import 'mesh_models.dart';

class DayEntry {
  final String key;
  final LessonItem? lesson;
  final CustomEvent? personal;
  const DayEntry(this.key, this.lesson, this.personal);
  bool get isLesson => lesson != null && !lesson!.isExtraEvent;
  bool get afterLessons => lesson?.isExtraEvent ?? personal!.placeAfterLessons;
  String get title => lesson?.subjectName ?? personal!.title;
  String get start => lesson?.startTime ?? personal!.startTime;
  String get end => lesson?.endTime ?? personal!.endTime;
  String get time => end.isEmpty ? start : '$start–$end';
}

/// Presentation order never mutates the diary, lesson numbers, times or alarms.
class ScheduleDay {
  static const groupedKey = '@after-lessons';
  final List<DayEntry> chronological, entries;
  final Map<String, int> lessonNumbers;
  final Set<String> movedLessons;
  final bool grouped;
  ScheduleDay._(this.chronological, this.entries, this.lessonNumbers,
      this.movedLessons, this.grouped);

  factory ScheduleDay(List<LessonItem> lessons, List<CustomEvent> personal,
      List<String> saved) {
    final ids = <String, int>{};
    String key(String stem) {
      final n = ids.update(stem, (v) => v + 1, ifAbsent: () => 0);
      return '$stem/$n';
    }

    final items = [
      for (final l in lessons)
        DayEntry(
            key('mesh/${l.source}/${l.id.isNotEmpty ? l.id : '${l.sourceId}/${l.subjectName}/${l.startTime}'}'),
            l,
            null),
      for (final e in personal) DayEntry(key('personal/${e.id}'), null, e),
    ];
    final inputIndex = {for (final (i, e) in items.indexed) e.key: i};
    int minutes(DayEntry e) => MeshDateUtils.minutesFromHhMm(e.start) ?? 1440;
    items.sort((a, b) {
      final byTime = minutes(a).compareTo(minutes(b));
      return byTime != 0
          ? byTime
          : inputIndex[a.key]!.compareTo(inputIndex[b.key]!);
    });
    final byKey = {for (final e in items) e.key: e};
    final known = saved.where(byKey.containsKey).toSet();
    final ordered = known.map((k) => byKey[k]!).iterator;
    final grouped = saved.length == 1 && saved.first == groupedKey;
    // New events retain their chronological slots; removed/hidden IDs cannot
    // resurrect an event or push a different date's lesson into the day.
    final shown = grouped
        ? [
            ...items.where((e) => !e.afterLessons),
            ...items.where((e) => e.afterLessons)
          ]
        : [
            for (final e in items)
              if (known.contains(e.key) && ordered.moveNext())
                ordered.current
              else
                e
          ];
    final numbers = {
      for (final (i, e) in items.where((e) => e.isLesson).indexed) e.key: i + 1
    };
    final moved = <String>{};
    final previous = <DayEntry>[];
    for (final e in shown.where((e) => e.isLesson)) {
      for (final p in previous) {
        if (numbers[p.key]! > numbers[e.key]!) moved.addAll([p.key, e.key]);
      }
      previous.add(e);
    }
    return ScheduleDay._(items, shown, numbers, moved, grouped);
  }
}

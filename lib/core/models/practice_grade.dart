/// Grade belongs to the individual exercise, not its competition, profile or URL.
abstract final class PracticeGrade {
  static int? profile(String? className) {
    final m = RegExp(r'^\s*(1[01]|[1-9])(?:\s|[а-яА-ЯёЁa-zA-Z«"-]|$)')
        .firstMatch(className ?? '');
    return m == null ? null : int.parse(m[1]!);
  }

  static List<int> numbers(Object? raw) {
    final values = raw is List ? raw : [raw];
    return ({
      for (final v in values.take(16))
        if (v is int && v >= 1 && v <= 11)
          v
        else if (v is String && RegExp(r'^(1[01]|[1-9])$').hasMatch(v))
          int.parse(v)
    }.toList()
      ..sort());
  }

  static List<int> explicitCaption(String s) {
    // Only a grade written next to «класс» in this task's own caption. Dates,
    // filenames, earlier headings and eligibility of the organizer don't count.
    final m = RegExp(
            r'(?:^|[^\d,–—-])(1[01]|[1-9])(?:\s*[–—-]\s*(1[01]|[1-9]))?\s+класс(?:а|ов|ы|е)?(?:$|[\s.,:;·)])',
            caseSensitive: false)
        .allMatches(s)
        .toList();
    if (m.length != 1 || RegExp(r'\d\s*[,/]\s*\d').hasMatch(s)) return [];
    final first = int.parse(m.single[1]!),
        last = int.parse(m.single[2] ?? m.single[1]!);
    return [for (var n = first; n <= last; n++) n];
  }

  // 0 = any, -1 = explicitly browse unclassified tasks.
  static bool matches(int grade, List<int> task) =>
      grade == 0 || (grade == -1 ? task.isEmpty : task.contains(grade));
}

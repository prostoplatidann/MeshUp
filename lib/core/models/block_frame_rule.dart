import '../utils/date_utils.dart';

enum FrameTarget {
  marks('Оценки за день'),
  homework('Задания на день'),
  lesson('Урок'),
  meshEvent('Событие МЭШ'),
  personalEvent('Личное событие'),
  recess('Перемена');

  final String label;
  const FrameTarget(this.label);
  bool get hasNumber => this == lesson || this == recess;
  bool get hasTitle =>
      this == lesson || this == meshEvent || this == personalEvent;
}

enum FrameWhen {
  once('Один раз — по дате', 4),
  weekly('Каждую неделю', 3),
  today('Сегодня', 2),
  tomorrow('Завтра', 2),
  activeLesson('Идёт или скоро начнётся', 2),
  daily('Каждый день', 1);

  final String label;
  final int priority;
  const FrameWhen(this.label, this.priority);
}

/// Rules style the displayed calendar, never the underlying journal. Null
/// color follows the theme; a null match is distinct (ordinary block border).
class BlockFrameRule {
  final FrameTarget target;
  final FrameWhen when;
  final String? dateIso;
  final int? weekday, number, color;
  final String title, startTime;
  final bool enabled;

  const BlockFrameRule(this.target, this.when,
      {this.dateIso,
      this.weekday,
      this.number,
      this.title = '',
      this.startTime = '',
      this.color,
      this.enabled = true});

  static const defaults = [
    BlockFrameRule(FrameTarget.marks, FrameWhen.today),
    BlockFrameRule(FrameTarget.homework, FrameWhen.today),
    BlockFrameRule(FrameTarget.homework, FrameWhen.tomorrow),
    BlockFrameRule(FrameTarget.lesson, FrameWhen.activeLesson),
  ];
  static const weekdayLabels = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
  static const maxRules = 256;

  String get description => [
        switch (when) {
          FrameWhen.once => MeshDateUtils.formatRuDate(dateIso!),
          FrameWhen.weekly => 'Каждую неделю · ${weekdayLabels[weekday! - 1]}',
          _ => when.label,
        },
        if (number != null) '№ $number',
        if (title.isNotEmpty) title,
        if (startTime.isNotEmpty) startTime,
      ].join(' · ');

  static String _norm(String title) => title.trim().toLowerCase();
  // Only conditions identify a rule, not its color, position or enabled flag.
  (FrameTarget, FrameWhen, String?, int?, int?, String, String) get condition =>
      (target, when, dateIso, weekday, number, _norm(title), startTime);

  BlockFrameRule withEnabled(bool value) => BlockFrameRule(target, when,
      dateIso: dateIso,
      weekday: weekday,
      number: number,
      title: title,
      startTime: startTime,
      color: color,
      enabled: value);

  static BlockFrameRule? match(
      List<BlockFrameRule> rules, FrameTarget target, DateTime? day,
      {required DateTime now,
      int? number,
      String title = '',
      String startTime = '',
      bool active = false}) {
    if (day == null) return null;
    final date = MeshDateUtils.toIsoDate(day);
    final today = MeshDateUtils.toIsoDate(now);
    final tomorrow =
        MeshDateUtils.toIsoDate(DateTime(now.year, now.month, now.day + 1));
    BlockFrameRule? best;
    int bestScore = -1;
    for (final r in rules) {
      if (!r.enabled ||
          r.target != target ||
          (r.number != null && r.number != number) ||
          (r.startTime.isNotEmpty &&
              r.startTime != startTime.padLeft(5, '0')) ||
          (r.title.isNotEmpty && _norm(r.title) != _norm(title))) continue;
      final fits = switch (r.when) {
        FrameWhen.once => r.dateIso == date,
        FrameWhen.weekly => r.weekday == day.weekday,
        FrameWhen.today => date == today,
        FrameWhen.tomorrow => date == tomorrow,
        FrameWhen.activeLesson =>
          target == FrameTarget.lesson && date == today && active,
        FrameWhen.daily => true,
      };
      final score = r.when.priority * 4 +
          (r.number != null ? 1 : 0) +
          (r.title.isNotEmpty ? 1 : 0) +
          (r.startTime.isNotEmpty ? 1 : 0);
      if (fits && score >= bestScore) {
        best = r;
        bestScore = score;
      }
    }
    return best;
  }

  Map<String, dynamic> toJson() => {
        'target': target.name,
        'when': when.name,
        if (dateIso != null) 'date': dateIso,
        if (weekday != null) 'weekday': weekday,
        if (number != null) 'number': number,
        if (title.isNotEmpty) 'title': title,
        if (startTime.isNotEmpty) 'startTime': startTime,
        if (color != null) 'color': color,
        'enabled': enabled
      };

  static bool validTime(String s) =>
      RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(s);

  static BlockFrameRule? _parse(Object? raw) {
    if (raw is! Map) return null;
    final t =
        FrameTarget.values.where((e) => e.name == raw['target']).firstOrNull;
    final w = FrameWhen.values.where((e) => e.name == raw['when']).firstOrNull;
    if (t == null ||
        w == null ||
        (w == FrameWhen.activeLesson && t != FrameTarget.lesson)) return null;
    final d = raw['date'],
        dow = raw['weekday'],
        n = raw['number'],
        title = raw['title'] ?? '',
        start = raw['startTime'] ?? '',
        color = raw['color'],
        on = raw['enabled'] ?? true;
    if ((w == FrameWhen.once
            ? (d is! String || MeshDateUtils.strictIsoDay(d) == null)
            : d != null) ||
        (w == FrameWhen.weekly
            ? (dow is! int || dow < 1 || dow > 7)
            : dow != null) ||
        (n != null && (!t.hasNumber || n is! int || n < 1 || n > 99)) ||
        start is! String ||
        (start.isNotEmpty && (!t.hasTitle || !validTime(start))) ||
        title is! String ||
        title.length > 160 ||
        (!t.hasTitle && title.isNotEmpty) ||
        (color != null && (color is! int || color < 0 || color > 0xffffffff)) ||
        on is! bool) return null;
    return BlockFrameRule(t, w,
        dateIso: d as String?,
        weekday: dow as int?,
        number: n as int?,
        title: title.trim(),
        startTime: start,
        color: color == null ? null : (color as int) | 0xff000000,
        enabled: on);
  }

  static List<BlockFrameRule> fromSettings(Map<String, dynamic> json) {
    final raw = json['blockFrameRules'];
    if (raw is List) {
      final result = <BlockFrameRule>[];
      for (final item in raw) {
        final r = _parse(item);
        if (r == null) continue;
        result.removeWhere((other) => other.condition == r.condition);
        result.add(r);
        if (result.length >= maxRules) break;
      }
      return List.unmodifiable(result); // [] means the user removed all rules.
    }
    // 1.6.1: the master switch also gated tomorrow and the lesson timer frame.
    final on = json['highlightTodayBlocks'] != false;
    final color = json['todayBlockBorderColor'];
    return List.unmodifiable([
      for (final r in defaults)
        BlockFrameRule(r.target, r.when,
            color: color is int ? 0xff000000 | (color & 0xffffff) : null,
            enabled: on &&
                (r.when != FrameWhen.tomorrow ||
                    json['highlightTomorrowHomework'] != false) &&
                (r.when != FrameWhen.activeLesson ||
                    json['showLessonTimer'] != false))
    ]);
  }
}

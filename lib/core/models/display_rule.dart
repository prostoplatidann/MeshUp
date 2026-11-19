import '../utils/date_utils.dart';

enum DisplayPeriod { occurrence, day, nextWeek, always, range }

enum DisplayEffect { color, label }

/// All dates are local calendar dates, never a countdown since the tap. A
/// dated card matches its lesson/due date even when viewed ahead of time.
class DisplayTarget {
  final String occurrence, family, day;
  final String familyLabel;
  final Map<String, String> alternatives;

  /// Pre-selected scope for new rules (e.g. a subject name known everywhere in
  /// the diary), so a rename does not silently stay limited to one section.
  final String? defaultSelector;
  const DisplayTarget(this.occurrence, this.family, this.day,
      {this.familyLabel = 'Похожие элементы',
      this.alternatives = const {},
      this.defaultSelector});
  bool hasFamily(String selector) =>
      selector == family || alternatives.containsKey(selector);
}

class RuleWindow {
  final DisplayPeriod period;
  final String from, to;
  const RuleWindow(this.period, [this.from = '', this.to = '']);
  factory RuleWindow.forTarget(DisplayPeriod p, String day, DateTime now) {
    if (p == DisplayPeriod.day) return RuleWindow(p, day, day);
    if (p == DisplayPeriod.nextWeek) {
      final mon = DateTime(now.year, now.month, now.day + 8 - now.weekday);
      return RuleWindow(p, MeshDateUtils.toIsoDate(mon),
          MeshDateUtils.toIsoDate(DateTime(mon.year, mon.month, mon.day + 6)));
    }
    return RuleWindow(p);
  }
  bool includes(String day) =>
      from.isEmpty || day.compareTo(from) >= 0 && day.compareTo(to) <= 0;
}

class DisplayRule {
  final DisplayEffect effect;
  final String selector;
  final RuleWindow window;
  final int? color;
  final String? label;
  final bool showOriginal;

  /// Human-readable target description shown in the rules registry, e.g.
  /// «Текст «Алгебра»». Never used for matching.
  final String? note;
  const DisplayRule(this.effect, this.selector, this.window,
      {this.color, this.label, this.showOriginal = true, this.note});
  String get key =>
      '${effect.name}|$selector|${window.period.name}|${window.from}|${window.to}';
  bool matches(DisplayTarget t) =>
      (window.period == DisplayPeriod.occurrence
          ? t.occurrence == selector
          : t.hasFamily(selector)) &&
      window.includes(t.day);
  Map<String, Object> toJson() => {
        'effect': effect.name,
        'selector': selector,
        'period': window.period.name,
        'from': window.from,
        'to': window.to,
        if (color != null) 'color': color!,
        if (label != null) 'label': label!,
        if (note != null) 'note': note!,
        'original': showOriginal
      };
  static String? cleanLabel(Object? v) {
    if (v is! String ||
        v.trim().isEmpty ||
        v.runes.length > 80 ||
        RegExp(r'[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]')
            .hasMatch(v)) return null;
    return v.trim();
  }

  static DisplayRule? parse(Object? v) {
    if (v is! Map) return null;
    final effect =
        DisplayEffect.values.where((e) => e.name == v['effect']).firstOrNull;
    final period =
        DisplayPeriod.values.where((e) => e.name == v['period']).firstOrNull;
    final id = v['selector'], from = v['from'], to = v['to'];
    if (effect == null ||
        period == null ||
        id is! String ||
        !RegExp(r'^[a-zA-Z0-9./:_-]{1,180}$').hasMatch(id) ||
        from is! String ||
        to is! String) return null;
    if (period == DisplayPeriod.always || period == DisplayPeriod.occurrence) {
      if (from.isNotEmpty || to.isNotEmpty) return null;
    } else if (MeshDateUtils.strictIsoDay(from) == null ||
        MeshDateUtils.strictIsoDay(to) == null ||
        to.compareTo(from) < 0 ||
        period == DisplayPeriod.day && from != to) return null;
    final color = v['color'], label = cleanLabel(v['label']);
    if (effect == DisplayEffect.color &&
            (color is! int || color < 0xff000000 || color > 0xffffffff) ||
        effect == DisplayEffect.label && label == null) return null;
    return DisplayRule(effect, id, RuleWindow(period, from, to),
        color: effect == DisplayEffect.color ? color : null,
        label: effect == DisplayEffect.label ? label : null,
        note: cleanLabel(v['note']),
        showOriginal: v['original'] != false);
  }
}

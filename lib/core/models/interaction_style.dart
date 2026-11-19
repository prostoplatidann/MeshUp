import 'display_rule.dart';
export 'display_rule.dart';

enum StudioMode { off, gestures, colors, labels }

enum SwipeSide { left, right }

class InteractionStyle {
  final Map<String, String> bindings;
  final Map<String, int> colors;
  // v1 colors are retained as fallbacks. New rules contain structural selectors,
  // not source text; only an explicitly entered alias is stored as text.
  final List<DisplayRule> rules;
  final bool autoContrast;
  const InteractionStyle(
      {this.bindings = const {},
      this.colors = const {},
      this.rules = const [],
      this.autoContrast = true});
  InteractionStyle copyWith(
          {Map<String, String>? bindings,
          Map<String, int>? colors,
          List<DisplayRule>? rules,
          bool? autoContrast}) =>
      InteractionStyle(
          bindings: bindings ?? this.bindings,
          colors: colors ?? this.colors,
          rules: rules ?? this.rules,
          autoContrast: autoContrast ?? this.autoContrast);
  DisplayRule? resolve(DisplayTarget target, DisplayEffect effect) =>
      rules.reversed
          .where((r) => r.effect == effect && r.matches(target))
          .firstOrNull;
  InteractionStyle setRule(DisplayTarget t, RuleWindow w, DisplayEffect effect,
      {int? color,
      String? label,
      String? family,
      bool showOriginal = true,
      String? note,
      String? replaceKey}) {
    if (family != null && !t.hasFamily(family)) return this;
    final r = DisplayRule(
        effect,
        w.period == DisplayPeriod.occurrence
            ? t.occurrence
            : family ?? t.family,
        w,
        color: color,
        label: label,
        showOriginal: showOriginal,
        note: note == null ? null : DisplayRule.cleanLabel(note));
    final next =
        rules.where((e) => e.key != r.key && e.key != replaceKey).toList();
    if (color != null || label != null) {
      if (DisplayRule.parse(r.toJson()) == null) return this;
      next.add(r);
    }
    return copyWith(
        rules: List.unmodifiable(next
            .skip(next.length > maxEntries ? next.length - maxEntries : 0)));
  }

  /// Removes rules by their exact identity; used by the rules registry and by
  /// «Снять правило» when the visible window differs from the saved one.
  InteractionStyle removeRule(String key) =>
      copyWith(rules: List.unmodifiable(rules.where((r) => r.key != key)));

  /// Removes one gesture assignment by its stored key, e.g.
  /// `schedule/lesson:right`. Unknown keys change nothing.
  InteractionStyle unbindKey(String key) {
    final bindings = {...this.bindings}..remove(key);
    return bindings.length == this.bindings.length
        ? this
        : copyWith(bindings: Map.unmodifiable(bindings));
  }

  static const maxEntries = 300;
  static final _key = RegExp(r'^[a-zA-Z0-9./:_-]{1,128}$');
  static String bindingKey(String area, SwipeSide side, [String? role]) =>
      '$area/${role ?? "all"}:${side.name}';
  String? binding(String area, SwipeSide side, String? role) =>
      bindings[bindingKey(area, side, role)] ??
      bindings[bindingKey(area, side)];
  bool hasArea(String area) => bindings.keys.any((k) => k.startsWith('$area/'));
  InteractionStyle bind(
      String area, SwipeSide side, String? role, String? action) {
    final general = bindingKey(area, side),
        specific = bindingKey(area, side, role);
    final next = {...bindings}..remove(specific);
    if (action == null) {
      next.remove(general);
    } else {
      next[action == 'hit.open' ? specific : general] = action;
    }
    return copyWith(bindings: _bounded(next));
  }

  InteractionStyle paint(String key, int? argb) {
    final next = {...colors}..remove(key);
    if (argb != null) next[key] = argb;
    return copyWith(colors: _bounded(next));
  }

  static Map<String, T> _bounded<T>(Map<String, T> m) =>
      Map.unmodifiable(Map.fromEntries(
          m.entries.skip(m.length > maxEntries ? m.length - maxEntries : 0)));
  Map<String, Object> toJson() => {
        'bindings': bindings,
        'colors': colors,
        'autoContrast': autoContrast,
        'rules': [for (final r in rules) r.toJson()]
      };
  factory InteractionStyle.fromJson(Object? raw) {
    if (raw is! Map) return const InteractionStyle();
    final b = raw['bindings'], c = raw['colors'];
    return InteractionStyle(
        autoContrast: raw['autoContrast'] != false,
        rules: raw['rules'] is List
            ? (raw['rules'] as List)
                .take(maxEntries)
                .map(DisplayRule.parse)
                .nonNulls
                .toList()
            : const [],
        bindings: {
          if (b is Map)
            for (final e in b.entries.take(maxEntries))
              if (e.key is String &&
                  _key.hasMatch(e.key) &&
                  e.value is String &&
                  _key.hasMatch(e.value))
                e.key as String: e.value as String
        },
        colors: {
          if (c is Map)
            for (final e in c.entries.take(maxEntries))
              if (e.key is String &&
                  _key.hasMatch(e.key) &&
                  e.value is int &&
                  e.value >= 0xff000000 &&
                  e.value <= 0xffffffff)
                e.key as String: e.value as int
        });
  }
  // Deterministic element key across app restarts, independent of list order.
  static String elementKey(String value) {
    var hash = 0x811c9dc5;
    for (final u in value.codeUnits) {
      hash = ((hash ^ u) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16);
  }
}

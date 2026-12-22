import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Installation-scoped, allowlisted values only. Demo instances never perform I/O.
class GuideHistory {
  String version = '', active = '', step = '';
  final seenVersions = <String>{},
      done = <String>{},
      declined = <String>{},
      offered = <String>{};
  static GuideHistory decode(Object? raw) {
    final h = GuideHistory();
    try {
      final j = jsonDecode(raw is String ? raw : '{}') as Map;
      h.version = j['v'] as String? ?? '';
      h.active = j['a'] as String? ?? '';
      h.step = j['s'] as String? ?? '';
      for (final (key, set) in [
        ('versions', h.seenVersions),
        ('done', h.done),
        ('declined', h.declined),
        ('offered', h.offered)
      ]) {
        set.addAll((j[key] as List? ?? const []).whereType<String>());
      }
    } catch (_) {
      return GuideHistory();
    }
    return h;
  }

  String encode() => jsonEncode({
        'versions': seenVersions.toList(),
        'v': version,
        'a': active,
        's': step,
        'done': done.toList(),
        'declined': declined.toList(),
        'offered': offered.toList()
      });
}

class FrogProgressStore {
  FrogProgressStore({this.demo = false});
  final bool demo;
  static const key = 'frog.guide.v1';
  static const legacy = 'diary.guide.seenVersion';
  SharedPreferences? _prefs;
  Future<GuideHistory>? _initial;
  Future<void> _tail = Future.value();
  Future<GuideHistory> load() => _initial ??= _read();
  Future<GuideHistory> _read() async {
    if (demo) return GuideHistory();
    try {
      _prefs = await SharedPreferences.getInstance();
      final h = GuideHistory.decode(_prefs!.get(key));
      // A legacy dialog marker is not completion. It only supplies the prior version.
      if (h.version.isEmpty)
        h.version =
            _prefs!.get(legacy) is String ? _prefs!.getString(legacy)! : '';
      return h;
    } catch (_) {
      return GuideHistory();
    }
  }

  void save(GuideHistory h) {
    if (demo) return;
    final value = h.encode();
    _tail = _tail.then((_) async {
      try {
        await _prefs?.setString(key, value);
      } catch (_) {/* Optional, never block the diary. */}
    });
  }

  Future<void> get flushed => _tail;
}

import 'package:shared_preferences/shared_preferences.dart';

/// The only persisted companion datum besides the user's mode: an explicit
/// device-wide "quiet until" preference. No event history or account identifier.
class FrogQuietPreference {
  FrogQuietPreference({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static const key = 'frog.companion.quietUntil.v1';
  final DateTime Function() _now;
  Future<Duration> remaining() async {
    final value = (await SharedPreferences.getInstance()).get(key);
    if (value is! int) return Duration.zero;
    final ms = value - _now().millisecondsSinceEpoch;
    if (ms <= 0 || ms > const Duration(minutes: 10).inMilliseconds)
      return Duration.zero;
    return Duration(milliseconds: ms);
  }

  Future<void> save(Duration duration) async {
    final until = _now().add(duration).millisecondsSinceEpoch;
    await (await SharedPreferences.getInstance()).setInt(key, until);
  }
}

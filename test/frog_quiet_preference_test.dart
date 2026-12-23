import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/frog_guide/companion/behavior.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/companion/local_behaviors.dart';
import 'package:meshup_app/features/frog_guide/companion/quiet_preference.dart';

void main() {
  test(
      'ten-minute explicit hush survives fresh director and expires; no journal',
      () async {
    SharedPreferences.setMockInitialValues({});
    var wall = DateTime.utc(2026, 3, 5, 15);
    var uptime = Duration.zero;
    final prefs = FrogQuietPreference(now: () => wall);
    Future<void>? pending;
    final before = FrogDirector(
        modules: const [diaryBehavior],
        writeHush: (v) => pending = prefs.save(v));
    before.hush();
    await pending!;
    final storage = await SharedPreferences.getInstance();
    expect(storage.getKeys(), {FrogQuietPreference.key});
    wall = wall.add(const Duration(minutes: 2));
    final after = FrogDirector(
        modules: const [diaryBehavior],
        random: Random(1),
        readHush: prefs.remaining,
        now: () => uptime);
    const e = (place: FrogPlace.homework, cue: FrogCue.homework);
    expect(await after.choose(e, () => true), isNull);
    uptime = const Duration(minutes: 7, seconds: 59);
    expect(await after.choose(e, () => true), isNull);
    uptime += const Duration(seconds: 1);
    expect(await after.choose(e, () => true), isNotNull);
    expect(storage.getKeys(), {FrogQuietPreference.key});
    await storage.setInt(FrogQuietPreference.key,
        wall.add(const Duration(days: 3)).millisecondsSinceEpoch);
    expect(await prefs.remaining(), Duration.zero);
  });
}

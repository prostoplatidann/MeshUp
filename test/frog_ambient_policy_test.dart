import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/frog_guide/companion/ambient_policy.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';

void main() {
  test(
    'safe perch change forgets sensor pose but preserves the quiet deadline',
    () {
      var at = Duration.zero;
      final p = FrogAmbientPolicy(now: () => at, random: Random(42));
      final initial = p.update(place: FrogPlace.reader);
      var d = p.update(
        place: FrogPlace.reader,
        mediaActive: true,
        mediaReactions: true,
      );

      expect(d.gesture, FrogGesture.music);
      p.forgetEnvironment();
      d = p.update(place: FrogPlace.schedule, landscape: true);
      expect(d.gesture, FrogGesture.idle);
      expect(d.nextCheck, initial.nextCheck - at);
      at += const Duration(seconds: 1);
      expect(
        p.update(place: FrogPlace.schedule, landscape: true).gesture,
        FrogGesture.idle,
      );
    },
  );
  test(
    'quiet autonomous poses change only on bounded deadlines, not navigation',
    () {
      var at = Duration.zero;
      final p = FrogAmbientPolicy(now: () => at, random: Random(4));
      final first = p.update(place: FrogPlace.schedule);
      expect(first.gesture, FrogGesture.idle);
      expect(first.presence, FrogAmbientPresence.present);
      expect(first.nextCheck.inSeconds, inInclusiveRange(8, 18));
      at += const Duration(seconds: 5);
      final moved = p.update(place: FrogPlace.homework, lively: false);
      expect(moved.gesture, first.gesture);
      expect(moved.nextCheck, first.nextCheck - const Duration(seconds: 5));
      at += moved.nextCheck;
      final quiet = p.update(place: FrogPlace.reader, lively: false);
      expect(quiet.gesture, FrogGesture.rest);
      expect(quiet.nextCheck.inSeconds, greaterThan(60));
      expect(p.update(place: FrogPlace.schedule).gesture, quiet.gesture);
    },
  );
  test('lively hops every 8–18 seconds, with a short settled interval', () {
    var at = Duration.zero;
    final p = FrogAmbientPolicy(now: () => at, random: Random(11));
    var d = p.update(place: FrogPlace.homework);
    at += d.nextCheck;
    d = p.update(place: FrogPlace.homework);
    expect(d.gesture, FrogGesture.hop);
    for (var i = 0; i < 5; i++) {
      final last = at;
      at += d.nextCheck;
      d = p.update(place: FrogPlace.homework);
      expect(d.gesture, anyOf(FrogGesture.idle, FrogGesture.rest));
      at += d.nextCheck;
      d = p.update(place: FrogPlace.homework);
      expect(d.gesture, FrogGesture.hop);
      expect((at - last).inSeconds, inInclusiveRange(8, 18));
    }
  });
  test('lively flag changes cadence, not initial pose or speech budgets', () {
    final lively = FrogAmbientPolicy(
      now: () => Duration.zero,
      random: Random(4),
    );
    final calm = FrogAmbientPolicy(now: () => Duration.zero, random: Random(4));
    final l = lively.update(place: FrogPlace.schedule);
    final c = calm.update(place: FrogPlace.schedule, lively: false);
    expect(c.gesture, l.gesture);
    expect(c.nextCheck, greaterThan(l.nextCheck));
    expect(c.nextCheck.inSeconds, inInclusiveRange(90, 150));
  });
  test(
    'autonomous depart, absence, arrival and idle: no chase on late wake',
    () {
      var at = Duration.zero;
      final p = FrogAmbientPolicy(now: () => at, random: Random(8));
      var decision = p.update(place: FrogPlace.schedule);
      for (var i = 0;
          i < 60 && decision.presence == FrogAmbientPresence.present;
          i++) {
        expect(decision.nextCheck, greaterThan(Duration.zero));
        at += decision.nextCheck;
        decision = p.update(place: FrogPlace.schedule);
      }
      expect(at.inSeconds, greaterThanOrEqualTo(240));
      expect(decision.presence, FrogAmbientPresence.departing);
      expect(decision.gesture, FrogGesture.depart);
      at += const Duration(minutes: 20); // only one transition on a late wake
      decision = p.update(place: FrogPlace.homework);
      expect(decision.presence, FrogAmbientPresence.away);
      expect(decision.visible, isFalse);
      expect(decision.nextCheck.inSeconds, inInclusiveRange(35, 75));
      at += decision.nextCheck;
      decision = p.update(place: FrogPlace.grades);
      expect(decision.presence, FrogAmbientPresence.returning);
      expect(decision.gesture, FrogGesture.arrive);
      at += decision.nextCheck;
      decision = p.update(place: FrogPlace.grades);
      expect(decision.presence, FrogAmbientPresence.present);
      expect(decision.gesture, FrogGesture.idle);
    },
  );
  test(
      'rotation: first measurement neutral, bounce cancels, stable change bounded',
      () {
    var at = Duration.zero;
    final p = FrogAmbientPolicy(now: () => at, random: Random(5));
    FrogAmbientDecision read(bool landscape) =>
        p.update(place: FrogPlace.schedule, landscape: landscape);
    expect(read(false).gesture, FrogGesture.idle);
    at += const Duration(seconds: 1);
    expect(read(true).gesture, FrogGesture.idle);
    at += const Duration(milliseconds: 200);
    expect(read(false).gesture, FrogGesture.idle);
    at += const Duration(seconds: 1);
    expect(read(false).gesture, FrogGesture.idle);
    final changed = read(true);
    expect(changed.nextCheck, const Duration(milliseconds: 600));
    at += changed.nextCheck;
    final rotated = read(true);
    expect(rotated.gesture, FrogGesture.surprised);
    expect(rotated.nextCheck, const Duration(milliseconds: 1400));
    at += rotated.nextCheck;
    expect(read(true).gesture, isNot(FrogGesture.surprised));
    final quick = read(false);
    expect(quick.gesture, isNot(FrogGesture.stretch));
    expect(quick.nextCheck.inSeconds, greaterThanOrEqualTo(2));
  });
  test('late rotation and pause never play an offscreen orientation event', () {
    var at = Duration.zero;
    final p = FrogAmbientPolicy(now: () => at, random: Random(5));
    p.update(place: FrogPlace.schedule);
    final waiting = p.update(place: FrogPlace.schedule, landscape: true);
    expect(waiting.nextCheck, const Duration(milliseconds: 600));
    at += const Duration(seconds: 8);
    expect(
      p.update(place: FrogPlace.schedule, landscape: true).gesture,
      anyOf(FrogGesture.idle, FrogGesture.rest, FrogGesture.hop),
    );
    p.pause();
    at += const Duration(hours: 1);
    expect(
      p.update(place: FrogPlace.schedule, landscape: false).gesture,
      FrogGesture.idle,
    );
  });
  test(
    'media is a current opt-in level and restores after wake; no random music',
    () {
      var at = Duration.zero;
      final p = FrogAmbientPolicy(now: () => at, random: Random(7));
      FrogAmbientDecision read(bool active, bool enabled) => p.update(
            place: FrogPlace.schedule,
            mediaActive: active,
            mediaReactions: enabled,
          );
      expect(read(true, false).gesture, FrogGesture.idle);
      expect(read(true, true).gesture, FrogGesture.music);
      at += const Duration(minutes: 10);
      expect(read(true, true).gesture, FrogGesture.music);
      p.wake();
      expect(read(true, true).gesture, FrogGesture.music);
      expect(read(false, true).gesture, isNot(FrogGesture.music));
      expect(read(true, false).gesture, isNot(FrogGesture.music));
    },
  );
  test(
    'only actual book content permits reading, never random on other tabs',
    () {
      var at = Duration.zero;
      final p = FrogAmbientPolicy(now: () => at, random: Random(9));
      expect(
        p.update(place: FrogPlace.reader, reading: true).gesture,
        FrogGesture.read,
      );
      expect(
        p.update(place: FrogPlace.reader, reading: false).gesture,
        isNot(FrogGesture.read),
      );
      for (var i = 0; i < 60; i++) {
        final d = p.update(place: FrogPlace.schedule, reading: true);
        expect(d.gesture, isNot(FrogGesture.read));
        expect(d.gesture, isNot(FrogGesture.music));
        at += d.nextCheck;
      }
    },
  );
}

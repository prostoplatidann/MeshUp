import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/frog_guide/companion/ambient_policy.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';

void main() {
  test('safe perch change forgets sensor pose but preserves the quiet deadline',
      () {
    var at = Duration.zero;
    final p = FrogAmbientPolicy(now: () => at, random: Random(42));
    final initial = p.update(place: FrogPlace.reader);
    var d = p.update(
        place: FrogPlace.reader, mediaActive: true, mediaReactions: true);
    at += d.nextCheck;
    d = p.update(
        place: FrogPlace.reader, mediaActive: true, mediaReactions: true);
    expect(d.gesture, FrogGesture.music);
    p.forgetEnvironment();
    d = p.update(place: FrogPlace.schedule, landscape: true);
    expect(d.gesture, FrogGesture.idle);
    expect(d.nextCheck, initial.nextCheck - at);
    at += const Duration(seconds: 1);
    expect(p.update(place: FrogPlace.schedule, landscape: true).gesture,
        FrogGesture.idle);
  });
  test(
    'quiet autonomous poses change only on bounded deadlines, not navigation',
    () {
      var at = Duration.zero;
      final p = FrogAmbientPolicy(now: () => at, random: Random(4));
      final first = p.update(place: FrogPlace.schedule);
      expect(first.gesture, FrogGesture.idle);
      expect(first.presence, FrogAmbientPresence.present);
      expect(first.nextCheck.inSeconds, inInclusiveRange(8, 15));
      at += const Duration(seconds: 5);
      final moved = p.update(place: FrogPlace.homework, lively: false);
      expect(moved.gesture, first.gesture);
      expect(moved.nextCheck, first.nextCheck - const Duration(seconds: 5));
      at += moved.nextCheck;
      final quiet = p.update(place: FrogPlace.reader, lively: false);
      expect(quiet.gesture, anyOf(FrogGesture.read, FrogGesture.rest));
      expect(quiet.nextCheck.inSeconds, greaterThan(60));
      expect(p.update(place: FrogPlace.schedule).gesture, quiet.gesture);
    },
  );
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
          i < 10 && decision.presence == FrogAmbientPresence.present;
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
    expect(quick.nextCheck.inSeconds, greaterThan(30));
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
      anyOf(FrogGesture.idle, FrogGesture.rest, FrogGesture.read),
    );
    p.pause();
    at += const Duration(hours: 1);
    expect(
      p.update(place: FrogPlace.schedule, landscape: false).gesture,
      FrogGesture.idle,
    );
  });
  test(
    'media pose requires opt-in and actual active signal; stops immediately',
    () {
      var at = Duration.zero;
      final p = FrogAmbientPolicy(now: () => at, random: Random(7));
      FrogAmbientDecision read(bool active, bool enabled) => p.update(
            place: FrogPlace.schedule,
            mediaActive: active,
            mediaReactions: enabled,
          );
      expect(read(true, false).gesture, FrogGesture.idle);
      final onset = read(true, true);
      expect(onset.gesture, FrogGesture.idle);
      expect(onset.nextCheck, const Duration(milliseconds: 850));
      at += onset.nextCheck;
      final playing = read(true, true);
      expect(playing.gesture, FrogGesture.music);
      expect(playing.nextCheck, const Duration(seconds: 16));
      at += const Duration(seconds: 2);
      expect(read(false, true).gesture, isNot(FrogGesture.music));
      expect(read(true, true).gesture, isNot(FrogGesture.music));
      expect(read(true, false).gesture, isNot(FrogGesture.music));
    },
  );
  test(
    'continuously active media is one finite pose, never a repeated loop',
    () {
      var at = Duration.zero;
      final p = FrogAmbientPolicy(now: () => at, random: Random(9));
      FrogAmbientDecision read() => p.update(
            place: FrogPlace.reader,
            mediaActive: true,
            mediaReactions: true,
          );
      final first = read();
      at += first.nextCheck;
      final music = read();
      expect(music.gesture, FrogGesture.music);
      at += music.nextCheck;
      final after = read();
      expect(after.gesture, isNot(FrogGesture.music));
      for (var i = 0; i < 8; i++) {
        final current = read();
        expect(current.gesture, isNot(FrogGesture.music));
        at += current.nextCheck;
      }
    },
  );
}

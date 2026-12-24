import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/frog_presence.dart';
import 'package:meshup_app/features/frog_guide/companion/ambient_policy.dart';
import 'package:meshup_app/features/frog_guide/companion/behavior.dart';
import 'package:meshup_app/features/frog_guide/companion/board.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/companion/local_behaviors.dart';

void main() {
  testWidgets(
    'explicit grade detail preempts active media and restores current level',
    (t) async {
      final origin = t.binding.clock.now();
      Duration now() => t.binding.clock.now().difference(origin);
      bool? active = true;
      int reads = 0;
      final board = FrogBoard(
        now: now,
        ambient: FrogAmbientPolicy(now: now, random: Random(1)),
        mediaProbe: () async {
          reads++;
          return active;
        },
      );
      final d = FrogDock(FrogPlace.grades, () => true, () {});
      final director = FrogDirector(modules: const [diaryBehavior], now: now);
      const mode = FrogLifeOptions(mediaReactions: true);
      board.engage(d, director, null, mode, false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump();
      expect(board.gesture, FrogGesture.music);
      board.interaction(FrogPlace.grades, FrogCue.gradeDetailJoy);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      expect(board.gesture, anyOf(FrogGesture.happyHop, FrogGesture.happy));
      await t.pump(const Duration(seconds: 5));
      await t.pump();
      expect(reads, greaterThan(1)); // occupied still probes
      await t.pump(const Duration(seconds: 5));
      await t.pump();
      expect(board.gesture, FrogGesture.music);
      active = null;
      await t.pump(const Duration(seconds: 5));
      await t.pump();
      expect(board.gesture, isNot(FrogGesture.music));
      board.dispose();
    },
  );
  testWidgets(
    'UI wake interrupts absence, grade off and speech off are independent',
    (t) async {
      final origin = t.binding.clock.now();
      Duration now() => t.binding.clock.now().difference(origin);
      final board = FrogBoard(
        now: now,
        ambient: FrogAmbientPolicy(now: now, random: Random(1)),
      );
      final d = FrogDock(FrogPlace.grades, () => true, () {});
      final director = FrogDirector(modules: const [diaryBehavior], now: now);
      const mode = FrogLifeOptions();
      board.engage(d, director, null, mode, false, speechAllowed: false);
      await t.pump();
      for (var i = 0; i < 430 && board.visible; i++) {
        await t.pump(const Duration(seconds: 1));
        await t.pump();
      }
      expect(board.visible, isFalse);
      board.interaction(FrogPlace.grades, FrogCue.gradeDetailWarm);
      expect(board.visible, isTrue);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      expect(board.gesture, FrogGesture.happy);
      expect(board.line, isNull);
      board.engage(
        d,
        director,
        null,
        mode.copyWith(gradeReactions: false),
        false,
      );
      board.interaction(FrogPlace.grades, FrogCue.gradeDetailSupport);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      expect(board.gesture, isNot(FrogGesture.sad));
      board.interrupt();
      expect(board.visible, isFalse);
      board.dispose();
    },
  );
}

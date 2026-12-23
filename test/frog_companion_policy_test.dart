import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/companion/behavior.dart';
import 'package:meshup_app/features/frog_guide/companion/local_behaviors.dart';
import 'package:meshup_app/core/models/app_settings.dart';

class _Plug implements FrogBehavior {
  _Plug(this.fn);
  final FutureOr<List<FrogLine>> Function(FrogEvent) fn;
  @override
  FutureOr<List<FrogLine>> propose(FrogEvent e) => fn(e);
}

class _FastTimeout extends FrogTiming {
  const _FastTimeout();
  @override
  Duration get providerTimeout => const Duration(milliseconds: 5);
}

void main() {
  test('slow optional provider expires, then local fallback wins', () async {
    final pending = Completer<List<FrogLine>>();
    final d = FrogDirector(
      timing: const _FastTimeout(),
      modules: [_Plug((_) => pending.future), diaryBehavior],
    );
    final line = await d.choose((
      place: FrogPlace.grades,
      cue: FrogCue.gradeJoy,
    ), () => true);
    expect(line, isNotNull);
    pending.complete(const [FrogLine('late', FrogGesture.peek)]);
    expect(line!.text, isNot('late'));
  });
  test('idle hush restores once and expires monotonically', () async {
    var now = Duration.zero;
    var reads = 0;
    final d = FrogDirector(
      modules: const [],
      now: () => now,
      readHush: () async {
        reads++;
        return const Duration(minutes: 5);
      },
    );
    expect(await d.remainingHush(), const Duration(minutes: 5));
    now += const Duration(minutes: 3);
    expect(await d.remainingHush(), const Duration(minutes: 2));
    now += const Duration(minutes: 2);
    expect(await d.remainingHush(), Duration.zero);
    expect(reads, 1);
    d.hush();
    expect(await d.remainingHush(), const Duration(minutes: 10));
  });
  test('missing mode upgrades to companion; both quiet modes survive export, parsing and copy', () {
    expect(AppSettings.fromJson({}).frogPresence, FrogPresence.companion);
    expect(FrogPresence.decode('future-mode'), FrogPresence.off);
    for (final x in FrogPresence.values) {
      final s = const AppSettings().copyWith(frogPresence: x);
      expect(
        AppSettings.fromJson(s.toJson())
            .copyWith(showNavLabels: false)
            .frogPresence,
        x,
      );
    }
  });
  test('cross-screen cooldown, per-cue cooldown and a rolling two-per-ten-minute budget', () async {
    var t = Duration.zero;
    final d = FrogDirector(
      modules: const [timetableBehavior, diaryBehavior, connectionBehavior],
      now: () => t,
    );
    Future<FrogLine?> show(FrogCue c) =>
        d.choose((place: FrogPlace.schedule, cue: c), () => true);
    expect(await show(FrogCue.lessons), isNotNull);
    expect(await show(FrogCue.homework), isNull);
    t = const Duration(seconds: 90);
    expect(await show(FrogCue.homework), isNotNull);
    t = const Duration(seconds: 180);
    expect(await show(FrogCue.grades), isNull);
    t = const Duration(minutes: 8);
    expect(await show(FrogCue.vacation), isNull);
    t = const Duration(minutes: 10);
    expect(await show(FrogCue.vacation), isNotNull);
    d.hush();
    t += const Duration(minutes: 9, seconds: 59);
    expect(await show(FrogCue.weekend), isNull);
    t += const Duration(seconds: 1);
    expect(await show(FrogCue.weekend), isNotNull);
  });
  test('grade cooldown spans emotional categories; generic snapshots never qualify in board', () async {
    var at = Duration.zero;
    final d = FrogDirector(modules: const [diaryBehavior], now: () => at);
    Future<FrogLine?> show(FrogCue c) =>
        d.choose((place: FrogPlace.grades, cue: c), () => true);
    expect(FrogCue.gradeJoy.isGradeReaction, isTrue);
    expect(FrogCue.gradeJoy.isActualReaction, isTrue);
    expect(FrogCue.gradeListGrew.isActualReaction, isFalse);
    for (final cue in [
      FrogCue.grades,
      FrogCue.homework,
      FrogCue.lessons,
      FrogCue.calendar,
    ]) {
      expect(cue.isActualReaction, isFalse);
      expect(cue.isGradeReaction, isFalse);
    }
    expect(FrogCue.calculatorOpened.isActualReaction, isTrue);
    expect(FrogCue.lessonOpened.isActualReaction, isTrue);
    expect(await show(FrogCue.gradeJoy), isNotNull);
    at += const Duration(minutes: 2);
    expect(await show(FrogCue.gradeSupport), isNull);
    at += const Duration(minutes: 2);
    expect(await show(FrogCue.gradeSupport), isNotNull);
  });
  test('rotate the lines for one cue instead of repeating a joke', () async {
    var t = Duration.zero;
    final d = FrogDirector(
      modules: const [timetableBehavior],
      now: () => t,
      random: Random(2),
    );
    const e = (place: FrogPlace.schedule, cue: FrogCue.vacation);
    final texts = <String>{};
    for (int i = 0; i < 3; i++) {
      texts.add((await d.choose(e, () => true))!.text);
      t += const Duration(minutes: 12);
    }
    expect(texts.length, 3);
  });
  test(
    'pending optional provider cannot publish after its context was revoked',
    () async {
      final delayed = Completer<List<FrogLine>>();
      var valid = true;
      final d = FrogDirector(modules: [_Plug((_) => delayed.future)]);
      const e = (place: FrogPlace.homework, cue: FrogCue.homework);
      final result = d.choose(e, () => valid);
      valid = false;
      delayed.complete(const [FrogLine('пример', FrogGesture.peek)]);
      expect(await result, isNull);
      expect(d.eligible(e.cue), isTrue);
    },
  );
  test('module failure falls back; attached capability is lookup-only and never called by choose', () async {
    int taps = 0;
    final d = FrogDirector(
      modules: [
        _Plug((_) => throw StateError('offline')),
        _Plug(
          (_) => const [
            FrogLine('локальный пример', FrogGesture.peek, invite: 'sample'),
          ],
        ),
      ],
      capabilities: {'sample': FrogCapability('Открыть', () => taps++)},
    );
    final line = (await d.choose((
      place: FrogPlace.grades,
      cue: FrogCue.grades,
    ), () => true))!;
    expect(taps, 0);
    expect(d.invitation(line)!.label, 'Открыть');
    expect(taps, 0);
  });
  test('each allowed signal has more than one local line and a finite named gesture', () async {
    for (final cue in FrogCue.values) {
      final e = (place: FrogPlace.schedule, cue: cue);
      final all = [
        ...timetableBehavior.propose(e),
        ...diaryBehavior.propose(e),
        ...connectionBehavior.propose(e),
      ];
      expect(
        all.map((l) => l.text).toSet().length,
        greaterThanOrEqualTo(2),
        reason: cue.name,
      );
      expect(
        all.every(
          (l) =>
              l.invite == null &&
              l.text.trim().isNotEmpty &&
              !l.text.toLowerCase().contains('ква'),
        ),
        isTrue,
      );
    }
  });
}

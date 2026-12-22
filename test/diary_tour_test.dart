import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/frog_guide/controller.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/motion.dart';
import 'package:meshup_app/features/frog_guide/sprite_player.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'all 16 local poses decode at the same pivot-compatible canvas size',
      (t) async {
    await t.runAsync(() async {
      for (final name in frogFrames) {
        final bytes =
            await rootBundle.load('assets/frog_guide/frames/$name.png');
        final codec = await ui.instantiateImageCodec(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
        final image = (await codec.getNextFrame()).image;
        expect([image.width, image.height], [384, 384]);
        image.dispose();
        codec.dispose();
      }
    });
  });
  test(
      'jump changes direction, keeps a visible arc and returns to the exact intended pivot',
      () {
    const a = Offset(50, 130), b = Offset(230, 110);
    for (final pair in [(a, b), (b, a)]) {
      expect(FrogMotion.at(pair.$1, pair.$2, 0).foot, pair.$1);
      expect(FrogMotion.at(pair.$1, pair.$2, 1).foot, pair.$2);
      expect(FrogMotion.at(pair.$1, pair.$2, .5).foot.dy, lessThan(105));
    }
    for (final safe in [
      const Rect.fromLTWH(8, 24, 304, 495),
      const Rect.fromLTWH(8, 8, 303, 192)
    ]) {
      for (final y in [safe.top + 5, safe.center.dy - 10, safe.bottom - 30]) {
        final t = Rect.fromLTWH(safe.center.dx - 30, y, 60, 24);
        final p = GuideLayout.place(safe, t)!;
        expect(p.bubble.overlaps(t), isFalse);
        expect(safe.contains(p.bubble.center), isTrue);
      }
    }
  });
  for (final reduced in [true, false]) {
    testWidgets(
        'live target, skip, reroute, protected overlay, keyboard and reduced motion $reduced',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(340, 620);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final nav = GlobalKey<NavigatorState>();
      final trigger = GlobalKey();
      final r = FrogRoutes();
      bool enabled = true, visible = true;
      int taps = 0;
      double keyboard = 0;
      late StateSetter rebuild;
      await t.pumpWidget(StatefulBuilder(builder: (c, set) {
        rebuild = set;
        return MaterialApp(
            navigatorKey: nav,
            navigatorObservers: [r],
            builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                    disableAnimations: reduced,
                    textScaler: const TextScaler.linear(1.7),
                    viewInsets: EdgeInsets.only(bottom: keyboard)),
                child: FrogHost(
                    enabled: enabled,
                    demo: false,
                    routes: r,
                    version: '1',
                    child: child!)),
            home: Scaffold(
                body: Builder(
                    key: trigger,
                    builder: (c) => Column(children: [
                          const Spacer(),
                          if (visible)
                            FrogTarget('navigation.schedule',
                                child: TextButton(
                                    onPressed: () {
                                      taps++;
                                      FrogScope.act(c, 'navigation.schedule');
                                    },
                                    child: const Text('REAL'))),
                        ]))));
      }));
      await t.pump();
      final context = trigger.currentContext!;
      final g = FrogScope.read(context)!;
      await t.runAsync(() => FrogSprite.warm(context));
      await t.pump();
      await g.automatic(readNotes: () async => '');
      Future<void> land() async {
        for (final d in [1, 1, 16, 700, 25]) {
          await t.pump(Duration(milliseconds: d));
        }
      }

      await land();
      expect(find.text('Привет! Показать, что здесь есть?'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      await t.tap(find.text('Показать'));
      await land();
      final real = t.getRect(find.text('REAL')),
          bubble = t.getRect(find.byKey(const ValueKey('frog-bubble')));
      expect(real.overlaps(bubble), isFalse);
      expect(g.step.id, 'goSchedule');
      if (!reduced) {
        rebuild(() => keyboard = 55);
        await t.pump();
        await t.pump(const Duration(milliseconds: 90));
      }
      await t.tap(find.text('REAL'));
      await land();
      expect(taps, 1);
      expect(g.step.id, 'lesson');
      // Missing target is bounded. An unrelated modal never shows or advances the overlay.
      nav.currentState!.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('External'))));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('frog-bubble')), findsNothing);
      await t.pump(const Duration(seconds: 3));
      expect(g.step.id, 'lesson');
      nav.currentState!.pop();
      await land();
      if (!reduced) {
        await t.pump(const Duration(seconds: 2));
        expect(g.step.id,
            'lesson'); // A raised keyboard pauses the missing-target timeout.
        rebuild(() => keyboard = 0);
        await land();
      }
      await t.pump(const Duration(milliseconds: 1500));
      await t.pump();
      expect(g.step.id, isNot('lesson'));
      rebuild(() => enabled = false);
      await t.pump();
      await t.pump();
      expect(g.phase, FrogPhase.hidden);
      await t.pump(const Duration(seconds: 5));
      expect(t.binding.transientCallbackCount, 0);
      rebuild(() {
        enabled = true;
        visible = false;
        keyboard = 0;
      });
      await t.pump();
      await g.manual('intro');
      await land();
      await t.pump(const Duration(milliseconds: 1500));
      await t.pump();
      expect(g.step.id, 'lesson');
      await t.pumpWidget(const SizedBox());
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }
}

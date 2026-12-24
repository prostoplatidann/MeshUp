import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/frog_presence.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/frog_guide/companion/ambient_policy.dart';
import 'package:meshup_app/features/frog_guide/companion/behavior.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/companion/lane.dart';
import 'package:meshup_app/features/frog_guide/companion/local_behaviors.dart';
import 'package:meshup_app/features/frog_guide/companion/scene.dart';
import 'package:meshup_app/state/app_controller.dart';

class _Host {
  _Host(this.t);
  final WidgetTester t;
  final ctrl = AppController(),
      routes = FrogRoutes(),
      nav = GlobalKey<NavigatorState>();
  late final origin = t.binding.clock.now();
  Duration now() => t.binding.clock.now().difference(origin);
  late final policy = FrogAmbientPolicy(now: now, random: Random(11));
  late final director = FrogDirector(
      modules: const [timetableBehavior, diaryBehavior],
      now: now,
      random: Random(19));
  late StateSetter update;
  var options = const FrogLifeOptions(reduceMotion: true);
  bool enabled = true, activeMedia = false;
  int reads = 0;
  Completer<bool?>? pending;
  FrogPlace place = FrogPlace.homework;
  late BuildContext entry;
  Future<bool?> probe() async {
    reads++;
    return pending == null ? activeMedia : await pending!.future;
  }

  FrogGesture? get gesture {
    if (!entry.mounted) return null;
    final b = FrogScope.maybeOf(entry)?.board;
    // This small synthetic fixture has NO real card surface to paint on:
    // inspect the policy, while actual painting is covered on real HomeShell.
    return b?.visible == true ? b!.gesture : null;
  }

  Future<void> start() async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 800);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(StatefulBuilder(builder: (c, s) {
      update = s;
      return MaterialApp(
          navigatorKey: nav,
          navigatorObservers: [routes],
          builder: (c, child) => FrogHost(
              routes: routes,
              enabled: enabled,
              companionEnabled: enabled,
              demo: true,
              version: 'test',
              director: director,
              ambientPolicy: policy,
              mediaProbe: probe,
              now: now,
              lifeOptions: options,
              child: child!),
          home: Scaffold(
              body: Column(children: [
            FrogCaption(place: place),
            Builder(builder: (c) {
              entry = c;
              return SizedBox(
                  height: 52, child: FrogMomentLane(ctrl: ctrl, place: place));
            }),
            TextButton(
                onPressed: () {
                  FrogScope.act(entry, 'calculator.open');
                },
                child: const Text('Расчёт')),
            TextButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                      context: entry,
                      routeSettings:
                          const RouteSettings(name: FrogRoutes.lesson),
                      builder: (_) => const Text('Синтетическая карточка'));
                },
                child: const Text('Урок')),
          ])));
    }));
    await settle();
    expect(gesture, isNotNull);
  }

  Future<void> settle() async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    await t.pump();
  }

  Future<void> wait(int ms) async {
    await t.pump(Duration(milliseconds: ms));
    await t.pump();
  }

  Future<void> done() async {
    await t.pumpWidget(const SizedBox());
    await t.pump();
    ctrl.dispose();
  }
}

void main() {
  testWidgets(
      'foreground boolean is opt-in; its pose ends; background and late native result cannot wake the actor',
      (t) async {
    final h = _Host(t);
    await h.start();
    await h.wait(2000);
    expect(h.reads, 0);
    h.activeMedia = true;
    h.update(() => h.options = h.options.copyWith(mediaReactions: true));
    await h.settle();
    await h.wait(510);
    await h.wait(860);
    expect(h.reads, 1);
    expect(h.gesture, FrogGesture.music);
    expect(find.byType(FrogScene), findsNothing);
    h.update(() => h.options = h.options.copyWith(mediaReactions: false));
    await h.settle();
    expect(h.gesture, isNot(FrogGesture.music));
    final count = h.reads;
    await h.wait(21000);
    expect(h.reads, count);
    h.pending = Completer<bool?>();
    h.update(() => h.options = h.options.copyWith(mediaReactions: true));
    await h.settle();
    await h.wait(510);
    expect(h.reads, count + 1);
    final board = FrogScope.maybeOf(h.entry)!.board!;
    // Android loses focus before stopping the frame clock. Check cancellation
    // both before the last paint and while there are no frames to paint.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(board.visible, false);
    await h.settle();
    expect(h.gesture, isNull);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(board.visible, false);
    await h.settle();
    h.pending!.complete(true);
    await h.wait(100000);
    expect(h.gesture, isNull);
    expect(h.reads, count + 1);
    h.update(() => h.enabled = false);
    await h.settle();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await h.settle();
    await h.wait(300000);
    expect(h.reads, count + 1);
    expect(h.gesture, isNull);
    await h.done();
  });
  testWidgets(
      'real orientation resize is not first layout and one genuine turn is debounced',
      (t) async {
    final h = _Host(t);
    await h.start();
    await h.wait(1600);
    expect(h.gesture, FrogGesture.idle);
    expect(h.reads, 0);
    t.view.physicalSize = const Size(800, 390);
    await h.settle();
    await h.wait(400);
    expect(h.gesture, FrogGesture.idle);
    await h.wait(260);
    expect(h.gesture, FrogGesture.surprised);
    await h.wait(1600);
    expect(h.gesture, isNot(FrogGesture.surprised));
    expect(find.byType(FrogScene), findsNothing);
    h.update(() => h.options = h.options.copyWith(quiet: true));
    await h.settle();
    t.view.physicalSize = const Size(390, 800);
    await h.settle();
    await h.wait(250000);
    expect(h.gesture, FrogGesture.idle);
    expect(h.reads, 0);
    await h.done();
  });
  testWidgets(
      'host paints autonomous activities, gives the header back, then returns without a tap',
      (t) async {
    final h = _Host(t);
    await h.start();
    final poses = <FrogGesture?>{h.gesture};
    bool left = false, returned = false;
    for (int i = 0; i < 510; i++) {
      await h.wait(1000);
      final g = h.gesture;
      poses.add(g);
      if (g == null)
        left = true;
      else if (left) {
        returned = true;
        break;
      }
    }
    expect(
        poses.any((g) => g == FrogGesture.read || g == FrogGesture.rest), true);
    expect(left, true);
    expect(returned, true);
    expect(h.reads, 0);
    expect(find.byType(FrogScene), findsNothing);
    await h.done();
  });
  testWidgets(
      'actual safe calculator action emits once; a private route interrupts without a replay',
      (t) async {
    final h = _Host(t)..place = FrogPlace.grades;
    await h.start();
    await h.wait(2500);
    expect(find.byType(FrogScene), findsNothing);
    await t.tap(find.text('Расчёт'));
    await h.wait(2250);
    expect(find.byType(FrogScene), findsOneWidget);
    final scene = t.widget<FrogScene>(find.byType(FrogScene));
    expect(scene.line.text, isNotEmpty);
    await t.tap(find.text('Урок'));
    await t.pumpAndSettle();
    expect(h.gesture, isNull);
    expect(find.byType(FrogScene), findsNothing);
    h.nav.currentState!.pop();
    await t.pumpAndSettle();
    await h.wait(3000);
    expect(find.byType(FrogScene), findsNothing);
    await h.done();
  });
  testWidgets(
      'only a completed lesson return may surface a response; a covered card stays quiet',
      (t) async {
    final h = _Host(t)..place = FrogPlace.schedule;
    await h.start();
    await t.tap(find.text('Урок'));
    await t.pumpAndSettle();
    expect(h.gesture, isNull);
    await h.wait(3000);
    expect(find.byType(FrogScene), findsNothing);
    h.nav.currentState!.pop();
    await t.pump();
    expect(h.gesture, isNull);
    await t.pumpAndSettle();
    await h.settle();
    await h.wait(2250);
    expect(find.byType(FrogScene), findsOneWidget);
    await h.done();
  });
}

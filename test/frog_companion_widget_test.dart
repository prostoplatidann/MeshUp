import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/frog_guide/companion/actor.dart';
import 'package:meshup_app/features/frog_guide/companion/behavior.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/companion/lane.dart';
import 'package:meshup_app/features/frog_guide/companion/scene.dart';
import 'package:meshup_app/state/app_controller.dart';

class _Recorder implements FrogBehavior {
  final seen = <FrogEvent>[];
  @override
  List<FrogLine> propose(FrogEvent e) {
    seen.add(e);
    return [FrogLine(e.cue.name, FrogGesture.hop, invite: 'local')];
  }
}

class _State extends AppController {
  bool loading = false, offline = false;
  @override
  bool get isLoading => loading;
  @override
  bool get isOfflineBanner => offline;
}

class _Fixture {
  final model = _State(), observer = FrogRoutes(), recorder = _Recorder();
  final key = GlobalKey<NavigatorState>();
  late StateSetter update;
  late FrogDirector director;
  late BuildContext context;
  var enabled = true,
      ambient = true,
      reduced = false,
      accessible = false,
      keyboard = false;
  var place = FrogPlace.homework;
  int actions = 0;
  _Fixture(WidgetTester t) {
    final origin = t.binding.clock.now();
    director = FrogDirector(
        modules: [recorder],
        now: () => t.binding.clock.now().difference(origin),
        random: Random(1),
        capabilities: {
          'local': FrogCapability('Тестовое действие', () => actions++)
        });
  }
  Future<void> start(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(StatefulBuilder(builder: (c, s) {
      update = s;
      return MaterialApp(
          navigatorKey: key,
          navigatorObservers: [observer],
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                  disableAnimations: reduced,
                  accessibleNavigation: accessible,
                  viewInsets: EdgeInsets.only(bottom: keyboard ? 240 : 0)),
              child: FrogHost(
                  routes: observer,
                  enabled: enabled,
                  companionEnabled: ambient,
                  director: director,
                  demo: true,
                  version: 'synthetic',
                  child: child!)),
          home: Scaffold(
              body: Column(children: [
            const Spacer(),
            FrogCaption(place: place),
            Builder(builder: (c) {
              context = c;
              return FrogMomentLane(ctrl: model, place: place);
            })
          ])));
    }));
    await t.pump();
    await t.pump(const Duration(milliseconds: 10));
  }

  Future<void> wait(WidgetTester t, [int ms = 2300]) async {
    await t.pump(Duration(milliseconds: ms));
    await t.pump();
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump();
    model.dispose();
  }
}

void main() {
  testWidgets(
      'short loading is silent; long error has a distinct reaction; optional action is tap-only, single-shot',
      (t) async {
    final f = _Fixture(t);
    await f.start(t);
    f.update(() => f.model.loading = true);
    await t.pump();
    await f.wait(t, 1500);
    expect(f.recorder.seen, isEmpty);
    f.update(() {
      f.model.loading = false;
      f.model.offline = true;
    });
    await t.pump();
    await f.wait(t, 3600);
    expect(f.recorder.seen.single.cue, FrogCue.unavailable);
    expect(f.actions, 0);
    expect(find.text('unavailable'), findsOneWidget);
    await t.tap(find.text('Тестовое действие'));
    await t.pump();
    expect(f.actions, 1);
    expect(find.byType(FrogScene), findsNothing);
    f.update(() => f.place = FrogPlace.grades);
    await t.pump();
    await f.wait(t, 70000);
    expect(f.recorder.seen.length, 1);
    await f.finish(t);
  });
  testWidgets(
      'long loading, settled sprite; reduced motion uses one still and accessible mode has no automatic expiry',
      (t) async {
    final f = _Fixture(t)
      ..reduced = true
      ..accessible = true;
    f.model.loading = true;
    await f.start(t);
    await f.wait(t, 3600);
    expect(f.recorder.seen.single.cue, FrogCue.waiting);
    expect(find.byType(FrogScene), findsOneWidget);
    expect(FrogScope.maybeOf(f.context)!.board!.accessible, isTrue);
    expect(find.byKey(const ValueKey('frog.world.art')), findsNothing,
        reason:
            'a policy fixture without an actual card must not paint an artificial perch');
    await f.wait(t, 20000);
    expect(find.byType(FrogScene), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
    await t.tap(find.byTooltip('Скрыть лягушку на 10 минут'));
    await t.pump();
    expect(find.byType(FrogScene), findsNothing);
    await f.finish(t);
  });
  testWidgets(
      'background, root replacement, keyboard, disabled gate and private modal never publish delayed events',
      (t) async {
    final f = _Fixture(t);
    await f.start(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    await f.wait(t, 5000);
    expect(f.recorder.seen, isEmpty);
    expect(find.byType(FrogActor), findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    f.update(() => f.keyboard = true);
    await t.pump();
    await f.wait(t, 5000);
    expect(f.recorder.seen, isEmpty);
    f.update(() => f.keyboard = false);
    await t.pump();
    unawaited(f.key.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('private')))));
    await t.pumpAndSettle();
    await f.wait(t, 5000);
    expect(f.recorder.seen, isEmpty);
    f.key.currentState!.pop();
    await t.pumpAndSettle();
    f.update(() => f.enabled = false);
    await t.pump();
    await f.wait(t, 5000);
    expect(f.recorder.seen, isEmpty);
    f.update(() {
      f.enabled = true;
      f.ambient = false;
    });
    await t.pump();
    await f.wait(t, 5000);
    expect(f.recorder.seen, isEmpty);
    expect(t.binding.transientCallbackCount, 0);
    await f.finish(t);
  });
  testWidgets(
      'manual guide interrupts the actual waiting encounter, and off suppresses a visible cameo',
      (t) async {
    final f = _Fixture(t);
    await f.start(t);
    f.update(() => f.model.offline = true);
    await t.pump();
    final g = FrogScope.read(f.context)!;
    await g.manual('intro');
    await t.pump();
    await f.wait(t, 4600);
    expect(f.recorder.seen, isEmpty);
    expect(find.byType(FrogScene), findsNothing);
    g.pause();
    await t.pump();
    await f.wait(t, 3600);
    expect(find.byType(FrogScene), findsOneWidget);
    f.update(() => f.ambient = false);
    await t.pump();
    await f.wait(t, 12000);
    expect(find.byType(FrogScene), findsNothing);
    expect(t.binding.transientCallbackCount, 0);
    await f.finish(t);
  });
}

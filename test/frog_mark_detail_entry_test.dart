import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/frog_guide/companion/body.dart';
import 'package:meshup_app/features/frog_guide/companion/world.dart';
import 'package:meshup_app/features/frog_guide/companion/behavior.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/frog_guide/companion/lane.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/widgets/mark_badge.dart';
import 'package:meshup_app/ui/widgets/mark_detail_sheet.dart';

class _Controller extends AppController {
  AppSettings prefs = const AppSettings();
  bool locked = false;
  @override
  AppSettings get settings => prefs;
  @override
  bool get isAuthenticated => true;
  @override
  bool get isAppLocked => locked;
  @override
  Future<MarkDetails?> loadMarkDetails(MarkItem mark) async => null;
  void lock(bool value) {
    locked = value;
    notifyListeners();
  }

  void disable() {
    prefs = prefs.copyWith(
      frogLife: prefs.frogLife.copyWith(gradeReactions: false),
    );
    notifyListeners();
  }
}

class _Recorder implements FrogBehavior {
  final seen = <FrogEvent>[];
  @override
  List<FrogLine> propose(FrogEvent event) {
    seen.add(event);
    return [const FrogLine('Нейтральная поддержка.', FrogGesture.happy)];
  }
}

class _Routes extends NavigatorObserver {
  RouteSettings? last;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    last = route.settings;
  }
}

Future<void> _land(WidgetTester t) async {
  for (final ms in [1, 16, 400, 350, 16])
    await t.pump(Duration(milliseconds: ms));
}

Future<void> _start(
  WidgetTester t,
  _Controller ctrl,
  _Routes routes,
  MarkItem mark, {
  FrogPlace origin = FrogPlace.grades,
}) async {
  await t.pumpWidget(
    MaterialApp(
      navigatorObservers: [routes],
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: MarkTileBadge(
              mark: mark,
              settings: ctrl.settings,
              onTap: () =>
                  showMarkDetailSheet(context, ctrl, mark, origin: origin),
            ),
          ),
        ),
      ),
    ),
  );
  await _land(t);
  await t.tap(find.byType(MarkTileBadge));
  await _land(t);
  expect(find.byType(MarkDetailSheet), findsOneWidget);
}

void main() {
  testWidgets(
    'Real tapped grade opens named sheet with only coarse cue in reserved area; repeats have fresh pulses',
    (t) async {
      final ctrl = _Controller(), routes = _Routes();
      addTearDown(ctrl.dispose);
      final mark = const MarkItem(
        rawValue: '5',
        numericValue: 5,
        subjectName: 'Synthetic subject',
        comment: 'Synthetic comment',
      );
      await _start(t, ctrl, routes, mark);
      expect(routes.last?.name, '/frog/mark');
      expect(routes.last?.arguments, FrogPlace.grades);
      final lane = find.descendant(
        of: find.byType(MarkDetailSheet),
        matching: find
            .byWidgetPredicate((w) => w is FrogRoamingBody && w.uiCue != null),
      );
      expect(lane, findsOneWidget);
      final widget = t.widget<FrogRoamingBody>(lane);
      expect(widget.place, FrogPlace.grades);
      expect(widget.uiCue, FrogCue.gradeDetailJoy);
      final pulse = widget.uiPulse;
      expect(
        find.descendant(
          of: find.byType(MarkDetailSheet),
          matching: find.byType(FrogCaption),
        ),
        findsOneWidget,
      );
      await t.binding.handlePopRoute();
      await _land(t);
      await t.tap(find.byType(MarkTileBadge));
      await _land(t);
      expect(t.widget<FrogRoamingBody>(lane).uiPulse, isNot(pulse));
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Schedule mark cue is support, never marks UI private text; lock cancels immediately and does not replay',
    (t) async {
      final ctrl = _Controller(), routes = _Routes();
      addTearDown(ctrl.dispose);
      await _start(
        t,
        ctrl,
        routes,
        const MarkItem(
          rawValue: '2',
          numericValue: 2,
          subjectName: 'Synthetic',
        ),
        origin: FrogPlace.schedule,
      );
      expect(routes.last?.arguments, FrogPlace.schedule);
      final lane = t.widget<FrogRoamingBody>(find
          .byWidgetPredicate((w) => w is FrogRoamingBody && w.uiCue != null));
      expect(lane.place, FrogPlace.schedule);
      expect(lane.uiCue, FrogCue.gradeDetailSupport);
      ctrl.lock(true);
      await t.pump();
      expect(
          find.byWidgetPredicate(
              (w) => w is FrogRoamingBody && w.uiCue != null),
          findsNothing);
      ctrl.lock(false);
      await t.pump();
      expect(
          find.byWidgetPredicate(
              (w) => w is FrogRoamingBody && w.uiCue != null),
          findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Background and changed grade reaction consent remove the sheet cue',
    (t) async {
      final ctrl = _Controller(), routes = _Routes();
      addTearDown(ctrl.dispose);
      await _start(
        t,
        ctrl,
        routes,
        const MarkItem(rawValue: '4', numericValue: 4),
      );
      expect(
        t
            .widget<FrogRoamingBody>(find.byWidgetPredicate(
                (w) => w is FrogRoamingBody && w.uiCue != null))
            .uiCue,
        FrogCue.gradeDetailWarm,
      );
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pump();
      expect(
          find.byWidgetPredicate(
              (w) => w is FrogRoamingBody && w.uiCue != null),
          findsNothing);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(
          find.byWidgetPredicate(
              (w) => w is FrogRoamingBody && w.uiCue != null),
          findsNothing);
      await t.binding.handlePopRoute();
      await _land(t);
      await t.tap(find.byType(MarkTileBadge));
      await _land(t);
      expect(
          find.byWidgetPredicate(
              (w) => w is FrogRoamingBody && w.uiCue != null),
          findsOneWidget);
      ctrl.disable();
      await t.pump();
      expect(
          find.byWidgetPredicate(
              (w) => w is FrogRoamingBody && w.uiCue != null),
          findsNothing);
      await t.binding.handlePopRoute();
      await _land(t);
      await t.tap(find.byType(MarkTileBadge));
      await _land(t);
      expect(
          find.byWidgetPredicate(
              (w) => w is FrogRoamingBody && w.uiCue != null),
          findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Points, virtual or non-five-point result never emit individual mark cue',
    (t) async {
      final ctrl = _Controller();
      addTearDown(ctrl.dispose);
      for (final mark in const [
        MarkItem(rawValue: '•', isPoint: true, numericValue: 2),
        MarkItem(rawValue: '5', numericValue: 5, isVirtual: true),
        MarkItem(rawValue: 'зачёт'),
      ]) {
        await _start(t, ctrl, _Routes(), mark);
        expect(
            find.byWidgetPredicate(
                (w) => w is FrogRoamingBody && w.uiCue != null),
            findsNothing);
        await t.pumpWidget(const SizedBox());
        await _land(t);
      }
    },
  );
  testWidgets(
    'Real host renders one bounded frog for the tapped individual grade without forwarding mark metadata',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = _Controller(), routes = FrogRoutes(), recorder = _Recorder();
      addTearDown(ctrl.dispose);
      final start = t.binding.clock.now();
      final director = FrogDirector(
        modules: [recorder],
        now: () => t.binding.clock.now().difference(start),
        random: Random(3),
      );
      const mark = MarkItem(
        rawValue: '5',
        numericValue: 5,
        subjectName: 'Synthetic subject',
        comment: 'Synthetic private comment',
      );
      await t.pumpWidget(
        MaterialApp(
          navigatorObservers: [routes],
          builder: (context, child) => FrogHost(
            routes: routes,
            enabled: true,
            demo: true,
            version: 'synthetic',
            companionEnabled: true,
            director: director,
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: MarkTileBadge(
                  mark: mark,
                  settings: ctrl.settings,
                  onTap: () => showMarkDetailSheet(context, ctrl, mark),
                ),
              ),
            ),
          ),
        ),
      );
      await _land(t);
      await t.tap(find.byType(MarkTileBadge));
      await _land(t);
      for (var i = 0;
          i < 6 && !recorder.seen.any((e) => e.cue == FrogCue.gradeDetailJoy);
          i++) {
        await t.pump(const Duration(milliseconds: 500));
        await t.pump();
      }
      expect(routes.companionSurface, FrogSurface.mark);
      expect(
        recorder.seen.where((e) => e.cue == FrogCue.gradeDetailJoy),
        isNotEmpty,
      );
      expect(find.byKey(const ValueKey('frog.world.art')), findsOneWidget);
      final perch = find.byWidgetPredicate(
          (w) => w is FrogPlatform && w.kind == FrogPlatformKind.mark);
      final port =
          t.state<FrogBodyViewportState>(find.byType(FrogBodyViewport).last);
      expect(perch, findsOneWidget);
      expect(port.feet, isNotNull);
      final surface = port.visiblePlatforms
          .firstWhere((v) => v.id.kind == FrogPlatformKind.mark);
      expect(port.feet!.dy, closeTo(surface.raw.top, 2));
      ctrl.lock(true);
      await t.pump();
      await t.pump();
      expect(find.byKey(const ValueKey('frog.world.art')), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );
}

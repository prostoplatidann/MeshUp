import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/frog_guide/companion/actor.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/companion/scene.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/marks_screen.dart';

class _LocalMarks extends AppController {
  final values = <MarkItem>[];
  @override
  bool get isAuthenticated => true;
  @override
  bool get isDemo => false;
  @override
  ChildAccount get activeChild => const ChildAccount(
      id: 7, contingentGuid: 'fixture', firstName: '', lastName: '');
  @override
  List<SubjectMarksSummary> get subjects => [
        SubjectMarksSummary(
            subjectId: 99,
            subjectName: 'Учебный пример',
            marks: List.of(values))
      ];
  void mark(String id, int value, DateTime at) {
    final day = at.toIso8601String().substring(0, 10);
    values.add(MarkItem(
        id: id,
        subjectId: 99,
        rawValue: '$value',
        numericValue: value,
        date: day,
        createdAt: at.toIso8601String()));
    notifyListeners();
  }
}

void main() {
  test('local visual preferences survive settings roundtrip; no diary payload',
      () {
    final opts = const FrogLifeOptions()
        .copyWith(pixel: true, quiet: true, reduceMotion: true, speech: false);
    final stored =
        AppSettings(frogLife: opts, frogPresence: FrogPresence.off).toJson();
    expect(stored['frogLife'], containsPair('newMarks', true));
    expect(
        (stored['frogLife'] as Map)
            .entries
            .where((e) => e.value is! bool && e.value is! int),
        isEmpty);
    expect({
      for (final e in (stored['frogLife'] as Map).entries)
        if ([
          'pixel',
          'quiet',
          'reduceMotion',
          'speech',
          'gradeReactions',
          'mediaReactions',
          'lively'
        ].contains(e.key))
          e.key: e.value
    }, {
      'pixel': true,
      'quiet': true,
      'reduceMotion': true,
      'speech': false,
      'gradeReactions': true,
      'mediaReactions': false,
      'lively': true
    });
    final loaded = AppSettings.fromJson(stored);
    expect(loaded.frogLife, opts);
    expect(loaded.frogPresence, FrogPresence.off);
    expect(FrogLifeOptions.decode(null), const FrogLifeOptions());
  });
  testWidgets(
      'actual marks header: a new locally observed synthetic mark moves the frog; quiet hides text, not the diary',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = _LocalMarks(), routes = FrogRoutes();
    final initial = DateTime.now().toUtc().subtract(const Duration(minutes: 3));
    ctrl.mark('fixture-older', 3, initial);
    var options = const FrogLifeOptions();
    late StateSetter refresh;
    t.view.physicalSize = const Size(375, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(StatefulBuilder(builder: (c, set) {
      refresh = set;
      return MaterialApp(
          navigatorObservers: [routes],
          builder: (context, child) => FrogHost(
              routes: routes,
              enabled: true,
              demo: false,
              companionEnabled: true,
              lifeOptions: options,
              version: 'fixture',
              child: child!),
          home: ListenableBuilder(
              listenable: ctrl,
              builder: (c, _) =>
                  MarksScreen(ctrl: ctrl, onOpenSettings: () {})));
    }));
    await t.pump();
    await t.pump(const Duration(milliseconds: 35));
    await t.pump();
    expect(
        FrogScope.maybeOf(t.element(find.byType(MarksScreen)))!.board!.visible,
        isTrue);
    expect(find.byType(FrogScene), findsNothing);
    // Widget fake time governs the dwell, whereas server creation instants are UTC.
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    ctrl.mark('fixture-new', 5, DateTime.now().toUtc());
    await t.pump();
    await t.pump(const Duration(milliseconds: 2250));
    await t.pump();
    expect(
        FrogScope.maybeOf(t.element(find.byType(MarksScreen)))!.board!.gesture,
        FrogGesture.happyHop);
    expect(find.byType(FrogScene), findsOneWidget);
    expect(t.widget<FrogScene>(find.byType(FrogScene)).line.text,
        isNot(contains('fixture-')));
    // Withdraw grade reactions even while a real mark is being displayed.
    refresh(() => options = options.copyWith(gradeReactions: false));
    await t.pump();
    await t.pump();
    expect(find.byType(FrogScene), findsNothing);
    ctrl.mark('fixture-while-off', 2, DateTime.now().toUtc());
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    expect(find.byType(FrogScene), findsNothing);
    refresh(() => options = options.copyWith(gradeReactions: true));
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    expect(find.byType(FrogScene), findsNothing,
        reason: 'enabling establishes a fresh baseline without replay');
    refresh(() => options = options.copyWith(
        quiet: true, pixel: true, reduceMotion: true, speech: false));
    await t.pump();
    await t.pump();
    expect(find.byType(FrogScene), findsNothing);
    final settings =
        FrogScope.maybeOf(t.element(find.byType(MarksScreen)))!.lifeOptions;
    expect(settings.pixel && settings.reduceMotion, isTrue);
    t.view.physicalSize = const Size(780, 300);
    await t.pump();
    await t.pump();
    expect(find.byType(FrogActor), findsNothing);
    expect(find.text('Оценки'), findsWidgets);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    ctrl.dispose();
  });
}

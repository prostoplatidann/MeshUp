import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/frog_guide/controller.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/sprite_player.dart';
import 'package:meshup_app/features/frog_guide/target.dart';

void main() {
  testWidgets(
      'inactive app stops drawing and ignores events; account replacement drops the previous in-flight tour',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final key = GlobalKey();
    final r = FrogRoutes();
    String owner = 'sample-a';
    late StateSetter update;
    await t.pumpWidget(StatefulBuilder(builder: (c, set) {
      update = set;
      return MaterialApp(
          navigatorObservers: [r],
          builder: (c, child) => FrogHost(
              key: ValueKey(owner),
              routes: r,
              enabled: true,
              demo: true,
              version: '1',
              child: child!),
          home: Scaffold(
              body: Builder(
                  key: key,
                  builder: (c) => FrogTarget('navigation.schedule',
                      child: TextButton(
                          onPressed: () =>
                              FrogScope.act(c, 'navigation.schedule'),
                          child: const Text('Расписание'))))));
    }));
    await t.pump();
    final ctx = key.currentContext!;
    final g = FrogScope.read(ctx)!;
    await t.runAsync(() => FrogSprite.warm(ctx));
    await t.pump();
    await g.manual('intro');
    for (int n = 0; n < 8; n++) {
      await t.pump(const Duration(milliseconds: 170));
    }
    expect(g.step.id, 'goSchedule');
    expect(find.byKey(const ValueKey('frog-bubble')), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(find.byKey(const ValueKey('frog-bubble')), findsNothing);
    FrogScope.act(ctx, 'navigation.schedule');
    await t.pump(const Duration(seconds: 7));
    expect(g.step.id, 'goSchedule');
    expect(t.binding.transientCallbackCount, 0);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    update(() => owner = 'sample-b');
    await t.pump();
    await t.pump();
    expect(g.closing, isTrue);
    expect(FrogScope.read(key.currentContext!)!.phase, FrogPhase.hidden);
    expect(find.byKey(const ValueKey('frog-bubble')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });
}

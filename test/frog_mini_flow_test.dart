import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/frog_guide/controller.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/sprite_player.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';

class _Local extends SettingsService {
  @override
  Future<void> saveSession(AuthSession? s) async {}
  @override
  Future<void> saveSettings(AppSettings s) async {}
}

void main() {
  testWidgets(
      'reordered live tabs; real calculator panel and profile settings; a hidden tab skips without changing configuration',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(393, 852);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final c = AppController(storage: _Local());
    await c.enterDemoMode();
    await c.updateSettings(c.settings.copyWith(navTabs: const [
      NavTabId.profile,
      NavTabId.marks,
      NavTabId.school,
      NavTabId.schedule
    ]));
    final unchanged = c.settings.toJson();
    final routes = FrogRoutes();
    await t.pumpWidget(MaterialApp(
        navigatorObservers: [routes],
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: FrogHost(
                child: child!,
                routes: routes,
                enabled: true,
                demo: true,
                version: '1')),
        home: HomeShell(ctrl: c)));
    await t.pumpAndSettle();
    final ctx = t.element(find.byType(HomeShell));
    final scope = ctx.getInheritedWidgetOfExactType<FrogScope>()!;
    final g = scope.guide;
    await t.runAsync(() => FrogSprite.warm(ctx));
    await t.pump();
    Future<void> frames([int count = 6]) async {
      for (int i = 0; i < count; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Rect? locate(String id) =>
        scope.targets.locate(id, const Rect.fromLTWH(8, 8, 377, 836));
    Future<void> tapId(String id) async {
      for (int i = 0; i < 24 && locate(id) == null; i++) {
        await frames(1);
      }
      final r = locate(id);
      expect(r, isNotNull, reason: 'real visible target: $id');
      await t.tapAt(r!.center);
      await frames();
    }

    expect(locate('navigation.homeworks'), isNull);
    expect(locate('navigation.profile')!.center.dx,
        lessThan(locate('navigation.marks')!.center.dx));
    await g.manual('calculator');
    await frames();
    await tapId('navigation.marks');
    expect(g.step.id, 'calculator');
    await tapId('marks.calculator');
    expect(g.step.id, 'virtual');
    expect(locate('marks.virtual'), isNotNull);
    expect(c.hasAnyVirtualMarks, isFalse);
    await t.tap(find.text('Далее'));
    await frames();
    await t.tap(find.text('Готово'));
    await frames();
    expect(g.phase, FrogPhase.hidden);
    await g.manual('interface');
    await frames();
    await tapId('navigation.profile');
    expect(g.step.id, 'appearance');
    await tapId('settings.appearanceGroup');
    for (int i = 0; i < 20 && locate('settings.palette') == null; i++) {
      await frames(1);
    }
    expect(g.step.id, 'palette');
    expect(locate('settings.palette'), isNotNull);
    for (final id in ['palette', 'gestures', 'tabs']) {
      expect(g.step.id, id);
      await frames();
      await t.tap(find.text('Далее'));
      await frames();
    }
    expect(g.step.id, 'done');
    await t.tap(find.text('Готово'));
    await frames();
    await g.manual('intro');
    await frames();
    g.advance();
    g.advance();
    g.advance();
    await frames();
    expect(g.step.id, 'goHomework');
    await frames(30);
    expect(g.step.id, isNot('goHomework'));
    expect(c.settings.toJson(), unchanged);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    c.dispose();
  });
}

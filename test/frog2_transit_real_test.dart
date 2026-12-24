import 'dart:math';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/frog_guide/companion/ambient_policy.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';
import 'package:meshup_app/ui/screens/schedule_screen.dart';

class _TransitSettings extends SettingsService {
  @override
  Future<void> saveSession(AuthSession? s) async {}
  @override
  Future<void> saveSettings(AppSettings s) async {}
}

void main() {
  testWidgets(
      'Real schedule automatically leaves, vanishes, and returns with multiple original painted door/portal frames, not opacity',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController(storage: _TransitSettings());
    await ctrl.enterDemoMode();
    addTearDown(ctrl.dispose);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final origin = t.binding.clock.now();
    Duration drift = Duration.zero;
    Duration clock() => t.binding.clock.now().difference(origin) + drift;
    final ambient = FrogAmbientPolicy(now: clock, random: Random(5));
    final routes = FrogRoutes(), boundary = GlobalKey();
    final capture = Platform.environment['FROG_TRANSIT_CAPTURE'];
    var frame = 0;
    if (capture != null)
      await t.runAsync(() async {
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
        for (final name in ['Manrope', 'Inter', 'IBM Plex Mono']) {
          final f = FontLoader(name);
          for (final weight
              in (name == 'IBM Plex Mono' ? [400, 600] : [400, 600, 700])) {
            f.addFont(rootBundle.load('assets/fonts/' +
                (name == 'IBM Plex Mono' ? 'IBMPlexMono' : name) +
                '-' +
                weight.toString() +
                '.ttf'));
          }
          await f.load();
        }
      });
    Future<void> save() async {
      if (capture == null) return;
      await t.runAsync(() async {
        final rb = boundary.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        final im = await rb.toImage(pixelRatio: 1);
        final data = (await im.toByteData(format: ui.ImageByteFormat.png))!;
        final f =
            File(capture + '/' + (frame++).toString().padLeft(5, '0') + '.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        im.dispose();
      });
    }

    await t.pumpWidget(RepaintBoundary(
        key: boundary,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: MeshTheme.buildTheme(
                ctrl.settings.copyWith(themePreset: ThemePresetId.coal)),
            navigatorObservers: [routes],
            builder: (_, child) => FrogHost(
                routes: routes,
                enabled: true,
                companionEnabled: true,
                demo: true,
                version: 'beta7',
                now: clock,
                ambientPolicy: ambient,
                child: child!),
            home: HomeShell(ctrl: ctrl))));
    for (var i = 0; i < 35; i++) {
      await t.pump(const Duration(milliseconds: 80));
    }
    final scene = t.element(find.byType(ScheduleScreen));
    final board = scene.getInheritedWidgetOfExactType<FrogScope>()!.board!;
    final art = find.byKey(const ValueKey('frog.world.art'));
    String? asset() {
      if (art.evaluate().isEmpty) return null;
      return (t.widget<Image>(art).image as ResizeImage).imageProvider
              is AssetImage
          ? ((t.widget<Image>(art).image as ResizeImage).imageProvider
                  as AssetImage)
              .assetName
          : null;
    }

    expect(art, findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 80));
      await save();
    }
    drift += const Duration(minutes: 8);
    for (var i = 0; i < 150 && board.gesture != FrogGesture.depart; i++) {
      await t.pump(const Duration(seconds: 1));
      await t.pump();
    }
    expect(board.gesture, FrogGesture.depart);
    final leave = <String>{}, back = <String>{};
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 80));
      await save();
      final a = asset();
      if (a != null && a.startsWith('assets/frog_transit/')) leave.add(a);
    }
    expect(leave.length, greaterThanOrEqualTo(2),
        reason: 'two actually painted, distinct exit frames');
    expect(art, findsNothing);
    // The policy's return opportunity is 900ms. Sampling at whole seconds
    // can skip it entirely, while the actual drawn return animation is 1.3s.
    bool sawReturn = false;
    void observe() {
      if (board.gesture == FrogGesture.arrive) sawReturn = true;
    }

    board.addListener(observe);
    await t.pump(const Duration(seconds: 25));
    for (var i = 0; i < 570 && back.length < 3; i++) {
      await t.pump(const Duration(milliseconds: 125));
      final a = asset();
      if (a != null && a.contains('_return/')) {
        back.add(a);
        await save();
      }
    }
    for (var i = 0; i < 25; i++) {
      await t.pump(const Duration(milliseconds: 80));
      final a = asset();
      if (a != null && a.contains('_return/')) back.add(a);
      await save();
    }
    board.removeListener(observe);
    expect(sawReturn, isTrue,
        reason: 'real ambient policy returned with an arrive gesture');
    expect(back.length, greaterThanOrEqualTo(2),
        reason: 'two actually painted, distinct return frames');
    expect(art, findsOneWidget);
    debugPrint('canonical departure frames: ' +
        leave.join(', ') +
        '; return frames: ' +
        back.join(', '));
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    expect(t.takeException(), isNull);
  });
}

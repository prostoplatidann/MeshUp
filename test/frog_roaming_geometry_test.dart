import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/frog_presence.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/features/frog_guide/companion/actor.dart';
import 'package:meshup_app/features/frog_guide/companion/ambient_policy.dart';
import 'package:meshup_app/features/frog_guide/companion/asset_catalog.dart';
import 'package:meshup_app/features/frog_guide/companion/behavior.dart';
import 'package:meshup_app/features/frog_guide/companion/body.dart';
import 'package:meshup_app/features/frog_guide/companion/world.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/companion/lane.dart';
import 'package:meshup_app/features/frog_guide/companion/scene.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';
import 'package:meshup_app/ui/screens/marks_screen.dart';
import 'package:meshup_app/ui/screens/schedule_screen.dart';
import 'package:meshup_app/ui/widgets/lesson_detail_sheet.dart';

import 'frog_life_art_actor_test.dart' show ArtBundle;

final _hit = find.byKey(const ValueKey('frog.actor.hit'));
final _art = find.byKey(const ValueKey('frog.actor.art'));

class _TabBehavior implements FrogBehavior {
  bool enabled = false;
  @override
  List<FrogLine> propose(FrogEvent event) =>
      enabled && event.cue == FrogCue.tabOpened
          ? const [FrogLine('Учебный пример реплики', FrogGesture.happy)]
          : const [];
}

class _LocalSettings extends SettingsService {
  @override
  Future<void> saveSession(AuthSession? s) async {}
  @override
  Future<void> saveSettings(AppSettings s) async {}
}

Rect _visibleArt(WidgetTester t, FrogAssetCatalog catalog) {
  final image = t.widget<Image>(
      find.descendant(of: _art, matching: find.byType(Image)).first);
  final path =
      ((image.image as ResizeImage).imageProvider as AssetImage).assetName;
  final source = catalog.animations.values
      .expand((a) => a.frames)
      .firstWhere((f) => f.path == path)
      .bounds;
  final canvas = t.getRect(_art);
  return Rect.fromLTRB(
    canvas.left + canvas.width * source.left / FrogAssetCatalog.canvas,
    canvas.top + canvas.height * source.top / FrogAssetCatalog.canvas,
    canvas.left + canvas.width * source.right / FrogAssetCatalog.canvas,
    canvas.top + canvas.height * source.bottom / FrogAssetCatalog.canvas,
  );
}

void _inside(Rect outer, Rect inner) {
  // The reviewed content bounds are the visible alpha body; a one-pixel
  // antialias fringe is permitted, never a click catcher or diary obstruction.
  expect(outer.inflate(1).contains(inner.topLeft), isTrue);
  expect(outer.inflate(1).contains(inner.bottomRight), isTrue);
}

void main() {
  testWidgets('four distinct safe perches, two skins and finite visible hops',
      (t) async {
    for (final pixel in [false, true]) {
      final bundle = ArtBundle();
      final catalog = (await FrogAssetCatalog.load(bundle))!;
      var taps = 0;
      const slot = ValueKey('rail-fixture');
      await t.pumpWidget(MaterialApp(
        key: ValueKey(pixel),
        home: Scaffold(
          body: Center(
            child: DefaultAssetBundle(
              bundle: bundle,
              child: SizedBox(
                key: slot,
                width: pixel ? 390 : 360,
                height: FrogRoamingBody.railHeight,
                child: FrogActor(
                  gesture: FrogGesture.idle,
                  pixel: pixel,
                  reduceMotion: false,
                  performance: 0,
                  roaming: true,
                  onTap: () => taps++,
                ),
              ),
            ),
          ),
        ),
      ));
      await t.pump();
      final rail = t.getRect(find.byKey(slot));
      final start = _visibleArt(t, catalog);
      _inside(rail, start);
      _inside(rail, t.getRect(_hit));
      final x = <double>[start.center.dx];
      await t.pump(const Duration(milliseconds: 420));
      await t.pump(const Duration(milliseconds: 420));
      final air = _visibleArt(t, catalog);
      expect(air.center.dx, greaterThan(x.first + 25));
      expect(air.bottom, lessThan(start.bottom - 5));
      _inside(rail, air);
      _inside(rail, t.getRect(_hit));
      await t.pump(const Duration(milliseconds: 310));
      x.add(_visibleArt(t, catalog).center.dx);
      await t.pump(const Duration(milliseconds: 1150));
      await t.pump(const Duration(milliseconds: 720));
      x.add(_visibleArt(t, catalog).center.dx);
      await t.pump(const Duration(milliseconds: 780));
      await t.pump(const Duration(milliseconds: 720));
      x.add(_visibleArt(t, catalog).center.dx);
      for (var i = 1; i < x.length; i++) {
        expect(x[i] - x[i - 1], greaterThan(80));
      }
      expect(x.last - x.first, greaterThan(260));
      _inside(rail, _visibleArt(t, catalog));
      _inside(rail, t.getRect(_hit));
      expect(t.getRect(_hit).width, lessThanOrEqualTo(48));
      await t.tapAt(rail.centerLeft + const Offset(5, 0));
      expect(taps, 0); // Transparent reserve, not a screen-wide tap detector.
      await t.tap(_hit);
      expect(taps, 1);
      await t.pump(const Duration(seconds: 12));
      expect(_visibleArt(t, catalog).center.dx, closeTo(x.last, 1));
      expect(t.binding.transientCallbackCount, 0);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    }
  });

  for (final width in [360.0, 390.0]) {
    testWidgets(
        'actual mobile diary overlay, safe scroll, modal and keyboard ($width)',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController(storage: _LocalSettings());
      await ctrl.enterDemoMode();
      await ctrl.updateSettings(ctrl.settings.copyWith(compactCards: true));
      addTearDown(ctrl.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 780);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetViewInsets);
      final routes = FrogRoutes();
      final begin = t.binding.clock.now();
      Duration now() => t.binding.clock.now().difference(begin);
      final tabBehavior = _TabBehavior();
      final director =
          FrogDirector(modules: [tabBehavior], now: now, random: Random(8));
      final ambient = FrogAmbientPolicy(now: now, random: Random(8));
      var options = FrogLifeOptions(pixel: width == 390);
      late StateSetter update;
      final boundary = GlobalKey();
      final folder = Platform.environment['FROG_CAPTURE_DIR'];
      await t.runAsync(() async {
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
        for (final font in ['Manrope', 'Inter', 'IBM Plex Mono']) {
          final loader = FontLoader(font);
          for (final weight in font == 'Manrope'
              ? [400, 600, 700, 800]
              : font == 'Inter'
                  ? [400, 600, 700]
                  : [400, 600]) {
            loader.addFont(rootBundle.load(
                'assets/fonts/${font == 'IBM Plex Mono' ? 'IBMPlexMono' : font}-$weight.ttf'));
          }
          await loader.load();
        }
      });
      await t.pumpWidget(RepaintBoundary(
          key: boundary,
          child: StatefulBuilder(builder: (_, set) {
            update = set;
            return MaterialApp(
              navigatorObservers: [routes],
              theme: MeshTheme.buildTheme(ctrl.settings.copyWith(
                  themePreset:
                      width == 390 ? ThemePresetId.coal : ThemePresetId.light)),
              builder: (_, child) => FrogHost(
                  routes: routes,
                  enabled: true,
                  companionEnabled: true,
                  demo: true,
                  version: 'world-fixture',
                  lifeOptions: options,
                  director: director,
                  ambientPolicy: ambient,
                  mediaProbe: () async => false,
                  now: now,
                  child: child!),
              home: HomeShell(ctrl: ctrl),
            );
          })));
      Finder active(String place) => find.byWidgetPredicate(
          (w) => w is FrogBodyViewport && w.place.name == place && w.enabled);
      Finder nav(String place) => find.byWidgetPredicate(
          (w) => w is FrogTarget && w.id == 'navigation.$place');
      final worldArt = find.byKey(const ValueKey('frog.world.art'));
      Finder art(String place) =>
          find.descendant(of: active(place), matching: worldArt);
      FrogBodyViewportState body(String place) =>
          t.state<FrogBodyViewportState>(active(place));
      Future<void> tick([int ms = 50]) async {
        await t.pump(Duration(milliseconds: ms));
        await t.pump();
      }

      Future<void> frames(int count) async {
        for (var i = 0; i < count; i++) {
          await tick();
        }
      }

      Future<void> awaitArt(String place) async {
        for (var i = 0; i < 140; i++) {
          if (art(place).evaluate().length == 1 &&
              body(place).platform != null &&
              ![
                FrogBodyState.entering,
                FrogBodyState.returning,
                FrogBodyState.jumping,
                FrogBodyState.preparing,
                FrogBodyState.falling,
                FrogBodyState.balancing,
                FrogBodyState.leaving
              ].contains(body(place).phase)) return;
          await tick();
        }
        expect(art(place), findsOneWidget,
            reason: 'a real available platform must host the frog on $place');
      }

      Future<void> capture(String label) async {
        if (folder == null) return;
        await t.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 1.0);
          final bytes =
              (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final f = File('$folder/${width.toInt()}-$label.png');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(bytes.buffer
              .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
          image.dispose();
        });
      }

      await frames(36);
      expect(active('schedule'), findsOneWidget);
      expect(find.byKey(const ValueKey('frog.rail.schedule')), findsNothing);
      await awaitArt('schedule');
      final state = body('schedule');
      final landing =
          state.visiblePlatforms.firstWhere((p) => p.id == state.platform);
      expect(landing.id.kind, FrogPlatformKind.lesson);
      expect(state.feet!.dy, closeTo(landing.raw.top, .2));
      _inside(landing.clip, FrogWorld.footprint(state.feet!));
      expect(find.byType(FrogActor), findsNothing,
          reason: 'no independent rail actor or reserved strip');
      expect(t.getRect(art('schedule')).width, lessThan(90));
      await capture('home-real-card');
      // Moving the real scroll view must not be intercepted by the frog overlay.
      final list = find
          .descendant(
              of: find.byType(ScheduleScreen),
              matching: find.byWidgetPredicate((w) =>
                  w is Scrollable && w.axisDirection == AxisDirection.down))
          .first;
      final scroll = t.state<ScrollableState>(list).position;
      expect(scroll.maxScrollExtent, greaterThan(0));
      final before = scroll.pixels;
      await t.drag(list, const Offset(0, -180));
      await frames(18);
      expect(scroll.pixels, greaterThan(before));
      scroll.jumpTo(0);
      await frames(36);
      await awaitArt('schedule');
      final scope = t
          .element(find.byType(HomeShell))
          .getInheritedWidgetOfExactType<FrogScope>()!;
      final lesson = scope.targets
          .locate('schedule.lesson', Rect.fromLTWH(0, 0, width, 780));
      expect(lesson, isNotNull);
      await t.tapAt(lesson!.center);
      await frames(12);
      expect(find.byType(LessonDetailSheet), findsOneWidget);
      expect(active('schedule'), findsNothing,
          reason: 'covered diary overlay must release the dock');
      expect(art('schedule'), findsNothing);
      await t.binding.handlePopRoute();
      await frames(36);
      expect(find.byType(LessonDetailSheet), findsNothing);
      await awaitArt('schedule');
      // Compare diary's real content coordinates with the character switched off:
      // no layout space may be reserved for ambient presence.
      final screenRect = t.getRect(find.byType(ScheduleScreen));
      update(
          () => options = options.withFeature('schedule', 'presence', false));
      await frames(8);
      expect(active('schedule'), findsNothing);
      expect(t.getRect(find.byType(ScheduleScreen)), screenRect);
      update(() => options = options
          .withFeature('schedule', 'presence', true)
          .copyWith(reduceMotion: true));
      await frames(12);
      await awaitArt('schedule');
      final stationary = body('schedule');
      expect(t.widget<FrogBodyViewport>(active('schedule')).moving, false);
      expect(stationary.hop(), false);
      final foot = stationary.feet;
      await frames(85);
      expect(stationary.feet, foot,
          reason: 'reduced motion cannot start autonomous hops');
      update(() => options = options.copyWith(reduceMotion: false));
      await frames(8);
      await t.tap(nav('homeworks'));
      await frames(18);
      expect(active('schedule'), findsNothing);
      expect(active('homework'), findsOneWidget);
      await t.tap(find.byTooltip('Поиск'));
      await frames(8);
      final field = find.byType(TextField).first;
      await t.enterText(field, 'тестовый поиск');
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      await frames(12);
      expect(active('homework'), findsNothing,
          reason: 'keyboard hides the ambient overlay');
      expect(worldArt, findsNothing);
      expect(t.widget<TextField>(field).controller!.text, 'тестовый поиск');
      t.view.resetViewInsets();
      await frames(12);
      expect(active('homework'), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text, 'тестовый поиск');
      await t.tap(find.byTooltip('Закрыть поиск'));
      await frames(12);
      // A filtered or empty homework page may have no safe real platform.
      // Its independent preferences must still gate actual motion and speech.
      update(() => options = options.withTab('homework', movement: false));
      await frames(12);
      expect(active('homework'), findsOneWidget);
      expect(t.widget<FrogBodyViewport>(active('homework')).moving, false);
      expect(body('homework').hop(), false);
      update(() => options = options.withTab('homework', comments: false));
      await frames(12);
      expect(active('homework'), findsNothing);
      expect(worldArt, findsNothing);
      await t.tap(nav('schedule'));
      await frames(36);
      await awaitArt('schedule');
      expect(t.widget<FrogBodyViewport>(active('schedule')).moving, true,
          reason: 'homework opt-out must not alter schedule');
      tabBehavior.enabled = true;
      await t.tap(nav('marks'));
      await frames(18);
      expect(find.byType(MarksScreen), findsOneWidget);
      expect(active('grades'), findsOneWidget);
      expect(active('schedule'), findsNothing);
      for (var i = 0;
          i < 70 && find.byType(FrogScene).evaluate().isEmpty;
          i++) {
        await tick();
      }
      expect(find.byType(FrogScene), findsOneWidget,
          reason: 'legitimate tab event must reach the caption');
      await capture('marks');
      // A rapid switch while a legitimate caption is showing revokes the old dock.
      await t.tap(nav('profile'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      await t.tap(nav('schedule'));
      await frames(36);
      await awaitArt('schedule');
      expect(active('profile'), findsNothing);
      expect(active('grades'), findsNothing);
      expect(active('schedule'), findsOneWidget);
      expect(worldArt, findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }
}

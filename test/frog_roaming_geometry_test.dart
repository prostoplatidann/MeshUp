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
        'actual mobile diary rail, safe scroll, modal and keyboard ($width)',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController(storage: _LocalSettings());
      await ctrl.enterDemoMode();
      addTearDown(ctrl.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 780);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetViewInsets);

      final routes = FrogRoutes();
      final startClock = t.binding.clock.now();
      Duration now() => t.binding.clock.now().difference(startClock);
      final tabBehavior = _TabBehavior();
      final director =
          FrogDirector(modules: [tabBehavior], now: now, random: Random(8));
      final ambient = FrogAmbientPolicy(now: now, random: Random(8));
      var options = FrogLifeOptions(pixel: width == 390);
      late StateSetter update;
      final boundary = GlobalKey();
      final folder = Platform.environment['FROG_CAPTURE_DIR'];
      // Always use the actual app fonts/theme; Ahem's intentionally square
      // glyphs are not representative of a 360dp production lesson sheet.
      {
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
      }
      await t.pumpWidget(RepaintBoundary(
        key: boundary,
        child: StatefulBuilder(
          builder: (_, set) {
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
                version: 'roam-fixture',
                lifeOptions: options,
                director: director,
                ambientPolicy: ambient,
                mediaProbe: () async => false,
                now: now,
                child: child!,
              ),
              home: HomeShell(ctrl: ctrl),
            );
          },
        ),
      ));

      Future<void> land() async {
        for (final ms in [1, 16, 300, 240, 16]) {
          await t.pump(Duration(milliseconds: ms));
        }
      }

      Finder rail(String place) => find.byKey(ValueKey('frog.rail.$place'));
      Finder nav(String place) => find.byWidgetPredicate(
          (w) => w is FrogTarget && w.id == 'navigation.$place');
      Finder actor() => find.byType(FrogActor);

      // Actual reviewed assets and actual production widget code, not generated
      // imagery. The optional PNG captures stay in an explicit local QA folder.
      await t.pump();
      await t.pump(const Duration(milliseconds: 25));
      await t.pump();
      expect(actor(), findsOneWidget);
      final catalog = await t.runAsync(() async {
        final loaded = (await FrogAssetCatalog.load(rootBundle))!;
        final c = t.element(actor());
        for (final pose in width == 390 ? ['pixel_idle'] : ['idle', 'jump']) {
          for (final f in loaded.animations[pose]!.frames) {
            await precacheImage(f.image(rootBundle), c);
          }
        }
        return loaded;
      });
      expect(catalog, isNotNull);
      await t.pump();

      Future<void> capture(String label, {String place = 'schedule'}) async {
        if (folder == null) return;
        final reserved = t.getRect(rail(place));
        await t.runAsync(() async {
          final render = boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          Future<void> save(ui.Image image, String path) async {
            final bytes =
                (await image.toByteData(format: ui.ImageByteFormat.png))!;
            final file = File(path);
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes.buffer
                .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
            image.dispose();
          }

          final stem = '${width.toInt()}-$label.png';
          // Full production-screen captures are private synthetic demo QA.
          await save(await render.toImage(pixelRatio: 1.0), '$folder/$stem');
          // Render the actual existing layer region directly (no synthesized or
          // altered sprite) so shareable evidence excludes demo names/content.
          final layer = render.debugLayer! as OffsetLayer;
          final crop = Rect.fromLTRB(reserved.left, reserved.top,
              reserved.right, place == 'schedule' ? 780 : reserved.bottom);
          await save(await layer.toImage(crop, pixelRatio: 1.0),
              '$folder/rail-only/$stem');
        });
      }

      expect(rail('schedule'), findsOneWidget);
      expect(find.byKey(const ValueKey('frog.perch.schedule')), findsOneWidget);
      expect(t.widget<FrogActor>(actor()).roaming, true);
      final reserved = t.getRect(rail('schedule'));
      expect(reserved.height, FrogRoamingBody.railHeight);
      expect(reserved.width, greaterThan(width - 20));
      expect(
          reserved.bottom, lessThanOrEqualTo(t.getRect(nav('schedule')).top));
      // Actual body starts below the real app bar; it cannot overlay controls.
      expect(reserved.top, greaterThan(250));
      var left = double.infinity, right = -double.infinity;
      var high = double.infinity, low = -double.infinity;
      var captures = 0;
      for (var frame = 0; frame < 60; frame++) {
        await t.pump(const Duration(milliseconds: 100));
        expect(actor(), findsOneWidget);
        final body = _visibleArt(t, catalog!);
        _inside(reserved, body);
        _inside(reserved, t.getRect(_hit));
        left = min(left, body.center.dx);
        right = max(right, body.center.dx);
        high = min(high, body.bottom);
        low = max(low, body.bottom);
        if (frame == 0 ||
            (captures == 1 && right - left > 85) ||
            (captures == 2 && right - left > 175) ||
            (captures == 3 && right - left > 260)) {
          await capture('perch-$captures');
          captures++;
        }
      }
      expect(right - left, greaterThan(260));
      expect(low - high, greaterThan(7));
      debugPrint(
          'roam evidence ${width.toInt()}px: x=${left.toStringAsFixed(1)}..${right.toStringAsFixed(1)}, lift=${(low - high).toStringAsFixed(1)}, rail=$reserved');
      expect(captures, 4);
      expect(t.takeException(), isNull);

      final list = find
          .descendant(
            of: find.byType(ScheduleScreen),
            matching: find.byWidgetPredicate((w) =>
                w is Scrollable && w.axisDirection == AxisDirection.down),
          )
          .first;
      final state = t.state<ScrollableState>(list);
      expect(state.position.maxScrollExtent, greaterThan(0));
      final before = state.position.pixels;
      await t.drag(list, const Offset(0, -180));
      await land();
      expect(state.position.pixels, greaterThan(before));
      expect(t.getRect(rail('schedule')), reserved);
      expect(actor(), findsOneWidget);

      // Scroll back using the actual list; the production target registry
      // identifies the visible lesson title even if its Row center is blank.
      await t.drag(list, const Offset(0, 200));
      await land();
      final scope = t
          .element(find.byType(HomeShell))
          .getInheritedWidgetOfExactType<FrogScope>()!;
      final lesson = scope.targets
          .locate('schedule.lesson', Rect.fromLTWH(0, 0, width, 780));
      expect(lesson, isNotNull);
      await t.tapAt(lesson!.center);
      await land();
      expect(find.byType(LessonDetailSheet), findsOneWidget);
      expect(actor(), findsNothing);
      expect(rail('schedule'), findsNothing);
      expect(t.takeException(), isNull);
      await t.binding.handlePopRoute();
      await land();
      for (var i = 0; i < 30 && actor().evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 50));
        await t.pump();
      }
      debugPrint(
          'lesson reentry: route=${routes.top?.settings.name}, surface=${routes.companionSurface}, rail=${rail('schedule').evaluate().length}, actor=${actor().evaluate().length}');
      expect(find.byType(LessonDetailSheet), findsNothing);
      expect(actor(), findsOneWidget);
      expect(rail('schedule'), findsOneWidget);

      await t.tap(nav('homeworks'));
      await land();
      expect(actor(), findsOneWidget);
      expect(rail('schedule'), findsNothing);
      expect(rail('homework'), findsOneWidget);
      await t.tap(find.byTooltip('Поиск'));
      await land();
      final field = find.byType(TextField).first;
      await t.enterText(field, 'тестовый поиск');
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      await land();
      expect(actor(), findsNothing);
      expect(rail('homework'), findsNothing);
      expect(t.widget<TextField>(field).controller!.text, 'тестовый поиск');
      t.view.resetViewInsets();
      await land();
      expect(actor(), findsOneWidget);
      expect(t.widget<TextField>(field).controller!.text, 'тестовый поиск');
      await t.tap(find.byTooltip('Закрыть поиск'));
      await land();

      // Move-only/speak-only preferences have different consequences; disabling
      // both removes the dock while other tabs retain their independent policy.
      update(() => options = options.withTab('homework', movement: false));
      await land();
      expect(rail('homework'), findsNothing);
      expect(actor(), findsOneWidget);
      expect(t.widget<FrogActor>(actor()).reduceMotion, true);
      expect(t.widget<FrogActor>(actor()).roaming, false);
      update(() => options = options.withTab('homework', comments: false));
      await land();
      expect(actor(), findsNothing);
      expect(rail('homework'), findsNothing);
      await t.tap(nav('schedule'));
      await land();
      expect(actor(), findsOneWidget);
      expect(rail('schedule'), findsOneWidget);
      tabBehavior.enabled = true;
      await t.tap(nav('marks'));
      await land();
      expect(find.byType(MarksScreen), findsOneWidget);
      expect(actor(), findsOneWidget);
      expect(rail('grades'), findsOneWidget);
      expect(rail('schedule'), findsNothing);
      _inside(t.getRect(rail('grades')), t.getRect(_hit));
      await capture('marks', place: 'grades');

      // Force one legitimate, coarse tab-open caption before a rapid route
      // switch. A deactivated previous lane must revoke its dock before the
      // newly built generic profile caption queries board.visible.
      for (var i = 0;
          i < 30 && find.byType(FrogScene).evaluate().isEmpty;
          i++) {
        await t.pump(const Duration(milliseconds: 100));
        await t.pump();
      }
      expect(find.byType(FrogScene), findsOneWidget);
      await t.tap(nav('profile'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      await t.tap(nav('schedule'));
      await land();
      expect(actor(), findsOneWidget);
      expect(rail('profile'), findsNothing);
      expect(rail('schedule'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    });
  }
}

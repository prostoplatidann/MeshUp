import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/frog_guide/companion/actor.dart';
import 'package:meshup_app/features/frog_guide/companion/asset_catalog.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/sprite_player.dart';

class ArtBundle extends CachingAssetBundle {
  ArtBundle({this.badManifest = false, this.missing = false});
  final bool badManifest, missing;

  @override
  Future<ByteData> load(String key) async {
    if (key == '${FrogAssetCatalog.root}manifest.json' && badManifest) {
      return ByteData.sublistView(Uint8List.fromList(utf8.encode('{}')));
    }
    if (key.startsWith(FrogAssetCatalog.root)) {
      if (missing && key.endsWith('.png')) throw StateError('missing image');
      return ByteData.sublistView(File(key).readAsBytesSync());
    }
    return rootBundle.load(key);
  }
}

void main() {
  test(
    'reviewed manifest bounds, duration, path restrictions and pixel fallback',
    () async {
      final catalog = await FrogAssetCatalog.load(ArtBundle());
      expect(catalog, isNotNull);
      expect(
        catalog!.animations['jump']!.duration,
        const Duration(milliseconds: 700),
      );
      expect(
        catalog.animations['rest_hold']!.frames.single.path,
        endsWith('rest/03.png'),
      );
      expect(
        catalog.animation('music', pixel: true)!.frames.first.path,
        endsWith('pixel_idle/01.png'),
      );
      final src =
          File('${FrogAssetCatalog.root}manifest.json').readAsStringSync();
      expect(
        FrogAssetCatalog.parse(src.replaceFirst('jump/01.png', '../01.png')),
        isNull,
      );
      expect(
        FrogAssetCatalog.parse(
          src.replaceFirst('"duration_ms": 180', '"duration_ms": 900000'),
        ),
        isNull,
      );
      expect(await FrogAssetCatalog.load(ArtBundle(badManifest: true)), isNull);
    },
  );

  final hit = find.byKey(const ValueKey('frog.actor.hit'));
  final slot = find.byKey(const ValueKey('slot'));
  String path(WidgetTester t) {
    final image = t
        .widgetList<Image>(
          find.descendant(of: slot, matching: find.byType(Image)),
        )
        .first;
    final provider = (image.image as ResizeImage).imageProvider as AssetImage;
    expect((image.image as ResizeImage).width, lessThanOrEqualTo(256));
    return provider.assetName;
  }

  Future<void> render(
    WidgetTester t,
    ArtBundle bundle, {
    FrogGesture pose = FrogGesture.idle,
    int serial = 0,
    bool reduce = false,
    bool pixel = false,
    bool active = true,
    double width = 104,
    double height = 55,
    Brightness brightness = Brightness.light,
    VoidCallback? tap,
    VoidCallback? hold,
    VoidCallback? complete,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Scaffold(
          body: Center(
            child: DefaultAssetBundle(
              bundle: bundle,
              child: SizedBox(
                key: const ValueKey('slot'),
                width: width,
                height: height,
                child: TickerMode(
                  enabled: active,
                  child: FrogActor(
                    gesture: pose,
                    pixel: pixel,
                    reduceMotion: reduce,
                    performance: serial,
                    onTap: tap ?? () {},
                    onLongPress: hold,
                    onPerformanceComplete: complete,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('static and reduced poses; only a small bounded tap zone', (
    t,
  ) async {
    final b = ArtBundle();
    var taps = 0;
    await render(t, b, pose: FrogGesture.rest, reduce: true, tap: () => taps++);
    await t.pump();
    expect(path(t), endsWith('rest/03.png'));
    final r = t.getRect(hit), s = t.getRect(slot);
    expect(s.contains(r.center), isTrue);
    expect(r.width, lessThan(s.width));
    await t.tapAt(s.centerRight - const Offset(2, 0));
    expect(taps, 0);
    await t.tapAt(r.center);
    expect(taps, 1);
    await t.pump(const Duration(seconds: 20));
    expect(path(t), endsWith('rest/03.png'));
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('one finite anchored jump, two alternating endpoints', (t) async {
    final b = ArtBundle();
    await render(t, b, pose: FrogGesture.happyHop);
    await t.pump();
    final start = t.getCenter(hit);
    expect(path(t), endsWith('jump/01.png'));
    await t.pump(const Duration(milliseconds: 420));
    final air = t.getCenter(hit);
    expect(air.dx, greaterThan(start.dx));
    expect(air.dy, lessThan(start.dy));
    await t.pump(const Duration(milliseconds: 300));
    final end = t.getCenter(hit);
    expect(path(t), endsWith('happy/01.png'));
    expect(end.dx, greaterThan(start.dx));
    await render(t, b, pose: FrogGesture.happyHop); // same serial
    await t.pump(const Duration(seconds: 3));
    expect(t.getCenter(hit).dx, closeTo(end.dx, 1));
    expect(t.binding.transientCallbackCount, 0);
    await render(t, b, pose: FrogGesture.happyHop, serial: 1);
    await t.pump();
    await t.pump(const Duration(milliseconds: 710));
    expect(t.getCenter(hit).dx, closeTo(start.dx, 1));
    expect(path(t), endsWith('happy/01.png'));
  });

  testWidgets(
    'bounded pixel loop, dark narrow slot, no classical pose fallback',
    (t) async {
      final b = ArtBundle();
      await render(
        t,
        b,
        pose: FrogGesture.music,
        pixel: true,
        width: 58,
        height: 46,
        brightness: Brightness.dark,
      );
      await t.pump();
      expect(path(t), endsWith('pixel_idle/01.png'));
      await t.pump(const Duration(milliseconds: 1100));
      expect(path(t), endsWith('pixel_idle/02.png'));
      await t.pump(const Duration(milliseconds: 900));
      await t.pump(const Duration(milliseconds: 150));
      await t.pump(const Duration(milliseconds: 950));
      await t.pump(const Duration(milliseconds: 1100));
      await t.pump(const Duration(milliseconds: 900));
      await t.pump(const Duration(milliseconds: 150));
      await t.pump(const Duration(milliseconds: 950));
      expect(path(t), endsWith('pixel_idle/01.png'));
      await t.pump(const Duration(seconds: 20));
      expect(path(t), endsWith('pixel_idle/01.png'));
      expect(t.binding.transientCallbackCount, 0);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('invalid manifest safely uses original static idle', (t) async {
    await render(t, ArtBundle(badManifest: true), pose: FrogGesture.hop);
    await t.pump();
    expect(find.byType(FrogSprite), findsOneWidget);
    expect(t.widget<FrogSprite>(find.byType(FrogSprite)).pose, 'idle');
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('missing PNG safely uses original idle', (t) async {
    await render(t, ArtBundle(missing: true), pose: FrogGesture.hop);
    await t.pump();
    await t.pump();
    expect(find.byType(FrogSprite), findsOneWidget);
    expect(t.takeException(), isNull);
    expect(t.binding.transientCallbackCount, 0);
  });

  final art = find.byKey(const ValueKey('frog.actor.art'));

  testWidgets('ordinary idle acts in finite, uneven local bursts', (t) async {
    final b = ArtBundle();
    await render(t, b);
    await t.pump();
    expect(path(t), endsWith('idle/01.png'));
    final original = t.getRect(art);
    await t.pump(const Duration(milliseconds: 320));
    await t.pump(const Duration(milliseconds: 240));
    final breathing = t.getRect(art);
    expect(breathing.height, lessThan(original.height));
    expect(breathing.center.dx, greaterThan(original.center.dx));
    await t.pump(const Duration(milliseconds: 240));
    // The final controller frame can be scheduled at the duration boundary.
    // Observe the next vsync, still hundreds of ms before the next gesture.
    await t.pump(const Duration(milliseconds: 16));
    expect(t.getRect(art), original);
    expect(t.binding.transientCallbackCount, 0);
    // Closed-eye smile is the real approved happy art, never a new asset.
    await t.pump(const Duration(milliseconds: 1380));
    await t.pump(const Duration(milliseconds: 170));
    expect(path(t), endsWith('happy/01.png'));
    await t.pump(const Duration(milliseconds: 186));
    await t.pump(const Duration(milliseconds: 730));
    await t.pump(const Duration(milliseconds: 496));
    expect(path(t), endsWith('idle/01.png'));
    expect(t.getRect(art), original);
    expect(t.binding.transientCallbackCount, 0);
    await render(t, b); // rebuild does not restart the idle performance
    await t.pump(const Duration(seconds: 12));
    expect(t.getRect(art), original);
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('pixel leap has a physical arc and never loads classical poses', (
    t,
  ) async {
    final b = ArtBundle();
    await render(t, b, pose: FrogGesture.hop, pixel: true);
    await t.pump();
    final start = t.getCenter(hit);
    expect(path(t), endsWith('pixel_idle/01.png'));
    await t.pump(const Duration(milliseconds: 420));
    final mid = t.getCenter(hit);
    expect(mid.dx, greaterThan(start.dx));
    expect(mid.dy, lessThan(start.dy));
    expect(path(t), contains('pixel_idle/'));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.getCenter(hit).dx, greaterThan(start.dx));
    expect(path(t), endsWith('pixel_idle/01.png'));
    expect(t.binding.transientCallbackCount, 0);
  });

  for (final pixel in [false, true]) {
    testWidgets('arrive/depart bounded and single completion ($pixel)', (
      t,
    ) async {
      final b = ArtBundle();
      var complete = 0, taps = 0;
      void done() => complete++;
      await render(
        t,
        b,
        pose: FrogGesture.arrive,
        pixel: pixel,
        complete: done,
        tap: () => taps++,
      );
      await t.pump();
      expect(hit, findsNothing);
      expect(t.widget<Opacity>(art).opacity, 0);
      final edge = t.getRect(art).center.dx;
      await t.pump(const Duration(milliseconds: 325));
      expect(t.widget<Opacity>(art).opacity, greaterThan(0));
      expect(t.getRect(art).center.dx, greaterThan(edge));
      expect(path(t), contains(pixel ? 'pixel_idle/' : 'jump/'));
      await t.pump(const Duration(milliseconds: 350));
      expect(complete, 1);
      expect(hit, findsOneWidget);
      final inside = t.getRect(art).center.dx;
      await render(
        t,
        b,
        pose: FrogGesture.arrive,
        pixel: pixel,
        complete: done,
      );
      await t.pump(const Duration(seconds: 2));
      expect(complete, 1); // same serial

      await render(
        t,
        b,
        pose: FrogGesture.depart,
        serial: 1,
        pixel: pixel,
        complete: done,
        tap: () => taps++,
      );
      await t.pump();
      expect(hit, findsNothing);
      await t.tapAt(t.getRect(slot).center);
      expect(taps, 0);
      await t.pump(const Duration(milliseconds: 325));
      expect(t.getRect(art).center.dx, lessThan(inside));
      await t.pump(const Duration(milliseconds: 350));
      expect(complete, 2);
      expect(t.widget<Opacity>(art).opacity, 0);
      expect(hit, findsNothing);
      expect(t.binding.transientCallbackCount, 0);

      await render(
        t,
        b,
        pose: FrogGesture.arrive,
        serial: 2,
        pixel: pixel,
        complete: done,
        reduce: true,
      );
      await t.pump();
      expect(complete, 3);
      expect(hit, findsOneWidget);
      expect(t.binding.transientCallbackCount, 0);
      await render(
        t,
        b,
        pose: FrogGesture.depart,
        serial: 3,
        pixel: pixel,
        complete: done,
        reduce: true,
      );
      await t.pump();
      expect(complete, 4);
      expect(hit, findsNothing);
      expect(t.binding.transientCallbackCount, 0);
    });
  }

  testWidgets('hidden and unmounted actor cancels all motion and completion', (
    t,
  ) async {
    final b = ArtBundle();
    var complete = 0;
    await render(t, b, pose: FrogGesture.depart, complete: () => complete++);
    await t.pump(const Duration(milliseconds: 200));
    await render(
      t,
      b,
      pose: FrogGesture.depart,
      active: false,
      complete: () => complete++,
    );
    await t.pump(const Duration(seconds: 2));
    expect(hit, findsNothing);
    expect(complete, 0);
    expect(t.binding.transientCallbackCount, 0);
    await render(t, b, pose: FrogGesture.idle, serial: 1);
    await t.pump(const Duration(milliseconds: 320));
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 15));
    expect(complete, 0);
    expect(t.binding.transientCallbackCount, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('greeting click and hold settings are confined to actor zone', (
    t,
  ) async {
    final b = ArtBundle();
    var greeted = 0, held = 0;
    await render(t, b, reduce: true, tap: () => greeted++, hold: () => held++);
    final guard = t.ensureSemantics();
    await t.pump();
    expect(find.bySemanticsLabel('Лягушка МЭШапа'), findsOneWidget);
    await t.tap(hit);
    await t.longPress(hit);
    expect(greeted, 1);
    expect(held, 1);
    await t.longPressAt(t.getRect(slot).centerRight - const Offset(2, 0));
    expect(held, 1);
    guard.dispose();
  });
}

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
    expect(catalog!.animations['jump']!.duration,
        const Duration(milliseconds: 700));
    expect(catalog.animations['rest_hold']!.frames.single.path,
        endsWith('rest/03.png'));
    expect(catalog.animation('music', pixel: true)!.frames.first.path,
        endsWith('pixel_idle/01.png'));
    final src =
        File('${FrogAssetCatalog.root}manifest.json').readAsStringSync();
    expect(FrogAssetCatalog.parse(src.replaceFirst('jump/01.png', '../01.png')),
        isNull);
    expect(
        FrogAssetCatalog.parse(
            src.replaceFirst('"duration_ms": 180', '"duration_ms": 900000')),
        isNull);
    expect(await FrogAssetCatalog.load(ArtBundle(badManifest: true)), isNull);
  });

  final hit = find.byKey(const ValueKey('frog.actor.hit'));
  final slot = find.byKey(const ValueKey('slot'));
  String path(WidgetTester t) {
    final image = t
        .widgetList<Image>(
            find.descendant(of: slot, matching: find.byType(Image)))
        .first;
    final provider = (image.image as ResizeImage).imageProvider as AssetImage;
    expect((image.image as ResizeImage).width, lessThanOrEqualTo(256));
    return provider.assetName;
  }

  Future<void> render(WidgetTester t, ArtBundle bundle,
      {FrogGesture pose = FrogGesture.idle,
      int serial = 0,
      bool reduce = false,
      bool pixel = false,
      double width = 104,
      double height = 55,
      Brightness brightness = Brightness.light,
      VoidCallback? tap}) async {
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
          body: Center(
              child: DefaultAssetBundle(
        bundle: bundle,
        child: SizedBox(
          key: const ValueKey('slot'),
          width: width,
          height: height,
          child: FrogActor(
              gesture: pose,
              pixel: pixel,
              reduceMotion: reduce,
              performance: serial,
              onTap: tap ?? () {}),
        ),
      ))),
    ));
    await t.pump();
  }

  testWidgets('static and reduced poses; only a small bounded tap zone',
      (t) async {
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
    await render(t, b,
        pose: FrogGesture.music,
        pixel: true,
        width: 58,
        height: 46,
        brightness: Brightness.dark);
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
  });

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
}

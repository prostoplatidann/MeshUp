import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/main.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/frog_guide/controller.dart';
import 'package:meshup_app/features/frog_guide/sprite_player.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';
import 'package:meshup_app/ui/widgets/lesson_detail_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
      'real entry > sample diary > profile > jump > lesson > back > homework > grades; no demo writes',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    const native = MethodChannel('ru.meshup/native');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        native,
        (call) async => switch (call.method) {
              'hasAppPin' ||
              'isBiometricAvailable' ||
              'areNotificationsEnabled' =>
                false,
              'clearPrivatePins' ||
        'deleteSecureSession' ||
              'clearCookies' ||
              'clearDiaryCache' ||
              'saveSecureSession' ||
              'setSecureScreen' =>
                true,
              _ => null,
            });
    addTearDown(() => messenger.setMockMethodCallHandler(native, null));
    t.view.physicalSize = const Size(393, 852);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final shot = GlobalKey();
    final folder = Platform.environment['FROG_CAPTURE_DIR'];
    Future<void> capture(String name) async {
      if (folder == null) return;
      await t.runAsync(() async {
        final r =
            shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final im = await r.toImage(pixelRatio: 1.5);
        final data = (await im.toByteData(format: ui.ImageByteFormat.png))!;
        final f = File('$folder/$name.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        im.dispose();
      });
    }

    if (folder != null) {
      await t.runAsync(() async {
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
        for (final face in ['Manrope', 'Inter', 'IBM Plex Mono']) {
          final loader = FontLoader(face);
          for (final weight in face == 'Manrope'
              ? [400, 600, 700, 800]
              : face == 'Inter'
                  ? [400, 600, 700]
                  : [400, 600]) {
            loader.addFont(rootBundle.load(
                'assets/fonts/${face == 'IBM Plex Mono' ? 'IBMPlexMono' : face}-$weight.ttf'));
          }
          await loader.load();
        }
      });
    }
    await t.pumpWidget(RepaintBoundary(key: shot, child: const MeshUpApp()));
    for (int n = 0;
        n < 40 && find.textContaining('Открыть демо').evaluate().isEmpty;
        n++) {
      await t.pump(const Duration(milliseconds: 35));
    }

    final demo = find.textContaining('Открыть демо');
    expect(demo, findsOneWidget);
    await t.ensureVisible(demo);
    await t.tap(demo);
    for (int n = 0; n < 40 && find.byType(HomeShell).evaluate().isEmpty; n++) {
      await t.pump(const Duration(milliseconds: 35));
    }
    await t.pump(const Duration(milliseconds: 300));
    final shell = t.widget<HomeShell>(find.byType(HomeShell));
    final c = t.element(find.byType(HomeShell));
    final g = FrogScope.read(c)!;
    final settings = shell.ctrl.settings.toJson();
    expect(shell.ctrl.isDemo, isTrue);
    expect(g.phase, FrogPhase.hidden);
    await t.runAsync(() => FrogSprite.warm(c));
    await t.pump();
    Finder tag(String id) =>
        find.byWidgetPredicate((w) => w is FrogTarget && w.id == id);
    Future<void> land() async {
      for (final n in [1, 1, 16, 700, 50]) {
        await t.pump(Duration(milliseconds: n));
      }
    }

    Future<void> button(String label) async {
      final b = find.text(label);
      for (int i = 0; i < 12 && b.hitTestable().evaluate().isEmpty; i++) {
        final list = find
            .descendant(
                of: find.byKey(const ValueKey('tab_profile')),
                matching: find.byType(ListView))
            .first;
        await t.drag(list, const Offset(0, -265));
        await t.pumpAndSettle();
      }
      expect(b.hitTestable(), findsOneWidget);
      await t.tap(b.hitTestable());
      await land();
    }

    await t.tap(tag('navigation.profile'));
    await t.pumpAndSettle();
    await button('Знакомство с приложением');
    await button('Начать знакомство сначала');
    expect(g.step.id, 'goSchedule');
    expect(find.textContaining('Открой расписание'), findsOneWidget);
    await capture('01-profile');
    await t.tap(tag('navigation.schedule'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    for (final ms in [0, 90, 90, 90, 90, 90, 90, 90, 90]) {
      await t.pump(Duration(milliseconds: ms));
      await capture(
          '02-hop-${ms == 0 ? '000' : (captureTicks += ms).toString().padLeft(3, '0')}');
    }
    await land();
    expect(g.step.id, 'lesson');
    expect(find.textContaining('Нажми на урок'), findsOneWidget);
    await capture('03-lesson');
    final registry = c.getInheritedWidgetOfExactType<FrogScope>()!.targets;
    final lesson =
        registry.locate('schedule.lesson', const Rect.fromLTWH(0, 0, 393, 852));
    expect(lesson, isNotNull);
    await t.tapAt(lesson!.center);
    await land();
    expect(find.byType(LessonDetailSheet), findsOneWidget);
    expect(g.step.id, 'lessonDetails');
    for (int n = 0;
        n < 28 && find.textContaining('В карточке бывают').evaluate().isEmpty;
        n++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(find.textContaining('В карточке бывают'), findsOneWidget);
    await capture('04-actual-sheet');
    Navigator.of(t.element(find.byType(LessonDetailSheet))).pop();
    await land();
    expect(g.step.id, 'goHomework');
    await t.tap(tag('navigation.homeworks'));
    await land();
    expect(g.step.id, 'hwFilters');
    await capture('05-homework');
    final next = find.text('Далее');
    if (next.evaluate().isNotEmpty) {
      await t.tap(next);
      await land();
    } else {
      await t.pump(const Duration(milliseconds: 1500));
      await land();
    }
    expect(g.step.id, 'goMarks');
    await t.tap(tag('navigation.marks'));
    await land();
    await capture('06-grades');
    expect(shell.ctrl.settings.toJson(), settings);
    expect((await SharedPreferences.getInstance()).containsKey('frog.guide.v1'),
        isFalse);
    g.decline();
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });
}

int captureTicks = 0;

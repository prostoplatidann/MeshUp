import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/main.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/features/frog_guide/companion/scene.dart';
import 'package:meshup_app/features/frog_guide/companion/actor.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';
import 'package:meshup_app/ui/screens/native_sections.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/features/frog_guide/companion/local_behaviors.dart';

void main() {
  testWidgets(
      'real sign-in gate > demo > actual tab > profile switch > saved off after fresh app; guide-only can be restored',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    const ch = MethodChannel('ru.meshup/native');
    const mediaChannel = MethodChannel('ru.meshup/frog_media_presence');
    var diagnosticCalls = 0;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        ch,
        (call) async => switch (call.method) {
              'hasAppPin' ||
              'isBiometricAvailable' ||
              'areNotificationsEnabled' =>
                false,
              'saveSecureSession' ||
              'clearPrivatePins' ||
              'deleteSecureSession' ||
              'clearCookies' ||
              'clearDiaryCache' ||
              'setSecureScreen' =>
                true,
              _ => null
            });
    addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
    messenger.setMockMethodCallHandler(mediaChannel, (call) async {
      if (call.method != 'readDiagnostic') return null;
      diagnosticCalls++;
      return {'active': true, 'streamActive': false, 'mediaActive': true,
        'reason': 'active', 'ignored': 'never expose this'};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(mediaChannel, null));
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    Future<void> demo() async {
      await t.pumpWidget(const MeshUpApp());
      final button = find.textContaining('Открыть демо');
      for (int i = 0; i < 50 && button.evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(button, findsOneWidget);
      await t.pump(const Duration(seconds: 4));
      expect(find.byType(FrogScene), findsNothing);
      await t.ensureVisible(button);
      await t.tap(button);
      for (int i = 0;
          i < 50 && find.byType(HomeShell).evaluate().isEmpty;
          i++) {
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(t.widget<HomeShell>(find.byType(HomeShell)).ctrl.isDemo, isTrue);
      await t.pump(const Duration(milliseconds: 250));
    }

    Finder tab(String id) => find
        .byWidgetPredicate((w) => w is FrogTarget && w.id == 'navigation.$id');
    Future<void> visit(String id) async {
      await t.tap(tab(id));
      await t.pumpAndSettle();
    }

    void onlyTabGreeting(FrogPlace place, {bool required = false}) {
      final scenes = find.byType(FrogScene);
      expect(scenes.evaluate().length, lessThanOrEqualTo(1));
      if (required) expect(scenes, findsOneWidget);
      final allowed = diaryBehavior.propose((place: place, cue: FrogCue.tabOpened))
          .map((line) => line.text).toSet();
      for (final scene in t.widgetList<FrogScene>(scenes)) {
        expect(allowed, contains(scene.line.text),
          reason: 'Tab greeting, never a fake new diary record');
      }
    }

    Future<void> touch(String label) async {
      final f = find.text(label);
      for (int i = 0; i < 14 && f.hitTestable().evaluate().isEmpty; i++) {
        final l = find
            .descendant(
                of: find.byKey(const ValueKey('tab_profile')),
                matching: find.byType(ListView))
            .first;
        await t.drag(l, const Offset(0, -195));
        await t.pumpAndSettle();
      }
      expect(f.hitTestable(), findsOneWidget, reason: label);
      await t.tap(f.hitTestable());
      await t.pumpAndSettle();
    }

    // Each fresh host has a fresh appearance budget. Use the actual demo home
    // and School section entry, not fake signals or real school accounts.
    await demo();
    await visit('homeworks');
    await t.pump();
    expect(find.byType(FrogActor), findsOneWidget);
    final hit = find.byKey(const ValueKey('frog.actor.hit'));
    final perch = find.byKey(const ValueKey('frog.perch.homework'));
    final bounds = t.getRect(perch), bodyHit = t.getRect(hit);
    expect(bounds.inflate(1).contains(bodyHit.center), isTrue);
    expect(bounds.bottom, lessThan(t.getRect(tab('homeworks')).top));
    await t.tap(hit);
    await t.pump();
    expect(find.text('Надеть наушники'), findsNothing);
    expect(find.text('Погладить'), findsNothing);
    expect(t.widget<FrogActor>(find.byType(FrogActor)).gesture,
        FrogGesture.salute);
    await t.pump(const Duration(milliseconds: 1300));
    await t.pump();
    expect(
        t.widget<FrogActor>(find.byType(FrogActor)).gesture, FrogGesture.idle);
    await t.longPress(hit);
    await t.pumpAndSettle();
    expect(find.text('Лягушка МЭШапа'), findsOneWidget);
    final gradeToggle = find.text('Реагировать на оценки');
    await t.ensureVisible(gradeToggle);
    await t.tap(gradeToggle);
    await t.pump();
    expect((await SettingsService().loadSettings()).frogLife.gradeReactions,
        false);
    final media = find.text('Замечать воспроизведение на телефоне');
    await t.ensureVisible(media);
    await t.tap(media);
    await t.pump();
    expect(
        (await SettingsService().loadSettings()).frogLife.mediaReactions, true);
    final diagnostic = find.byKey(const ValueKey('frog.media.check'));
    await t.ensureVisible(diagnostic);
    await t.tap(diagnostic);
    await t.pumpAndSettle();
    expect(diagnosticCalls, 1);
    expect(find.textContaining('Воспроизведение обнаружено'), findsOneWidget);
    expect(find.textContaining('never expose this'), findsNothing);
    await t.ensureVisible(media);
    await t.tap(media);
    await t.pump();
    final motion = find.byKey(const ValueKey('frog.tab.homework.motion'));
    final speech = find.byKey(const ValueKey('frog.tab.homework.speech'));
    await t.ensureVisible(motion);
    await t.tap(motion);
    await t.pumpAndSettle();
    expect((await SettingsService().loadSettings()).frogLife
        .movementAllowed('homework'), isFalse);
    expect((await SettingsService().loadSettings()).frogLife
        .speechAllowed('homework'), isTrue);
    await t.ensureVisible(speech);
    await t.tap(speech);
    await t.pumpAndSettle();
    final rules = (await SettingsService().loadSettings()).frogLife;
    expect(rules.speechAllowed('homework'), isFalse);
    expect(rules.movementAllowed('schedule'), isTrue);
    await t.ensureVisible(motion);
    await t.tap(motion);
    await t.pumpAndSettle();
    await t.ensureVisible(speech);
    await t.tap(speech);
    await t.pumpAndSettle();
    // Bottom sheet: simulate the platform back button, not an AppBar arrow.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await visit('school');
    await visit('homeworks');
    await t.pump(const Duration(milliseconds: 2300));
    await t.pump();
    // Beta.6 recognizes real navigation, with a separate bounded greeting.
    onlyTabGreeting(FrogPlace.homework);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    await demo();
    await visit('school');
    await t.pump(const Duration(seconds: 4));
    onlyTabGreeting(FrogPlace.school, required: true);
    final calendarButton = find.text('Календарь учебного года');
    final schoolList = find
        .descendant(
          of: find.byKey(const ValueKey('tab_school')),
          matching: find.byType(Scrollable),
        )
        .first;
    await t.scrollUntilVisible(calendarButton, 150, scrollable: schoolList);
    await t.ensureVisible(calendarButton);
    for (var i = 0; i < 12 && calendarButton.hitTestable().evaluate().isEmpty; i++) {
      await t.drag(schoolList, const Offset(0, -130));
      await t.pumpAndSettle();
    }
    expect(calendarButton.hitTestable(), findsOneWidget);
    await t.tap(calendarButton.hitTestable());
    await t.pumpAndSettle();
    expect(find.byType(AcademicYearCalendarScreen), findsOneWidget);
    final calendarCtx = t.element(find.byType(AcademicYearCalendarScreen));
    expect(
        FrogScope.maybeOf(calendarCtx)!.ambientSurface, FrogSurface.calendar);
    await t.pump(const Duration(seconds: 4));
    await t.pump();
    expect(find.byType(FrogActor), findsOneWidget);
    Navigator.of(calendarCtx).pop();
    await t.pumpAndSettle();
    onlyTabGreeting(FrogPlace.school);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    await demo();
    await visit('marks');
    await t.pump(const Duration(milliseconds: 2300));
    await t.pump();
    onlyTabGreeting(FrogPlace.grades, required: true);
    expect(find.byType(FrogActor), findsOneWidget);
    await visit('profile');
    onlyTabGreeting(FrogPlace.profile);
    await touch('Лягушка МЭШапа');
    await t.tap(find.text('Выключена'));
    await t.pumpAndSettle();
    expect(find.byType(FrogActor), findsNothing);
    await touch('Читалка');
    expect(find.byTooltip('Выбрать файл TXT / EPUB / FB2'), findsOneWidget);
    expect(find.byType(FrogActor), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect((await SettingsService().loadSettings()).frogPresence,
        FrogPresence.off);
    expect(find.text('Знакомство с приложением'), findsNothing);
    await visit('schedule');
    await t.pump(const Duration(seconds: 15));
    expect(find.byType(FrogScene), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    await demo();
    await t.pump(const Duration(seconds: 15));
    expect(find.byType(FrogScene), findsNothing);
    expect(
        t.widget<HomeShell>(find.byType(HomeShell)).ctrl.settings.frogPresence,
        FrogPresence.off);
    await visit('profile');
    await touch('Лягушка МЭШапа');
    await t.tap(find.text('Только знакомство'));
    await t.pumpAndSettle();
    expect((await SettingsService().loadSettings()).frogPresence,
        FrogPresence.guideOnly);
    await touch('Знакомство с приложением');
    await touch('Начать знакомство сначала');
    expect(FrogScope.read(t.element(find.byType(HomeShell)))!.busy, isTrue);
    expect(find.byType(FrogScene), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump();
  });
}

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

void main() {
  testWidgets(
      'real sign-in gate > demo > actual tab > profile switch > saved off after fresh app; guide-only can be restored',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    const ch = MethodChannel('ru.meshup/native');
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
    final gradeToggle = find.text('Реагировать на новые оценки');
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
    await t.tap(media);
    await t.pump();
    // Bottom sheet: simulate the platform back button, not an AppBar arrow.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await visit('school');
    await visit('homeworks');
    await t.pump(const Duration(milliseconds: 2300));
    await t.pump();
    // Merely changing tabs is not a new event and uses no speech budget.
    expect(find.byType(FrogScene), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    await demo();
    await visit('school');
    await t.pump(const Duration(seconds: 4));
    expect(find.byType(FrogScene), findsNothing);
    final calendarButton = find.text('Календарь учебного года');
    final schoolList = find
        .descendant(
          of: find.byKey(const ValueKey('tab_school')),
          matching: find.byType(Scrollable),
        )
        .first;
    await t.scrollUntilVisible(calendarButton, 260, scrollable: schoolList);
    await t.ensureVisible(calendarButton);
    await t.tap(calendarButton);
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
    expect(find.byType(FrogScene), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    await demo();
    await visit('marks');
    await t.pump(const Duration(milliseconds: 2300));
    await t.pump();
    expect(find.byType(FrogScene), findsNothing,
        reason: 'First demo marks are never reported as a new grade');
    expect(find.byType(FrogActor), findsOneWidget);
    await visit('profile');
    expect(find.byType(FrogScene), findsNothing);
    await touch('Лягушка МЭШапа');
    await t.tap(find.text('Выключена'));
    await t.pumpAndSettle();
    expect(find.byType(FrogActor), findsNothing);
    await touch('Читалка');
    expect(find.text('Выбрать файл TXT / EPUB / FB2'), findsOneWidget);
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/services/native_bridge.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/main.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/auth_screen.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('ru.meshup/native');
  const reader = MethodChannel('ru.meshup/local_reader');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;
  late bool denyCookieErase;
  setUp(() {
    calls = [];
    denyCookieErase = false;
    SharedPreferences.setMockInitialValues({});
    // The full Android host acknowledges erasure before the lock can be removed.
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add('reader.${call.method}');
      return call.method == 'erase';
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'clearPrivatePins' ||
        'deleteSecureSession' ||
        'eraseAccountNotifications' ||
        'clearDiaryCache' ||
        'clearAppPin' ||
        'setAppPin' ||
        'setSecureScreen' =>
          true,
        'hasAppPin' ||
        'isBiometricAvailable' ||
        'areNotificationsEnabled' =>
          false,
        'clearCookies' => !denyCookieErase,
        'getPinLockoutSec' => 0,
        _ => null,
      };
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(reader, null);
  });

  test(
      'an unavailable Android PIN status is not treated as an unlocked account',
      () async {
    messenger.setMockMethodCallHandler(
        channel, (_) async => throw PlatformException(code: 'unavailable'));
    expect(await NativeBridge.hasAppPin(), true);
  });

  test(
      'pending sign-out is resumed before any saved session is read on startup',
      () async {
    const accountKeys = [
      'meshup.custom_events.v1',
      'meshup.tracked_olympiads.v1',
      'meshup.pinned_materials.v1',
      'meshup.schedule_order.v1',
    ];
    SharedPreferences.setMockInitialValues({
      for (final key in accountKeys) key: '[]',
    });
    final store = SettingsService();
    denyCookieErase = true;
    await expectLater(store.eraseLocalAccount(), throwsStateError);
    expect(await store.accountErasePending(), true);
    expect(calls, isNot(contains('clearAppPin')));
    calls.clear();
    final ctrl = AppController(storage: SettingsService());
    await ctrl.init();
    expect(ctrl.initialized, true);
    expect(ctrl.signOut, SignOutState.failed);
    expect(ctrl.isAuthenticated, false);
    expect(calls, isNot(contains('loadSecureSession')));
    expect(calls, isNot(contains('clearAppPin')));
    denyCookieErase = false;
    await ctrl.logout();
    expect(await store.accountErasePending(), false);
    expect(ctrl.signOut, SignOutState.idle);
    expect(calls, containsAllInOrder([
      'eraseAccountNotifications',
      'reader.erase',
      'clearCookies',
      'clearAppPin',
    ]));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().intersection(accountKeys.toSet()), isEmpty);
  });

  test('WebView cookie retention requires opt-in and never skips logout',
      () async {
    final ctrl = AppController(storage: SettingsService());
    addTearDown(ctrl.dispose);

    await ctrl.withWebView(() async {
      expect(calls.where((call) => call == 'clearCookies'), hasLength(1));
    });
    expect(calls.where((call) => call == 'clearCookies'), hasLength(2));

    await ctrl.updateSettings(ctrl.settings.copyWith(keepWebViewCookies: true));
    calls.clear();
    await ctrl.withWebView(() async {});
    expect(calls, isNot(contains('clearCookies')));

    await ctrl.updateSettings(ctrl.settings.copyWith(keepWebViewCookies: false));
    expect(calls, contains('clearCookies'));

    await ctrl.updateSettings(ctrl.settings.copyWith(keepWebViewCookies: true));
    calls.clear();
    await ctrl.logout();
    expect(calls, contains('clearCookies'));
  });

  testWidgets(
      'forgotten PIN: cancel stays locked; reset discards private routes and supports retry',
      (w) async {
    w.view.devicePixelRatio = 1;
    w.view.physicalSize = const Size(420, 900);
    addTearDown(w.view.resetDevicePixelRatio);
    addTearDown(w.view.resetPhysicalSize);
    await w.pumpWidget(const MeshUpApp());
    await w.pumpAndSettle();
    final demo = find.text('Открыть демо-режим');
    await w.ensureVisible(demo);
    await w.tap(demo);
    await w.pumpAndSettle();
    final shell = find.byType(HomeShell);
    final ctrl = w.widget<HomeShell>(shell).ctrl;
    expect(await ctrl.setupOrChangePin('000000'), true);
    Navigator.of(w.element(shell)).push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Тестовая карточка'))));
    await w.pumpAndSettle();
    expect(find.text('Тестовая карточка'), findsOneWidget);
    ctrl.lockAppNow();
    await w.pumpAndSettle();
    expect(find.text('Тестовая карточка'), findsNothing);
    await w.tap(find.text('Забыли код-пароль?'));
    await w.pumpAndSettle();
    await w.tap(find.text('Отмена'));
    await w.pumpAndSettle();
    expect(find.text('Введите код-пароль'), findsOneWidget);
    expect(ctrl.isAppLocked, true);
    expect(calls, isNot(contains('clearAppPin')));
    await w.tap(find.text('Забыли код-пароль?'));
    await w.pumpAndSettle();
    denyCookieErase = true;
    await w.tap(find.text('Выйти и сбросить'));
    await w.pumpAndSettle();
    expect(ctrl.signOut, SignOutState.failed);
    expect(find.byType(AuthScreen), findsNothing);
    expect(find.text('Тестовая карточка', skipOffstage: false), findsNothing);
    denyCookieErase = false;
    await w.tap(find.text('Повторить удаление'));
    await w.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.text('Тестовая карточка', skipOffstage: false), findsNothing);
    expect(await SettingsService().accountErasePending(), false);
    await w.pumpWidget(const SizedBox());
  });
}

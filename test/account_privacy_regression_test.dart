import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/pinned_material.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/watch_sync_page.dart';
import 'package:meshup_app/features/olympiad_library/library_controller.dart';
import 'package:meshup_app/features/olympiad_library/library_models.dart';
import 'package:meshup_app/features/olympiad_library/public_source_client.dart';

class _LocalStore extends SettingsService {
  @override
  Future<AuthSession?> loadSession() async => const AuthSession(
      token: 'fixture', profileId: 1, studentId: 2, personGuid: 'fixture');
}

class _LocalApi extends MeshApiClient {
  var downloads = 0;
  Completer<Uint8List>? wait;
  @override
  Future<Uint8List> downloadFileBytes(AuthSession session, String url,
      {http.Client Function()? createClient,
      int limit = 20 * 1024 * 1024,
      Duration deadline = const Duration(seconds: 40)}) async {
    downloads++;
    return wait == null ? Uint8List.fromList([1, 2, 3]) : await wait!.future;
  }
}

class _DelayedSource extends PublicSourceClient {
  final started = Completer<void>();
  final response = Completer<List<Publication>>();
  @override
  Future<List<Publication>> load(SourcePage page) {
    if (!started.isCompleted) started.complete();
    return response.future;
  }
}

class _Controller extends AppController {
  _Controller(_LocalApi api) : super(storage: _LocalStore(), api: api);
  @override
  Future<void> refreshAll({bool skipProfileReload = false}) async {}
  @override
  Future<Map<String, dynamic>?> prepareWatchSchedule(
          {DateTime? anchor}) async =>
      {'days': []};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('ru.meshup/native');
  final calls = <MethodCall>[];
  final privateFiles = <String>{};
  var failPrivateErase = false;
  setUp(() {
    calls.clear();
    privateFiles.clear();
    failPrivateErase = false;
    SharedPreferences.setMockInitialValues({
      'meshup.settings.v1':
          jsonEncode(const AppSettings(autoCheckUpdates: false).toJson()),
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'hasAppPin':
        case 'areNotificationsEnabled':
        case 'isBiometricAvailable':
          return false;
        case 'savePrivatePin':
          privateFiles.add(call.arguments['id'] as String);
          return true;
        case 'openPrivatePin':
          return privateFiles.contains(call.arguments['id']);
        case 'removePrivatePin':
          privateFiles.remove(call.arguments['id']);
          return true;
        case 'clearPrivatePins':
          if (failPrivateErase) return false;
          privateFiles.clear();
          return true;
        case 'watchSyncStatus':
          return {
            'ok': true,
            'available': true,
            'connected': true,
            'listenerRegistered': true,
            'permissionGranted': true,
            'nodeId': 'fixture-node',
            'device': 'Тестовые часы',
          };
        case 'watchSendSchedule':
          return {'ok': true, 'message': 'Готово'};
        case 'loadDiaryCache':
          return null;
        default:
          return true;
      }
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
      'logout removes all olympiad owners, preferences and files, keeps appearance; retry is fail-closed',
      () async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in [
      'meshup.publicOlympiads.v1.fixture-A',
      'meshup.publicOlympiads.v1.fixture-B.cache.org',
      'meshup.recommendations.v1.fixture-A'
    ]) {
      await prefs.setString(k, 'fixture');
    }
    await prefs.setBool('device.choice', true);
    final store = SettingsService();
    await store.saveSettings(const AppSettings(
        autoCheckUpdates: false,
        olympiadScoreWatchKeys: ['fixture:contest'],
        hiddenAfterSchoolKeys: ['fixture activity'],
        schoolStaffUrl: 'https://school.example'));
    final ctrl = _Controller(_LocalApi());
    addTearDown(ctrl.dispose);
    await ctrl.init();
    privateFiles.add('sample');
    failPrivateErase = true;
    await ctrl.logout();
    expect(ctrl.signOut, SignOutState.failed);
    expect(await store.accountErasePending(), isTrue);
    expect(calls.map((x) => x.method), isNot(contains('clearAppPin')));
    failPrivateErase = false;
    await ctrl.logout();
    expect(ctrl.signOut, SignOutState.idle);
    expect(await store.accountErasePending(), isFalse);
    expect(privateFiles, isEmpty);
    expect(prefs.getKeys().any((k) => k.contains('fixture')), isFalse);
    expect(prefs.getBool('device.choice'), true);
    expect(ctrl.settings.olympiadScoreWatchKeys, isEmpty);
    expect(ctrl.settings.schoolStaffUrl, isEmpty);
    final saved = await store.loadSettings();
    expect(saved.autoCheckUpdates, isFalse);
    expect(saved.olympiadScoreWatchKeys, isEmpty);
    expect(saved.hiddenAfterSchoolKeys, isEmpty);
    expect((await store.loadSettings()).schoolStaffUrl, isEmpty);
  });

  test(
      'account-bound contest IDs cannot travel in a settings export or be imported',
      () {
    final b = SettingsBackupBundle(
        appVersion: 'test',
        exportedAt: '',
        settings:
            const AppSettings(olympiadScoreWatchKeys: ['fixture:contest']));
    expect(b.toPrettyJson(), isNot(contains('fixture:contest')));
    final j = jsonDecode(b.toPrettyJson()) as Map;
    j['settings']['olympiadScoreWatchKeys'] = ['foreign-fixture'];
    expect(
        SettingsBackupBundle.parse(jsonEncode(j))
            .settings
            .olympiadScoreWatchKeys,
        isEmpty);
  });

  test(
      'portable pins drop external or parameterized file locators; local links are untouched',
      () {
    for (final url in [
      'https://materials.example/path',
      'https://school.mos.ru/file?ticket=fixture',
      'https://school.mos.ru/file#fixture'
    ]) {
      final p = PinnedMaterial(
          id: 'f', subjectKey: 's', subjectName: 'S', title: 'F', url: url);
      expect(p.toJson()['url'], url);
      expect(p.toJson(includeLocalUri: false)['url'], '');
    }
  });

  test('pin, open offline, unpin: bytes never reach public downloads',
      () async {
    final api = _LocalApi();
    final ctrl = _Controller(api);
    addTearDown(ctrl.dispose);
    await ctrl.init();
    const att = LessonAttachment(
        id: 'file', name: 'Задача.pdf', url: 'https://materials.example/file');
    final p =
        await ctrl.pinAttachment(att, subject: 'Тест', cacheOffline: false);
    expect((await ctrl.openPinnedMaterial(p)).opened, true);
    expect(privateFiles, {p.id});
    final restored = ctrl.pinnedMaterials.single;
    expect(restored.hasOfflineCopy, true);
    expect((await ctrl.openPinnedMaterial(restored)).opened, true);
    expect(api.downloads, 1);
    expect(await ctrl.unpinMaterial(p.id), true);
    expect(privateFiles, isEmpty);
    expect(calls.map((c) => c.method), isNot(contains('saveDownload')));
    await expectLater(
        ctrl.openPinnedMaterial(p), throwsA(isA<MeshApiException>()));
  });

  test('late pin downloads cannot repopulate files after unpin or logout',
      () async {
    final api = _LocalApi();
    final ctrl = _Controller(api);
    addTearDown(ctrl.dispose);
    await ctrl.init();
    for (final erase in [false, true]) {
      api.wait = Completer<Uint8List>();
      final p = await ctrl.pinAttachment(
          const LessonAttachment(
              id: 'f', name: 'Тест.pdf', url: 'https://materials.example/f'),
          subject: 'Тест');
      if (erase) {
        await ctrl.logout();
      } else {
        await ctrl.unpinMaterial(p.id);
      }
      api.wait!.complete(Uint8List.fromList([1]));
      await Future<void>.delayed(Duration.zero);
      expect(privateFiles, isEmpty);
    }
    expect(calls.map((c) => c.method), isNot(contains('savePrivatePin')));
    expect(calls.map((c) => c.method), isNot(contains('saveDownload')));
  });

  test(
      'an open organizer screen cannot restore its cache or preferences after logout',
      () async {
    final delayed = _DelayedSource();
    final library = LibraryController('fixture-owner', client: delayed);
    addTearDown(library.dispose);
    await library.init();
    final source =
        library.sources.values.firstWhere((s) => library.pages(s).isNotEmpty);
    final request = library.follow(source, true);
    await delayed.started.future;
    await SettingsService().eraseLocalAccount();
    delayed.response.complete([]);
    await request;
    await library.favorite(source, true);
    final prefs = await SharedPreferences.getInstance();
    expect(
        prefs.getKeys().any((k) => k.startsWith('meshup.publicOlympiads.v1.')),
        isFalse);
  });

  testWidgets(
      'watch settings: opening/cancelling does not send; confirmation binds named node and pupil',
      (t) async {
    final ctrl = _Controller(_LocalApi());
    addTearDown(ctrl.dispose);
    await ctrl.init();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(540, 1250);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(home: WatchSyncPage(ctrl: ctrl)));
    await t.pumpAndSettle();
    final schedule = find.text('Обновление расписания');
    await t.ensureVisible(schedule);
    await t.pumpAndSettle();
    await t.tap(schedule.hitTestable());
    await t.pumpAndSettle();
    final btn = find.text('Отправить через Mi Fitness');
    await t.ensureVisible(btn);
    await t.pumpAndSettle();
    for (var i = 0; i < 10 && btn.hitTestable().evaluate().isEmpty; i++) {
      await t.drag(find.byType(ListView).first, const Offset(0, -180));
      await t.pumpAndSettle();
    }
    await t.tap(btn.hitTestable());
    // The disabled send button animates while confirmation is open.
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(find.text('Передать расписание?'), findsOneWidget);
    expect(find.textContaining('Тестовые часы.'), findsOneWidget);
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    expect(calls.where((c) => c.method == 'watchSendSchedule'), isEmpty);
    await t.ensureVisible(btn);
    await t.pumpAndSettle();
    for (var i = 0; i < 10 && btn.hitTestable().evaluate().isEmpty; i++) {
      await t.drag(find.byType(ListView).first, const Offset(0, -180));
      await t.pumpAndSettle();
    }
    await t.tap(btn.hitTestable());
    // The disabled send button animates while confirmation is open.
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    await t.tap(find.text('Передать', skipOffstage: false));
    await t.pumpAndSettle();
    final sent = calls.singleWhere((c) => c.method == 'watchSendSchedule');
    expect(sent.arguments['node'], 'fixture-node');
    expect(sent.arguments['owner'], ctrl.watchShareOwner);
    expect((sent.arguments as Map).containsKey('token'), isFalse);
    await t.pumpWidget(const SizedBox());
  });
}

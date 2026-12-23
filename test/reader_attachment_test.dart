import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/pinned_material.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/features/local_reader/reader_store.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/widgets/lesson_attachment_row.dart';
import 'package:meshup_app/ui/widgets/pinned_materials_widgets.dart';

Uint8List text(String s) => Uint8List.fromList(utf8.encode(s));
const att = LessonAttachment(
  id: 'synthetic',
  name: 'Материал.TXT',
  url: 'https://school.mos.ru/synthetic/document?fixture=1',
);
const fixtureSession = AuthSession(
    token: 'fixture', profileId: 1, studentId: 2, personGuid: 'local-fixture');
const pinned = PinnedMaterial(
  id: 'synthetic-pin',
  subjectKey: 'subject',
  subjectName: 'Предмет',
  title: 'Книга',
  originalFileName: 'reader.txt',
  url: 'https://school.mos.ru/synthetic/pin',
  localUri: PinnedMaterial.privateCopy,
);

class FixtureApi extends MeshApiClient {
  final urls = <String>[];
  final limits = <int>[];
  Completer<Uint8List>? wait;
  Uint8List data = text('Синтетическое вложение для проверки.');
  @override
  Future<Uint8List> downloadFileBytes(
    AuthSession session,
    String url, {
    http.Client Function()? createClient,
    int limit = 20 * 1024 * 1024,
    Duration deadline = const Duration(seconds: 40),
  }) async {
    urls.add(url);
    limits.add(limit);
    return wait != null ? await wait!.future : data;
  }
}

class FixtureStore extends SettingsService {
  @override
  Future<AuthSession?> loadSession() async => fixtureSession;
  @override
  Future<AppSettings> loadSettings() async => const AppSettings(
      autoCheckUpdates: false,
      offlineCacheEnabled: false,
      notificationsEnabled: false);
}

class FixtureCtrl extends AppController {
  FixtureCtrl(FixtureApi api) : super(api: api, storage: FixtureStore());
  AuthSession? fixture = fixtureSession;
  @override
  Future<void> refreshAll({bool skipProfileReload = false}) async {}
  @override
  AuthSession? get session => fixture;
  @override
  bool get isAuthenticated => fixture?.isAuthenticated == true;
  bool locked = false;
  @override
  bool get isAppLocked => locked || super.isAppLocked;
  void changeOwner() {
    fixture = fixture!.copyWith(studentId: 3, personGuid: 'other');
    notifyListeners();
  }

  void lock() {
    locked = true;
    notifyListeners();
  }
}

Widget lesson(FixtureCtrl ctrl, {LessonAttachment attachment = att}) =>
    MaterialApp(
      home: Scaffold(
        body: LessonAttachmentRow(
          ctrl: ctrl,
          attachment: attachment,
          subject: 'Предмет',
          teacher: '',
          dateIso: '2026-01-01',
          canPin: false,
        ),
      ),
    );

Widget pin(FixtureCtrl ctrl, PinnedMaterial item) => MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () =>
                openPinnedMaterialWithFeedback(context, ctrl, item),
            child: const Text('Закреплённое'),
          ),
        ),
      ),
    );

Future<void> chooseInternal(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.tap(find.text('Читать здесь'));
    // compute() runs in a real isolate, and the route is pushed when it returns.
    for (var i = 0;
        i < 100 &&
            find
                .text('Временное чтение · не сохранено на полку')
                .evaluate()
                .isEmpty;
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const reader = ReaderStore.channel;
  const native = MethodChannel('ru.meshup/native');
  final calls = <MethodCall>[];
  final nativeCalls = <MethodCall>[];
  late FixtureApi api;
  late FixtureCtrl ctrl;
  setUp(() {
    calls.clear();
    nativeCalls.clear();
    api = FixtureApi();
    ctrl = FixtureCtrl(api);
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      if (call.method == 'readAttachmentPin')
        return text('Содержимое уже закреплённого файла.');
      if (call.method == 'decodeAttachmentEpub')
        return {
          'name': call.arguments['name'],
          'entries': {
            'mimetype': text('application/epub+zip'),
            'META-INF/container.xml': text(
              '<container><rootfiles><rootfile full-path="package.opf"/></rootfiles></container>',
            ),
            'package.opf': text(
              '<package><manifest><item id="a" href="a.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/></spine></package>',
            ),
            'a.xhtml': text(
              '<html><body><h1>Глава</h1><p>Синтетический EPUB.</p></body></html>',
            ),
          },
        };
      return true;
    });
    messenger.setMockMethodCallHandler(native, (call) async {
      nativeCalls.add(call);
      if (call.method == 'verifyAppPin') return {'ok': true};
      if (const {'hasAppPin', 'isBiometricAvailable', 'areNotificationsEnabled'}
          .contains(call.method)) return false;
      if (call.method == 'loadDiaryCache') return null;
      return true;
    });
  });
  tearDown(() {
    ctrl.dispose();
    messenger.setMockMethodCallHandler(reader, null);
    messenger.setMockMethodCallHandler(native, null);
  });

  testWidgets(
    'Lesson/homework shared row asks first; cancellation does no network or disk write',
    (tester) async {
      await tester.pumpWidget(lesson(ctrl));
      await tester.tap(find.text(att.name));
      await tester.pumpAndSettle();
      expect(find.text('Как открыть вложение?'), findsOneWidget);
      expect(api.urls, isEmpty);
      expect(calls, isEmpty);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(api.urls, isEmpty);
      expect(calls, isEmpty);
      expect(nativeCalls, isEmpty);
    },
  );

  testWidgets(
    'Lesson TXT internal preview is temporary; reading and bookmarking never save to shelf',
    (tester) async {
      await tester.pumpWidget(lesson(ctrl));
      await tester.tap(find.text(att.name));
      await tester.pumpAndSettle();
      await chooseInternal(tester);
      expect(
        find.textContaining('Синтетическое вложение для проверки.'),
        findsOneWidget,
      );
      expect(
        find.text('Временное чтение · не сохранено на полку'),
        findsOneWidget,
      );
      expect(api.urls, [att.url]);
      expect(api.limits, [2 * 1024 * 1024]);
      await tester.tap(find.byTooltip('Закладка'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(nativeCalls, isEmpty);
      ctrl.lock();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Синтетическое вложение для проверки.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Explicit external opening sends only bounded file bytes, safe name and owner',
    (tester) async {
      await tester.pumpWidget(lesson(ctrl));
      await tester.tap(find.text(att.name));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Другое приложение'));
      await tester.pumpAndSettle();
      expect(api.urls, [att.url]);
      expect(api.limits, [2 * 1024 * 1024]);
      expect(calls.map((x) => x.method), ['openAttachmentExternal']);
      final args = calls.single.arguments as Map;
      expect(args.keys.toSet(), {'owner', 'name', 'bytes', 'ttlMs'});
      expect(args['owner'], matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(args['name'], 'document.txt');
      expect(args['ttlMs'], 120000);
      expect(args['bytes'], api.data);
      expect(nativeCalls, isEmpty);
    },
  );

  testWidgets(
    'Pinned cached TXT uses private read without fetch or cache rewrite',
    (tester) async {
      final owned = pinned.copyWith(
          readerOwnerHash: readerOwnerForSession(fixtureSession));
      SharedPreferences.setMockInitialValues({
        'meshup.pinned_materials.v1': jsonEncode([owned.toJson()])
      });
      await tester.runAsync(() async {
        await ctrl.init();
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
      calls.clear();
      nativeCalls.clear();
      final restored = ctrl.pinnedMaterials.single;
      expect(restored.readerOwnerHash, readerOwnerForSession(ctrl.session));
      await tester.pumpWidget(pin(ctrl, restored));
      await tester.tap(find.text('Закреплённое'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(api.urls, isEmpty);
      await chooseInternal(tester);
      expect(
        find.textContaining('Содержимое уже закреплённого файла.'),
        findsOneWidget,
      );
      expect(calls.map((x) => x.method), ['readAttachmentPin']);
      expect(api.urls, isEmpty);
      expect(nativeCalls, isEmpty);
    },
  );

  testWidgets(
    'EPUB transient opener uses bounded download and existing archive bridge',
    (tester) async {
      const book = LessonAttachment(
        id: 'epub',
        name: 'Книга.epub',
        url: 'https://school.mos.ru/synthetic/epub',
      );
      api.data = Uint8List.fromList(
        [1, 2, 3],
      ); // native archive decoder mocked; JVM fixture exercises actual ZIP code
      await tester.pumpWidget(lesson(ctrl, attachment: book));
      await tester.tap(find.text(book.name));
      await tester.pumpAndSettle();
      await chooseInternal(tester);
      expect(find.textContaining('Синтетический EPUB.'), findsOneWidget);
      expect(api.limits, [12 * 1024 * 1024]);
      expect(calls.map((x) => x.method), ['decodeAttachmentEpub']);
      expect(nativeCalls, isEmpty);
    },
  );

  testWidgets(
    'Delayed download after selected identity changes cannot launch reader or external VIEW',
    (tester) async {
      api.wait = Completer<Uint8List>();
      await tester.pumpWidget(lesson(ctrl));
      await tester.tap(find.text(att.name));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Другое приложение'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(api.urls, [att.url]);
      ctrl.changeOwner();
      api.wait!.complete(text('старое вложение'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(nativeCalls, isEmpty);
      expect(find.textContaining('старое вложение'), findsNothing);
    },
  );
  test(
      'Actual controller lock invalidates opening tickets even if quickly unlocked',
      () async {
    expect(await ctrl.setupOrChangePin('1234'), true);
    final ticket = ctrl.readerAttachmentTicket!;
    final owner = readerOwnerForSession(ctrl.session)!;
    api.wait = Completer<Uint8List>();
    final loading = ctrl.readReaderAttachment(ticket,
        owner: owner, format: 'txt', attachment: att);
    final rejected = expectLater(loading, throwsA(isA<MeshApiException>()));
    expect(api.urls, [att.url]);
    ctrl.lockAppNow();
    expect(ctrl.readerAttachmentTicket, isNull);
    expect((await ctrl.verifyPin('1234', unlockOnSuccess: true)).ok, true);
    expect(ctrl.readerAttachmentTicket, isNot(ticket));
    api.wait!.complete(text('старое вложение'));
    await rejected;
    expect(calls.map((x) => x.method), contains('revokeAttachmentAccess'));
    expect(
        calls.map((x) => x.method), isNot(contains('openAttachmentExternal')));
  });
  test(
      'A pinned TXT cannot be read or re-bound by student B in same profile; re-pin creates a new id',
      () async {
    await ctrl.init();
    final initiallyPinned =
        await ctrl.pinAttachment(att, subject: 'Предмет', cacheOffline: true);
    for (var i = 0;
        i < 100 && !ctrl.pinnedMaterials.single.hasOfflineCopy;
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final a = ctrl.pinnedMaterials.single;
    expect(a.id, initiallyPinned.id);
    expect(a.hasOfflineCopy, true);
    final ownerA = readerOwnerForSession(fixtureSession)!;
    expect(a.readerOwnerHash, ownerA);
    expect(ctrl.canReadPinnedAttachment(a), true);
    final written =
        nativeCalls.singleWhere((c) => c.method == 'savePrivatePin');
    expect(written.arguments['id'], 'reader:$ownerA:${a.id}');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('meshup.pinned_materials.v1'), contains(ownerA));
    calls.clear();
    api.urls.clear();
    nativeCalls.clear();
    ctrl.changeOwner();
    final ownerB = readerOwnerForSession(ctrl.session)!;
    expect(ownerB, isNot(ownerA));
    expect(ctrl.pinnedMaterials, isEmpty);
    expect(ctrl.canReadPinnedAttachment(a), false);
    expect(
        ctrl.findPinnedAttachment(subject: 'Предмет', attachment: att), isNull);
    await expectLater(
        ctrl.readReaderAttachment(ctrl.readerAttachmentTicket!,
            owner: ownerB, format: 'txt', pinned: a),
        throwsA(isA<MeshApiException>()));
    expect(api.urls, isEmpty);
    expect(calls.map((x) => x.method), isNot(contains('readAttachmentPin')));
    expect(
        calls.map((x) => x.method), isNot(contains('openAttachmentExternal')));
    final b =
        await ctrl.pinAttachment(att, subject: 'Предмет', cacheOffline: false);
    expect(b.id, isNot(a.id));
    expect(b.readerOwnerHash, ownerB);
    expect(b.hasOfflineCopy, false);
    expect(ctrl.pinnedMaterials.map((p) => p.id), [b.id]);
  });

  testWidgets(
      'Unbound legacy pinned TXT offers re-pin without any choice, network or private-cache read',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'meshup.pinned_materials.v1': jsonEncode([pinned.toJson()])
    });
    await tester.runAsync(() async {
      await ctrl.init();
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pump();
    calls.clear();
    api.urls.clear();
    nativeCalls.clear();
    final legacy = ctrl.pinnedMaterials.single;
    expect(legacy.readerOwnerHash, isEmpty);
    await tester.pumpWidget(pin(ctrl, legacy));
    await tester.tap(find.text('Закреплённое'));
    await tester.pumpAndSettle();
    expect(find.text('Как открыть вложение?'), findsNothing);
    expect(find.textContaining('закрепите его заново'), findsOneWidget);
    expect(api.urls, isEmpty);
    expect(calls, isEmpty);
  });

  test(
      'Reader owner never travels in backups; importer cannot inject owner or preserve a cache',
      () async {
    final owner = readerOwnerForSession(fixtureSession)!;
    final owned = pinned.copyWith(readerOwnerHash: owner);
    expect(owned.toJson()['readerOwnerHash'], owner);
    expect(owned.toJson(includeLocalUri: false).containsKey('readerOwnerHash'),
        false);
    final imported =
        PinnedMaterial.fromJson(owned.toJson(), allowLocalUri: false);
    expect(imported.readerOwnerHash, isEmpty);
    expect(imported.hasOfflineCopy, false);
    await ctrl.init();
    await ctrl.applySettingsBackup(
        SettingsBackupBundle(
            appVersion: 'test',
            exportedAt: '',
            settings: ctrl.settings,
            pinnedMaterials: [owned]),
        mergeLists: false);
    final saved = ctrl.pinnedMaterials.single;
    expect(saved.readerOwnerHash, isEmpty);
    expect(saved.hasOfflineCopy, false);
    expect(ctrl.canReadPinnedAttachment(saved), false);
  });
  test(
      'Demo external flow passes only sample format and TTL, never caller filename or bytes',
      () async {
    expect(
        await ReaderStore.openExternalAttachment(
            'demo', 'sample.txt', text('synthetic sample supplied by the UI')),
        true);
    expect(calls.single.method, 'openDemoAttachmentExternal');
    expect(calls.single.arguments, {'format': 'txt', 'ttlMs': 120000});
    calls.clear();
    expect(
        await ReaderStore.openExternalAttachment(
            'demo', 'sample.epub', Uint8List.fromList([1])),
        false);
    expect(calls, isEmpty);
  });
}

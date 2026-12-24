import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/features/book_catalog/catalog.dart';
import 'package:meshup_app/features/book_catalog/library_body.dart';
import 'package:meshup_app/features/book_catalog/online_source.dart';
import 'package:meshup_app/features/local_reader/reader.dart';
import 'package:meshup_app/features/local_reader/reader_model.dart';
import 'package:meshup_app/features/local_reader/reader_store.dart';
import 'package:meshup_app/state/app_controller.dart';

import 'book_catalog_http_test.dart' as http_fixture;

const _editionId = 'swan-5773581';
const _title = 'Лебедь, щука и рак';
const _sha = 'ee3952d8b9a45a52e2fdbadf1a0a0a58e4249c1241dd71045e76a79df38cfb69';
const _firstLine = 'Когда в товарищах согласья нет';

class _Controller extends AppController {
  @override
  AuthSession? get session => const AuthSession(
      token: 'synthetic-local-session',
      profileId: 41,
      studentId: 42,
      personGuid: 'local-fixture');
  bool locked = false;
  @override
  bool get isAppLocked => locked;
  void setLocked(bool value) {
    locked = value;
    notifyListeners();
  }
}

/// Network never leaves the test process. GET handling, JSON/HTML extraction,
/// revision and SHA verification are the actual production implementations.
class _Transport {
  _Transport(this.text);
  final String text;
  final List<Uri> urls = [];
  final List<http_fixture.FakeClient> clients = [];
  HttpClient create() {
    final client = _RoutingClient(this);
    clients.add(client);
    return client;
  }

  http_fixture.FakeResponse response(Uri uri) {
    urls.add(uri);
    expect(uri.scheme, 'https');
    expect(uri.host, 'raw.githubusercontent.com');
    expect(uri, WikisourceClient.canonicalUri(_editionId));
    return http_fixture.FakeResponse(utf8.encode(text), type: 'text/plain');
  }
}

class _RoutingClient extends http_fixture.FakeClient {
  _RoutingClient(this.transport) : super(http_fixture.FakeResponse([]));
  final _Transport transport;
  http_fixture.FakeRequest? actual;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    uri = url;
    return actual = http_fixture.FakeRequest(transport.response(url));
  }
}

/// Let the genuine HTTP response and inert extraction finish, then delay
/// delivery to loadBook. A late cancellation must still block the shelf write.
class _GateWiki extends WikisourceClient {
  _GateWiki(_Transport transport, {required this.hold})
      : super(clientFactory: transport.create);
  final bool hold;
  final extracted = Completer<void>();
  final release = Completer<void>();
  @override
  Future<Uint8List> canonicalText(
      {required String editionId, required int expectedSize}) async {
    final bytes = await super
        .canonicalText(editionId: editionId, expectedSize: expectedSize);
    expect(sha256.convert(bytes).toString(), _sha);
    if (!extracted.isCompleted) extracted.complete();
    if (hold) await release.future;
    return bytes;
  }
}

Future<void> _settleUI(WidgetTester tester) async {
  for (final ms in [1, 16, 400, 350, 16]) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

Future<void> _waitReal(WidgetTester tester, Future<void> Function() action,
    bool Function() ready) async {
  await tester.runAsync(() async {
    await action();
    await tester.pump();
    for (var i = 0; i < 400 && !ready(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 15));
      await tester.pump();
    }
  });
  expect(ready(), isTrue);
  await tester.pump();
}

Future<void> _searchAndChoose(WidgetTester tester, _Transport transport) async {
  final input = find.byKey(const ValueKey('catalog_search'));
  await tester.ensureVisible(input);
  await tester.enterText(input, _title);
  await _settleUI(tester);
  expect(transport.urls, isEmpty);
  FocusManager.instance.primaryFocus?.unfocus();
  await _settleUI(tester);
  final tile = find.byKey(const ValueKey('edition_swan-5773581'));
  final scroll = find
      .descendant(
          of: find.byType(CustomScrollView), matching: find.byType(Scrollable))
      .first;
  await tester.scrollUntilVisible(tile, 160, scrollable: scroll);
  await tester.tap(tile);
  await _settleUI(tester);
  expect(transport.urls, isEmpty);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const reader = ReaderStore.channel;
  late Uint8List fixture;
  late String original;
  late _Controller ctrl;
  late List<MethodCall> calls;
  String? persisted;
  setUp(() {
    fixture = File('book_library/v1/swan-5773581.txt').readAsBytesSync();
    original = utf8.decode(fixture);
    expect(fixture.length, 751);
    expect(sha256.convert(fixture).toString(), _sha);
    final edition = BookCatalog.approvedOnline.editions
        .singleWhere((e) => e.id == _editionId);
    expect(edition.sha, _sha);
    expect(edition.sizeBytes, fixture.length);
    ctrl = _Controller();
    calls = [];
    persisted = null;
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      if (call.method == 'load') return persisted;
      if (call.method == 'save') {
        persisted = call.arguments['payload'] as String;
        return true;
      }
      return true;
    });
  });
  tearDown(() {
    ctrl.dispose();
    messenger.setMockMethodCallHandler(reader, null);
  });

  testWidgets(
      'Real local search and pinned tag download saves exact verified book; recreate offline, read and bookmark without network',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final transport = _Transport(original);
    final wiki = _GateWiki(transport, hold: false);
    await tester.pumpWidget(
        MaterialApp(home: LocalReaderLibrary(ctrl: ctrl, wikiClient: wiki)));
    await _settleUI(tester);
    expect(calls.map((x) => x.method), ['load']);
    await _searchAndChoose(tester, transport);
    final save = find.text('Скачать на мою полку');
    await tester.ensureVisible(save);
    await _waitReal(tester, () => tester.tap(save), () => persisted != null);
    await _settleUI(tester);
    expect(transport.urls, [WikisourceClient.canonicalUri(_editionId)]);
    expect(calls.map((x) => x.method), ['load', 'save']);
    final saved = ReaderShelf.decode(persisted);
    expect(saved.lastReadIndex, isNull);
    final book = saved.books.single;
    expect(book.catalogEditionId, _editionId);
    final expected = parseReaderFile({'name': 'test.txt', 'bytes': fixture});
    expect(book.chapters.map((c) => c.pages),
        expected.chapters.map((c) => c.pages));
    for (final client in transport.clients) {
      expect(client.closed, true);
      final request = (client as _RoutingClient).actual!;
      expect(request.followRedirects, false);
      expect(request.headers.recorded.keys.toSet(),
          {'accept', 'accept-encoding', 'user-agent'});
    }
    // Dispose the entire library, not just switch views. Fresh owner-bound
    // load comes from mock native private storage, not a retained in-memory book.
    await tester.pumpWidget(const SizedBox.shrink());
    await _settleUI(tester);
    var offlineCalls = 0;
    final forbidden = WikisourceClient(clientFactory: () {
      offlineCalls++;
      throw StateError('No network is available offline');
    });
    final callsBefore = calls.length;
    await tester.pumpWidget(MaterialApp(
        home: LocalReaderLibrary(ctrl: ctrl, wikiClient: forbidden)));
    await _settleUI(tester);
    expect(calls.skip(callsBefore).map((x) => x.method), ['load']);
    final shelfButton = find.text('Моя полка · 1');
    await tester.ensureVisible(shelfButton);
    await tester.tap(shelfButton);
    await _settleUI(tester);
    final tile = find.text(_title).last;
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await _settleUI(tester);
    expect(find.textContaining(_firstLine), findsOneWidget);
    expect(find.text('Временное чтение · не сохранено на полку'), findsNothing);
    await tester.tap(find.byTooltip('Закладка'));
    await _settleUI(tester);
    expect(ReaderShelf.decode(persisted).books.single.bookmarks, {'0:0'});
    expect(offlineCalls, 0);
    expect(transport.urls.length, 1);
    final owners = calls
        .where((c) => c.method == 'load')
        .map((c) => c.arguments['owner'])
        .toSet();
    expect(owners.length, 1);
    expect(owners.single, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(
        calls
            .where((c) => c.method == 'save')
            .every((c) => c.arguments['owner'] == owners.single),
        true);
  });

  for (final scenario in [('background', true), ('lock', true)]) {
    final (interruption, saveOnly) = scenario;
    testWidgets(
        'Completed public text for ${saveOnly ? 'save' : 'preview'} after $interruption and quick return never saves stale book or opens route',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final transport = _Transport(original);
      final wiki = _GateWiki(transport, hold: true);
      await tester.pumpWidget(
          MaterialApp(home: LocalReaderLibrary(ctrl: ctrl, wikiClient: wiki)));
      await _settleUI(tester);
      await _searchAndChoose(tester, transport);
      final action = find.text('Скачать на мою полку');
      await tester.ensureVisible(action);
      await _waitReal(
          tester, () => tester.tap(action), () => wiki.extracted.isCompleted);
      expect(transport.urls.length, 1);
      expect(persisted, isNull);
      if (interruption == 'background') {
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      } else {
        ctrl.setLocked(true);
        await tester.pump();
        ctrl.setLocked(false);
      }
      await tester.pump();
      // Simulates isolate/verified text finishing after cancellation even if
      // the public GET response itself has already been closed.
      await _waitReal(tester, () async {
        wiki.release.complete();
      }, () {
        final body = find.byType(CatalogLibraryBody);
        return body.evaluate().length == 1 &&
            !tester.widget<CatalogLibraryBody>(body).busy;
      });
      await _settleUI(tester);
      expect(calls.map((x) => x.method), ['load']);
      expect(persisted, isNull);
      expect(find.textContaining(_firstLine), findsNothing);
      expect(
          find.text('Временное чтение · не сохранено на полку'), findsNothing);
    });
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/features/local_reader/reader.dart';
import 'package:meshup_app/features/local_reader/reader_model.dart';
import 'package:meshup_app/features/local_reader/reader_store.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));
Map<String, Object> txt(String text) =>
    {'name': 'Локальный.txt', 'bytes': bytes(text)};
Map<String, Object> epub() => {
      'name': 'Пример.epub',
      'entries': {
        'mimetype': bytes('application/epub+zip'),
        'META-INF/container.xml': bytes(
            '<container><rootfiles><rootfile full-path="OPS/package.opf"/></rootfiles></container>'),
        'OPS/package.opf': bytes(
            '<package><manifest><item id="a" href="a.xhtml" media-type="application/xhtml+xml"/><item id="b" href="b.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/><itemref idref="b"/></spine></package>'),
        'OPS/a.xhtml': bytes(
            '<html xmlns="http://www.w3.org/1999/xhtml"><body><h1>Первая глава</h1><p>Синтетический текст.</p></body></html>'),
        'OPS/b.xhtml': bytes(
            '<html xmlns="http://www.w3.org/1999/xhtml"><body><h1>Вторая глава</h1><p>Локальный пример.</p></body></html>'),
      }
    };

class FixtureController extends AppController {
  AuthSession? fixture = const AuthSession(
      token: 'fixture',
      profileId: 1,
      studentId: 2,
      personGuid: 'local-fixture');
  @override
  AuthSession? get session => fixture;
  void changeAccount() {
    fixture = fixture!.copyWith(studentId: 3, personGuid: 'second-fixture');
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const native = MethodChannel('ru.meshup/native');
  const reader = ReaderStore.channel;

  test('TXT UTF-8, bounded pagination and a plain-text shelf roundtrip', () {
    final book =
        parseReaderFile(txt(List.filled(500, 'Местный текст.').join(' ')));
    expect(book.totalPages, greaterThan(2));
    book.page = 1;
    book.bookmarks.add(book.position);
    final shelf = ReaderShelf(books: [book], theme: 2, scale: 1.2);
    final restored = ReaderShelf.decode(shelf.encode());
    expect(restored.books.single.page, 1);
    expect(restored.books.single.bookmarks, {'0:1'});
    expect(restored.books.single.chapters.first.pages.first,
        contains('Местный текст.'));
    expect(restored.scale, 1.2);
    expect(restored.theme, 2);
  });

  test(
      'EPUB spine order supplies chapter navigation, FB2 sections supply titles',
      () {
    final book = parseReaderFile(epub());
    expect(book.chapters.map((c) => c.title), ['Первая глава', 'Вторая глава']);
    expect(book.chapters.last.pages.single, contains('Локальный пример.'));
    final fb = parseReaderFile({
      'name': 'test.fb2',
      'bytes': bytes(
          '<FictionBook><body><section><title><p>Раздел</p></title><p>Локальный текст</p></section></body></FictionBook>')
    });
    expect(fb.chapters.single.title, 'Раздел');
    expect(fb.chapters.single.pages.single, contains('Локальный текст'));
  });

  test('Ordinary malformed/unsupported input and small test limits reject', () {
    expect(() => parseReaderFile(txt('обычный текст'), xmlLimit: 3),
        throwsFormatException);
    expect(() => parseReaderFile(txt('обычный текст'), textLimit: 2),
        throwsFormatException);
    expect(
        () =>
            parseReaderFile({'name': 'book.pdf', 'bytes': bytes('not a PDF')}),
        throwsFormatException);
    expect(
        () => parseReaderFile(
            {'name': 'book.fb2', 'bytes': bytes('<нет закрытия>')}),
        throwsA(anything));
    expect(() => parseReaderFile({'name': 'book.epub', 'entries': {}}),
        throwsFormatException);
  });

  testWidgets(
      'Real reader route, explicit picker cancellation, TOC, bookmarking, search, account isolation',
      (tester) async {
    final calls = <MethodCall>[];
    final shelf = ReaderShelf(books: [parseReaderFile(epub())]);
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      if (call.method == 'load') return shelf.encode();
      if (call.method == 'pick') return null;
      return true;
    });
    final ctrl = FixtureController();
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => openLocalReader(context, ctrl),
                    child: const Text('Читать'))))));
    await tester.tap(find.text('Читать'));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), ['load']);
    expect(find.text('Пример.epub'), findsOneWidget);
    await tester.tap(find.text('Выбрать файл TXT / EPUB / FB2'));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), ['load', 'pick']);
    await tester.tap(find.text('Пример.epub'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Синтетический текст.'), findsOneWidget);
    await tester.tap(find.byTooltip('Закладка'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'save');
    final saved = ReaderShelf.decode(calls.last.arguments['payload'] as String);
    expect(saved.books.single.bookmarks, {'0:0'});
    await tester.tap(find.byTooltip('Настройки чтения'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оглавление'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Вторая глава'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Локальный пример.'), findsOneWidget);
    await tester.tap(find.byTooltip('Настройки чтения'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Поиск'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Синтетический');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Первая глава · страница 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Синтетический текст.'), findsOneWidget);
    ctrl.changeAccount();
    await tester.pumpAndSettle();
    expect(find.textContaining('Синтетический текст.'), findsNothing);
    expect(find.text('Полка недоступна для текущего профиля'), findsOneWidget);
    expect(calls.first.arguments['owner'], matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  testWidgets('Explicit import and deletion run through the local shelf UI',
      (tester) async {
    final ctrl = FixtureController();
    String? payload;
    var picks = 0;
    messenger.setMockMethodCallHandler(reader, (call) async {
      switch (call.method) {
        case 'pick':
          picks++;
          return txt('Доброкачественная тестовая книга.');
        case 'load':
          return payload;
        case 'save':
          payload = call.arguments['payload'] as String;
          return true;
      }
      return null;
    });
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => openLocalReader(context, ctrl),
                    child: const Text('Читать'))))));
    await tester.tap(find.text('Читать'));
    await tester.pumpAndSettle();
    expect(picks, 0);
    await tester.runAsync(() async {
      await tester.tap(find.text('Выбрать файл TXT / EPUB / FB2'));
      for (var i = 0; i < 100 && payload == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(picks, 1);
    expect(ReaderShelf.decode(payload).books.single.name, 'Локальный.txt');
    await tester.tap(find.byTooltip('Удалить книгу'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(ReaderShelf.decode(payload).books, isEmpty);
    expect(find.text('На полке пока нет книг'), findsOneWidget);
  });

  test(
      'secure logout awaits reader erasure, blocks PIN cleanup on reader failure, then retries',
      () async {
    SharedPreferences.setMockInitialValues({});
    var eraseWorks = false;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(native, (call) async {
      calls.add(call.method);
      return true;
    });
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call.method);
      return eraseWorks;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(native, null));
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    final settings = SettingsService();
    await expectLater(settings.eraseLocalAccount(), throwsStateError);
    expect(await settings.accountErasePending(), true);
    expect(calls, contains('erase'));
    expect(calls, isNot(contains('clearAppPin')));
    eraseWorks = true;
    await settings.eraseLocalAccount();
    expect(await settings.accountErasePending(), false);
    expect(calls, contains('clearAppPin'));
  });

  test('demo uses no persistence channel, real shelves are keyed independently',
      () async {
    final owners = <String, String>{};
    messenger.setMockMethodCallHandler(reader, (call) async {
      if (call.method == 'save') {
        owners[call.arguments['owner'] as String] =
            call.arguments['payload'] as String;
        return true;
      }
      if (call.method == 'load') return owners[call.arguments['owner']];
      if (call.method == 'erase') {
        owners.clear();
        return true;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    final demo = ReaderStore('demo');
    final a = ReaderStore('a'), b = ReaderStore('b');
    final sample =
        ReaderShelf(books: [parseReaderFile(txt('локальный пример'))]);
    await demo.save(sample);
    expect(owners, isEmpty);
    await a.save(sample);
    expect((await a.load()).books.length, 1);
    expect((await b.load()).books, isEmpty);
    await ReaderStore.eraseAccount();
    expect(owners, isEmpty);
  });
}

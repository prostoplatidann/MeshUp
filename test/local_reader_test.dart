import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/ui/studio/tab_destinations.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/features/local_reader/reader.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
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
  bool fixtureLocked = false;
  @override
  bool get isAppLocked => fixtureLocked;
  void setLocked(bool locked) {
    fixtureLocked = locked;
    notifyListeners();
  }

  bool readerTabEnabled = false;
  @override
  List<NavTabId> get activeNavTabs => readerTabEnabled
      ? [...super.activeNavTabs, NavTabId.reader]
      : super.activeNavTabs;
  void changeAccount() {
    fixture = fixture!.copyWith(studentId: 3, personGuid: 'second-fixture');
    notifyListeners();
  }
}

Future<void> tapAndWaitForAsset(
    WidgetTester tester, Finder trigger, Finder completed) async {
  await tester.runAsync(() async {
    await tester.tap(trigger);
    for (var i = 0; i < 100 && completed.evaluate().isEmpty; i++) {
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
    await tester.ensureVisible(find.text('Моя полка · 1'));
    await tester.tap(find.text('Моя полка · 1'));
    await tester.pumpAndSettle();
    final import = find.text('Выбрать файл TXT / EPUB / FB2');
    await tester.ensureVisible(import);
    await tester.tap(import);
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), ['load', 'pick']);
    // Header and shelf card can show the same title; open the actual card.
    final bookTile = find.text('Пример.epub').last;
    await tester.ensureVisible(bookTile);
    await tester.tap(bookTile);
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
    await tester.ensureVisible(find.text('Моя полка · 0'));
    await tester.tap(find.text('Моя полка · 0'));
    await tester.pumpAndSettle();
    final import = find.text('Выбрать файл TXT / EPUB / FB2');
    await tester.ensureVisible(import);
    await tester.runAsync(() async {
      await tester.tap(import);
      for (var i = 0; i < 100 && payload == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(picks, 1);
    expect(ReaderShelf.decode(payload).books.single.name, 'Локальный.txt');
    final actions = find.byTooltip('Действия с книгой');
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить с полки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(ReaderShelf.decode(payload).books, isEmpty);
    expect(find.text('Полка ждёт первую книгу'), findsOneWidget);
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
  testWidgets('Only one owner library instance may load and write a shelf',
      (tester) async {
    final ctrl = FixtureController();
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      if (call.method == 'load') return ReaderShelf().encode();
      return true;
    });
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Row(children: [
      Expanded(child: LocalReaderLibrary(ctrl: ctrl, embedded: true)),
      Expanded(child: LocalReaderLibrary(ctrl: ctrl, embedded: true))
    ]))));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), ['load']);
    expect(find.text('Полка уже открыта во вкладке книг'), findsOneWidget);
  });

  test('Catalog edition identity stays with an explicit shelf entry', () {
    final parsed = parseReaderFile(txt('Нейтральное издание'));
    final book = ReaderBook(parsed.name, parsed.chapters,
        catalogEditionId: 'edition.demo-1');
    final restored =
        ReaderShelf.decode(ReaderShelf(books: [book]).encode()).books.single;
    expect(restored.catalogEditionId, 'edition.demo-1');
    final ordinary =
        ReaderShelf.decode(ReaderShelf(books: [parsed]).encode()).books.single;
    expect(ordinary.catalogEditionId, isNull);
  });
  testWidgets(
      'Active optional reader tab is selected rather than opening a second library route',
      (tester) async {
    final ctrl = FixtureController()..readerTabEnabled = true;
    final destinations = <NavTabId>[];
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    await tester.pumpWidget(TabDestinations(
        open: destinations.add,
        child: MaterialApp(
            home: Builder(
                builder: (context) => Scaffold(
                    body: TextButton(
                        onPressed: () => openLocalReader(context, ctrl),
                        child: const Text('Открыть читалку')))))));
    await tester.tap(find.text('Открыть читалку'));
    await tester.pumpAndSettle();
    expect(destinations, [NavTabId.reader]);
    expect(calls, isEmpty);
    expect(find.text('Открыть читалку'), findsOneWidget);
  });

  testWidgets(
      'Actual local catalogue reader returns to detail, saves only on explicit shelf action, resumes progress',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ctrl = FixtureController();
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      if (call.method == 'load') return ReaderShelf().encode();
      return true;
    });
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    await tester.pumpWidget(MaterialApp(home: LocalReaderLibrary(ctrl: ctrl)));
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('catalog_search'));
    await tester.ensureVisible(input);
    await tester.enterText(input, 'парус');
    await tester.pumpAndSettle();
    final edition = find.text('Парус').last;
    await tester.ensureVisible(edition);
    await tester.tap(edition);
    await tester.pumpAndSettle();
    final read = find.widgetWithText(FilledButton, 'Читать');
    await tester.ensureVisible(read);
    await tapAndWaitForAsset(tester, read, find.textContaining('Белеет парус'));
    expect(find.textContaining('Белеет парус'), findsOneWidget);
    expect(
        find.text('Временное чтение · не сохранено на полку'), findsOneWidget);
    await tester.tap(find.byTooltip('Закладка'));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), ['load']);
    await tester.pageBack();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();
    final add = find.widgetWithText(OutlinedButton, 'На мою полку');
    await tester.ensureVisible(add);
    expect(tester.widget<OutlinedButton>(add).onPressed, isNotNull);
    await tapAndWaitForAsset(tester, add, find.text('На вашей полке'));
    expect(calls.map((c) => c.method), ['load', 'save']);
    expect(find.text('На вашей полке'), findsOneWidget);
    final savedShelf =
        ReaderShelf.decode(calls.last.arguments['payload'] as String);
    expect(savedShelf.lastReadIndex, isNull);
    final saved = savedShelf.books.single;
    expect(saved.catalogEditionId, 'parus-5148434');
    expect(saved.bookmarks, isEmpty);
    final resume = find.widgetWithText(FilledButton, 'Продолжить чтение');
    await tester.ensureVisible(resume);
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(find.textContaining('Белеет парус'), findsOneWidget);
    expect(find.text('Временное чтение · не сохранено на полку'), findsNothing);
    await tester.tap(find.byTooltip('Закладка'));
    await tester.pumpAndSettle();
    final updatedShelf =
        ReaderShelf.decode(calls.last.arguments['payload'] as String);
    expect(updatedShelf.lastReadIndex, 0);
    final updated = updatedShelf.books.single;
    expect(updated.catalogEditionId, saved.catalogEditionId);
    expect(updated.bookmarks, {'0:0'});
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('На вашей полке'), findsOneWidget);
  });
  test(
      'Old shelves migrate with no invented reading history; invalid pointer is discarded',
      () {
    final book = parseReaderFile(txt('Нейтральное содержание'));
    final old = jsonEncode({
      'books': [book.toJson()],
      'theme': 0,
      'scale': 1
    });
    final restored = ReaderShelf.decode(old);
    expect(restored.books.length, 1);
    expect(restored.lastReadIndex, isNull);
    expect(restored.continueBook, isNull);
    final invalid = ReaderShelf.decode(jsonEncode({
      'books': [book.toJson()],
      'theme': 0,
      'scale': 1,
      'lastReadIndex': 8
    }));
    expect(invalid.books.length, 1);
    expect(invalid.continueBook, isNull);
  });

  testWidgets(
      'Last-read tracks actual saved opens, survives JSON, adjusts index on deletion and restores on failed deletion',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ctrl = FixtureController();
    final first = parseReaderFile({
      'name': 'Первый.txt',
      'bytes': bytes('Первое нейтральное содержание')
    });
    final second = parseReaderFile({
      'name': 'Второй.txt',
      'bytes': bytes('Второе нейтральное содержание')
    });
    var stored = ReaderShelf(books: [first, second]).encode();
    var failNextSave = false;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      if (call.method == 'load') return stored;
      if (call.method == 'save') {
        if (failNextSave) {
          failNextSave = false;
          return false;
        }
        stored = call.arguments['payload'] as String;
        return true;
      }
      return null;
    });
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    await tester.pumpWidget(MaterialApp(home: LocalReaderLibrary(ctrl: ctrl)));
    await tester.pumpAndSettle();
    expect(ReaderShelf.decode(stored).continueBook, isNull);
    await tester.ensureVisible(find.text('Моя полка · 2'));
    await tester.tap(find.text('Моя полка · 2'));
    await tester.pumpAndSettle();
    final firstTile = find.text('Первый.txt').last;
    await tester.ensureVisible(firstTile);
    await tester.tap(firstTile);
    await tester.pumpAndSettle();
    expect(
        find.textContaining('Первое нейтральное содержание'), findsOneWidget);
    expect(ReaderShelf.decode(stored).continueBook?.name, 'Первый.txt');
    await tester.pageBack();
    await tester.pumpAndSettle();
    final secondTile = find.text('Второй.txt').last;
    await tester.ensureVisible(secondTile);
    await tester.tap(secondTile);
    await tester.pumpAndSettle();
    expect(
        find.textContaining('Второе нейтральное содержание'), findsOneWidget);
    expect(ReaderShelf.decode(stored).lastReadIndex, 1);
    expect(ReaderShelf.decode(stored).continueBook?.name, 'Второй.txt');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Продолжить чтение'), findsOneWidget);
    final continueButton = find.byTooltip('Продолжить');
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    expect(
        find.textContaining('Второе нейтральное содержание'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    Future<void> deleteFirst() async {
      final action = find.byTooltip('Действия с книгой').first;
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Удалить с полки'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
    }

    failNextSave = true;
    await deleteFirst();
    expect(ReaderShelf.decode(stored).books.length, 2);
    expect(ReaderShelf.decode(stored).lastReadIndex, 1);
    await deleteFirst();
    expect(ReaderShelf.decode(stored).books.length, 1);
    expect(ReaderShelf.decode(stored).lastReadIndex, 0);
    expect(ReaderShelf.decode(stored).continueBook?.name, 'Второй.txt');
    await deleteFirst();
    expect(ReaderShelf.decode(stored).books, isEmpty);
    expect(ReaderShelf.decode(stored).lastReadIndex, isNull);
  });
  testWidgets(
      'Unvisited hidden reader tab and PIN lock never load shelf; first visible unlocked visit loads exactly once',
      (tester) async {
    final ctrl = FixtureController();
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(reader, (call) async {
      calls.add(call);
      return call.method == 'load' ? ReaderShelf().encode() : true;
    });
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    late StateSetter refresh;
    var visible = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: StatefulBuilder(builder: (context, setState) {
      refresh = setState;
      return FrogArea(
          visible: visible,
          child: LocalReaderLibrary(ctrl: ctrl, embedded: true));
    }))));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    ctrl.setLocked(true);
    refresh(() => visible = true);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    ctrl.setLocked(false);
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), ['load']);
    refresh(() => visible = false);
    await tester.pumpAndSettle();
    refresh(() => visible = true);
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), ['load']);
  });

  testWidgets(
      'Late shelf result from before PIN lock cannot insert after quick unlock',
      (tester) async {
    final ctrl = FixtureController();
    final loads = <Completer<String>>[];
    final owners = <String>[];
    messenger.setMockMethodCallHandler(reader, (call) async {
      if (call.method != 'load') return true;
      owners.add(call.arguments['owner'] as String);
      final pending = Completer<String>();
      loads.add(pending);
      return await pending.future;
    });
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FrogArea(
                visible: true,
                child: LocalReaderLibrary(ctrl: ctrl, embedded: true)))));
    await tester.pump();
    expect(loads.length, 1);
    ctrl.setLocked(true);
    await tester.pump();
    ctrl.setLocked(false);
    await tester.pump();
    await tester.pump();
    expect(loads.length, 2);
    expect(owners[0], owners[1]);
    loads[0].complete(ReaderShelf(books: [
      parseReaderFile(
          {'name': 'Устаревший.txt', 'bytes': bytes('Старое содержание')})
    ]).encode());
    await tester.pump();
    expect(find.text('Устаревший.txt'), findsNothing);
    loads[1].complete(ReaderShelf(books: [
      parseReaderFile(
          {'name': 'Актуальный.txt', 'bytes': bytes('Новое содержание')})
    ]).encode());
    await tester.pumpAndSettle();
    expect(find.text('Устаревший.txt'), findsNothing);
    final shelfTab = find.text('Моя полка · 1');
    expect(shelfTab, findsOneWidget);
    await tester.ensureVisible(shelfTab);
    await tester.tap(shelfTab);
    await tester.pumpAndSettle();
    expect(loads.length, 2);
    expect(find.text('Устаревший.txt'), findsNothing);
    expect(find.text('Актуальный.txt'), findsOneWidget);
  });

  testWidgets(
      'Late shelf result from old student is discarded after owner switch',
      (tester) async {
    final ctrl = FixtureController();
    final loads = <Completer<String>>[];
    final owners = <String>[];
    messenger.setMockMethodCallHandler(reader, (call) async {
      if (call.method != 'load') return true;
      owners.add(call.arguments['owner'] as String);
      final pending = Completer<String>();
      loads.add(pending);
      return await pending.future;
    });
    addTearDown(ctrl.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(reader, null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FrogArea(
                visible: true,
                child: LocalReaderLibrary(ctrl: ctrl, embedded: true)))));
    await tester.pump();
    expect(loads.length, 1);
    ctrl.changeAccount();
    await tester.pump();
    await tester.pump();
    expect(loads.length, 2);
    expect(owners[0], isNot(owners[1]));
    loads[0].complete(ReaderShelf(books: [
      parseReaderFile(
          {'name': 'Старый ученик.txt', 'bytes': bytes('Старое содержание')})
    ]).encode());
    await tester.pump();
    expect(find.text('Старый ученик.txt'), findsNothing);
    loads[1].complete(ReaderShelf(books: [
      parseReaderFile(
          {'name': 'Текущий ученик.txt', 'bytes': bytes('Новое содержание')})
    ]).encode());
    await tester.pumpAndSettle();
    expect(find.text('Старый ученик.txt'), findsNothing);
    final shelfTab = find.text('Моя полка · 1');
    expect(shelfTab, findsOneWidget);
    await tester.ensureVisible(shelfTab);
    await tester.tap(shelfTab);
    await tester.pumpAndSettle();
    expect(loads.length, 2);
    expect(find.text('Старый ученик.txt'), findsNothing);
    expect(find.text('Текущий ученик.txt'), findsOneWidget);
  });
}

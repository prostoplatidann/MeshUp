import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:meshup_app/features/book_catalog/online_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:meshup_app/features/book_catalog/catalog.dart';
import 'package:meshup_app/features/book_catalog/library_body.dart';
import 'package:meshup_app/features/local_reader/reader_model.dart';
import 'package:meshup_app/core/models/app_settings.dart';

// The old nine resources remain in source control as backward-compatibility
// fixtures. They are intentionally no longer packaged in the production APK.
class _LegacySource extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final b = await File(key).readAsBytes();
    return ByteData.sublistView(b);
  }
}

class _VerifiedFiles extends WikisourceClient {
  @override
  Future<Uint8List> canonicalText(
          {required String editionId, required int expectedSize}) async =>
      File('book_library/v1/$editionId.txt').readAsBytesSync();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'curated complete local editions decode and identify independently of filename',
      () async {
    final catalog = await BookCatalog.load();
    expect(catalog.editions.length, 54);
    expect(catalog.editions.where((e) => e.online).length, 23);
    final manifestCatalog = await BookCatalog.load(bundle: _LegacySource());
    expect(
        manifestCatalog.editions
            .map((e) => [e.id, e.sha, e.title, e.author, e.revision, e.asset]),
        catalog.editions
            .map((e) => [e.id, e.sha, e.title, e.author, e.revision, e.asset]));
    expect(
        catalog.genres.toSet(),
        containsAll({
          'Рассказы',
          'Басни',
          'Поэзия',
          'Повести',
          'Романы',
          'Пьесы',
          'Сказки'
        }));
    expect(catalog.search('чЕхоВ хамелеон').single.title, 'Хамелеон');
    expect(catalog.search('поэзия').length, greaterThan(10));
    expect(catalog.search('муравей крылов', genre: 'Басни').single.title,
        'Стрекоза и Муравей');
    expect(catalog.search('хамелеон', genre: 'Поэзия'), isEmpty);
    for (final edition in catalog.editions) {
      final book = await edition.loadBook(
          bundle: edition.online ? null : _LegacySource(),
          wiki: edition.online ? _VerifiedFiles() : null);
      expect(book.totalPages, greaterThan(0));
      expect(edition.matches(book), isTrue);
      expect(book.catalogEditionId, edition.id);
      expect(edition.matches(ReaderBook(book.name, book.chapters)), isFalse);
      final restored = ReaderBook.fromJson(book.toJson());
      expect(restored.catalogEditionId, edition.id);
      expect(restored.chapters.map((c) => c.pages),
          book.chapters.map((c) => c.pages));
      expect(edition.sourceUri.host, 'ru.wikisource.org');
      expect(edition.authorDeathYear, lessThanOrEqualTo(1925));
      if (edition.chapterHeaders.isNotEmpty)
        expect(book.chapters.length, greaterThan(1));
    }
  });

  test('reader bottom tab opt in; old presets and ordering remain intact', () {
    final base = AppSettings();
    expect(base.navTabs, isNot(contains(NavTabId.reader)));
    expect(AppSettings.eventsPresetNavTabs, isNot(contains(NavTabId.reader)));
    final tabs = base.copyWith(navTabs: [
      NavTabId.marks,
      NavTabId.reader,
      NavTabId.profile,
      NavTabId.reader,
    ]);
    final restored = AppSettings.fromJson(tabs.toJson());
    expect(
        restored.navTabs, [NavTabId.marks, NavTabId.reader, NavTabId.profile]);
    expect(
        restored.copyWith(navTabs: [NavTabId.marks, NavTabId.profile]).navTabs,
        [NavTabId.marks, NavTabId.profile]);
  });

  testWidgets(
      'catalog: actual assets, filter, detail, distinct explicit shelf add and read callbacks',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final preload = await tester.runAsync(() async {
      final catalog = await BookCatalog.load();
      return {
        for (final e in catalog.editions.where((e) => e.title == 'Парус'))
          e.id: await e.loadBook(bundle: _LegacySource())
      };
    });
    final events = <String>[];
    final books = <ReaderBook>[];
    late StateSetter refresh;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(body: StatefulBuilder(builder: (context, setState) {
        refresh = setState;
        return CatalogLibraryBody(
            books: books,
            busy: false,
            demo: true,
            onImport: () => events.add('import'),
            onOpenBook: (book) => events.add('resume:${book.catalogEditionId}'),
            onRemoveBook: (i) => events.add('remove:$i'),
            onOpenEdition: (edition, saveOnly, load) async {
              events
                  .add(saveOnly ? 'save:${edition.id}' : 'read:${edition.id}');
              if (saveOnly) {
                final book = preload![edition.id]!;
                refresh(() => books.add(book));
              }
            });
      })),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final input = find.byKey(const ValueKey('catalog_search'));
    await tester.ensureVisible(input);
    await tester.enterText(input, 'парус');
    await tester.pumpAndSettle();
    final selected = find.text('Парус').last;
    await tester.ensureVisible(selected);
    await tester.tap(selected);
    await tester.pumpAndSettle();
    final read = find.widgetWithText(FilledButton, 'Читать');
    await tester.ensureVisible(read);
    await tester.tap(read);
    await tester.pumpAndSettle();
    expect(events, ['read:parus-5148434']);
    expect(books, isEmpty);
    final save = find.widgetWithText(OutlinedButton, 'На мою полку');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(events.last, 'save:parus-5148434');
    expect(books.length, 1);
    expect(find.text('На вашей полке'), findsOneWidget);
    final resume = find.widgetWithText(FilledButton, 'Продолжить чтение');
    await tester.ensureVisible(resume);
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(events.last, 'resume:parus-5148434');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'explicit most recently read book controls continue card, outsiders ignored',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final first = ReaderBook(
        'Первый рассказ',
        [
          ReaderChapter('Глава', ['начало', 'конец'])
        ],
        page: 1);
    final second = ReaderBook(
        'Второй рассказ',
        [
          ReaderChapter('Глава', ['начало', 'конец'])
        ],
        page: 1);
    final outsider = ReaderBook('Чужая книга', [
      ReaderChapter('Глава', ['текст'])
    ]);
    final resumed = <ReaderBook>[];
    Future<void> render(ReaderBook selected) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: CatalogLibraryBody(
                  books: [first, second],
                  continueBook: selected,
                  busy: false,
                  demo: false,
                  onImport: () {},
                  onOpenBook: resumed.add,
                  onRemoveBook: (_) {},
                  onOpenEdition: (_, __, ___) {}))));
      await tester.pumpAndSettle();
      final resume = find.byTooltip('Продолжить');
      if (identical(selected, outsider)) {
        expect(resume, findsNothing);
        return;
      }
      await tester.ensureVisible(resume);
      await tester.tap(resume);
      await tester.pumpAndSettle();
    }

    await render(first);
    expect(resumed.single, same(first));
    await render(outsider);
    expect(resumed, [first]);
    expect(find.text('Чужая книга'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

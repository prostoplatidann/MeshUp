import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:meshup_app/features/local_reader/reader_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/book_catalog/catalog.dart';
import 'package:meshup_app/features/book_catalog/library_body.dart';
import 'package:meshup_app/features/book_catalog/online_source.dart';
import 'package:meshup_app/features/frog_guide/target.dart';

class StubWiki extends WikisourceClient {
  int count = 0, cancels = 0;
  Completer<WikiSearchPage>? pending;
  Completer<Uint8List>? pendingText;
  int downloadCalls = 0;
  @override
  Future<Uint8List> editionText(
      {required int revision,
      required String expectedTitle,
      required String block,
      required int blockIndex,
      required bool verse}) {
    downloadCalls++;
    pendingText = Completer<Uint8List>();
    return pendingText!.future;
  }

  @override
  Future<WikiSearchPage> search(String raw, {int offset = 0}) {
    count++;
    pending = Completer();
    return pending!.future;
  }

  @override
  void cancel() {
    cancels++;
  }
}

void main() {
  test(
      'remote allowlist covers actual distinct school literature and never imports arbitrary search results',
      () {
    final index = BookCatalog.approvedOnline;
    expect(index.editions.length, 22);
    expect(
        index.editions
            .every((e) => e.online && e.asset.isEmpty && e.sha.length == 64),
        isTrue);
    expect(index.search('Пушкин капитанская дочка').single.title,
        'Капитанская дочка');
    expect(index.search('Тургенев отцы и дети').single.title, 'Отцы и дети');
    expect(index.search('Каштанка').single.revision, 5628147);
    expect(index.search('современный коммерческий роман'), isEmpty);
  });
  test(
      'public search discards foreign namespaces and does not trust links/content',
      () {
    final result = WikiSearchPage.decode({
      'query': {
        'search': [
          {
            'ns': 0,
            'pageid': 7,
            'title': 'Русский рассказ',
            'url': 'https://evil.invalid',
            'snippet': '<script>trash</script>'
          },
          {'ns': 1, 'pageid': 8, 'title': 'private?'}
        ]
      },
      'continue': {'sroffset': 10}
    });
    expect(result.hits.length, 1);
    expect(result.hits.single.uri.host, 'ru.wikisource.org');
    expect(result.hits.single.uri.queryParameters, {'curid': '7'});
    expect(result.nextOffset, 10);
    expect(
        () => WikiSearchPage.decode({
              'error': {'code': 'x'}
            }),
        throwsA(isA<WikiFailure>()));
  });
  test(
      'edition pin, reviewed selector, inert extraction, stop before editorial material',
      () {
    final fake = {
      'parse': {
        'revid': 1234,
        'title': 'Test',
        'text':
            '<div class="text"><h2>I</h2><p>First <script>bad()</script> paragraph.<sup class="reference">[1]</sup></p><div class="indent"><p>Second paragraph.</p></div><h2>Примечания</h2><p>Do not read.</p></div>'
      }
    };
    String extract(Map data, {int rev = 1234}) =>
        utf8.decode(extractVerifiedText(data,
            revision: rev,
            expectedTitle: 'Test',
            block: 'text',
            blockIndex: 0,
            verse: false));
    expect(extract(fake), 'I\n\nFirst paragraph.\n\nSecond paragraph.');
    expect(() => extract(fake, rev: 4), throwsA(isA<WikiFailure>()));
  });
  testWidgets(
      'no live call on typing; explicit consent sends one; hidden section cancels late search',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final wiki = StubWiki();
    final open = <String>[];
    late StateSetter refresh;
    bool visible = true;
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: StatefulBuilder(builder: (c, set) {
      refresh = set;
      return FrogArea(
          visible: visible,
          child: CatalogLibraryBody(
              books: [],
              busy: false,
              demo: true,
              wikiClient: wiki,
              onImport: () {},
              onOpenBook: (_) {},
              onRemoveBook: (_) {},
              onOpenEdition: (e, save, load) => open.add(e.id)));
    }))));
    await tester.pumpAndSettle();
    final online = find.text('Искать онлайн в Викитеке');
    await tester.ensureVisible(online);
    await tester.tap(online);
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('wiki_query'));
    await tester.ensureVisible(input);
    await tester.enterText(input, 'Каштанка');
    await tester.pumpAndSettle();
    expect(wiki.count, 0);
    final send = find.byKey(const ValueKey('wiki_submit'));
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 100));
    expect(wiki.count, 1);
    wiki.pending!.complete(const WikiSearchPage(
        [WikiHit(12, 'Каштанка (Чехов)'), WikiHit(13, 'Стороннее издание')],
        null));
    await tester.pumpAndSettle();
    expect(find.text('Каштанка'), findsWidgets);
    final outside = find.textContaining('Стороннее издание');
    await tester.scrollUntilVisible(outside, 200,
        scrollable: find.byType(Scrollable).first);
    expect(outside, findsOneWidget);
    await tester.scrollUntilVisible(
        find.widgetWithText(ListTile, 'Каштанка'), -150,
        scrollable: find.byType(Scrollable).first);
    final tile = find.widgetWithText(ListTile, 'Каштанка');
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    final download = find.text('Скачать и читать');
    await tester.ensureVisible(download);
    await tester.tap(download);
    await tester.pumpAndSettle();
    expect(open, ['kashtanka-5628147']);
    final back = find.text('К списку книг');
    await tester.scrollUntilVisible(back, -200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(back);
    await tester.pumpAndSettle();
    final nextInput = find.byKey(const ValueKey('wiki_query'));
    await tester.scrollUntilVisible(nextInput, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.enterText(nextInput, 'Муму');
    await tester.pumpAndSettle();
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 100));
    expect(wiki.count, 2);
    refresh(() => visible = false);
    await tester.pump();
    wiki.pending!
        .complete(const WikiSearchPage([WikiHit(999, 'STALE RESULT')], null));
    await tester.pumpAndSettle();
    expect(find.text('STALE RESULT'), findsNothing);
    expect(wiki.cancels, greaterThan(1));
  });

  test('remote edition refuses implicit client', () async {
    final lion = BookCatalog.approvedOnline.search('Лев и собачка').single;
    await expectLater(
        lion.loadBook(),
        throwsA(predicate(
            (e) => e is WikiFailure && e.message.contains('явного'))));
  });

  testWidgets(
      'confirmed download returning after tab hide or lifecycle pause is never delivered',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fixture = File('test/fixtures/online_lion.txt').readAsBytesSync();
    final wiki = StubWiki();
    final saved = <ReaderBook>[];
    final failures = <String>[];
    Future<void>? pendingDelivery;
    bool visible = true;
    late StateSetter refresh;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, set) {
        refresh = set;
        return FrogArea(
            visible: visible,
            child: CatalogLibraryBody(
              books: saved,
              busy: false,
              demo: true,
              wikiClient: wiki,
              onImport: () {},
              onOpenBook: (_) {},
              onRemoveBook: (_) {},
              onOpenEdition: (e, save, load) {
                pendingDelivery = () async {
                  try {
                    saved.add(await load());
                  } on WikiFailure catch (e) {
                    failures.add(e.message);
                  }
                }();
              },
            ));
      },
    ))));
    await tester.pumpAndSettle();
    final online = find.text('Искать онлайн в Викитеке');
    await tester.ensureVisible(online);
    await tester.tap(online);
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('wiki_query'));
    await tester.ensureVisible(input);
    await tester.enterText(input, 'Лев и собачка');
    await tester.pumpAndSettle();
    final send = find.byKey(const ValueKey('wiki_submit'));
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 100));
    wiki.pending!.complete(
        const WikiSearchPage([WikiHit(12, 'Лев и собачка (Толстой)')], null));
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, 'Лев и собачка');
    await tester.scrollUntilVisible(tile, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    final download = find.text('Скачать на мою полку');
    await tester.scrollUntilVisible(download, 160,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(download);
    await tester.pump();
    expect(wiki.downloadCalls, 1);
    final cancelBefore = wiki.cancels;
    refresh(() => visible = false);
    await tester.pump();
    refresh(() => visible = true);
    await tester.pump();
    expect(wiki.cancels, greaterThan(cancelBefore));
    wiki.pendingText!.complete(fixture);
    await tester.pump();
    await pendingDelivery!;
    expect(failures, ['Загрузка отменена.']);
    expect(saved, isEmpty);
    // Same book remains selected. A new explicit action can be attempted, but
    // background/foreground also invalidates the entire previous generation.
    await tester.scrollUntilVisible(download, 160,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(download);
    await tester.pump();
    expect(wiki.downloadCalls, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    wiki.pendingText!.complete(fixture);
    await tester.pump();
    await pendingDelivery!;
    expect(failures, ['Загрузка отменена.', 'Загрузка отменена.']);
    expect(saved, isEmpty);
  });
}

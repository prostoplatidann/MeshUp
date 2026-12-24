import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/features/book_catalog/catalog.dart';
import 'package:meshup_app/features/book_catalog/providers.dart';
import 'package:meshup_app/features/frog_guide/host.dart';
import 'package:meshup_app/features/frog_guide/target.dart';
import 'package:meshup_app/features/local_reader/reader.dart';
import 'package:meshup_app/features/local_reader/reader_store.dart';
import 'local_reader_test.dart' show FixtureController;

void main() {
  testWidgets(
      'Real reader: unbundled publisher work → rights → save & open → dark mode → restart offline + exact place',
      (t) async {
    final records = Platform.environment['FROG_PUBLIC_BOOKS'],
        capture = Platform.environment['FROG_READER_CAPTURE'];
    final boundary = GlobalKey(), ctrl = FixtureController();
    addTearDown(ctrl.dispose);
    const title = 'The Secret Garden', author = 'Frances Hodgson Burnett';
    final mockHtml =
        '<ul><li class="booklink"><a class="link" href="/ebooks/113"><span class="title">The Secret Garden</span><span class="subtitle">Frances Hodgson Burnett</span></a></li></ul>';
    const rdf =
        '<rdf:RDF xmlns:rdf="urn:rdf" xmlns:pg="urn:pg" xmlns:dcterms="urn:dcterms"><pg:ebook rdf:about="ebooks/113"><dcterms:rights>Public domain in the USA.</dcterms:rights><rdf:value>text/plain</rdf:value></pg:ebook></rdf:RDF>';
    final calls = <String>[];
    bool connected = true;
    final api = BookProviders(fetch: (u, max, mimes) async {
      expect(connected, true,
          reason: 'offline reopen must not call any provider');
      expect(u.host, 'www.gutenberg.org');
      calls.add(u.path);
      final name = u.path == '/ebooks/search/'
          ? 'search.html'
          : u.path.endsWith('.rdf')
              ? 'rights.rdf'
              : 'book.txt';
      if (records != null) return File(records + '/' + name).readAsBytesSync();
      return Uint8List.fromList(utf8.encode(name == 'search.html'
          ? mockHtml
          : name == 'rights.rdf'
              ? rdf
              : List.filled(260,
                      'A synthetic page used to exercise save and restart.')
                  .join('\n\n')));
    });
    String? saved;
    final disk = <String>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ReaderStore.channel, (call) async {
      disk.add(call.method);
      if (call.method == 'load') return saved;
      if (call.method == 'save') {
        saved = call.arguments['payload'] as String;
        return true;
      }
      return true;
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(ReaderStore.channel, null));
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.runAsync(() async {
      for (final name in [
        'MaterialIcons',
        'Manrope',
        'Inter',
        'IBM Plex Mono'
      ]) {
        final f = FontLoader(name);
        if (name == 'MaterialIcons') {
          f.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        } else {
          for (final w
              in name == 'IBM Plex Mono' ? [400, 600] : [400, 600, 700]) {
            f.addFont(rootBundle.load('assets/fonts/' +
                (name == 'IBM Plex Mono' ? 'IBMPlexMono' : name) +
                '-' +
                w.toString() +
                '.ttf'));
          }
        }
        await f.load();
      }
    });
    Widget app() {
      final routes = FrogRoutes();
      return RepaintBoundary(
          key: boundary,
          child: MaterialApp(
              navigatorObservers: [routes],
              theme: MeshTheme.buildTheme(
                  ctrl.settings.copyWith(themePreset: ThemePresetId.coal)),
              builder: (_, c) => FrogHost(
                  routes: routes,
                  enabled: true,
                  companionEnabled: true,
                  demo: true,
                  version: 'reader-evidence',
                  mediaProbe: () async => false,
                  child: c!),
              home: LocalReaderLibrary(ctrl: ctrl, providers: api)));
    }

    int frame = 0;
    Future<void> tick([int n = 1]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 65));
        await t.pump();
        if (capture != null && boundary.currentContext != null)
          await t.runAsync(() async {
            final r = boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final im = await r.toImage(pixelRatio: 1),
                b = (await im.toByteData(format: ui.ImageByteFormat.png))!;
            final f =
                File(capture + '/' + frame.toString().padLeft(5, '0') + '.png');
            await f.parent.create(recursive: true);
            await f.writeAsBytes(
                b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
            im.dispose();
            frame++;
          });
      }
    }

    Future<void> tap(Finder f, {int n = 6}) async {
      await t.ensureVisible(f);
      await t.tap(f);
      await tick(n);
    }

    Future<void> asyncTap(Finder f, bool Function() done) async {
      await t.ensureVisible(f);
      await t.runAsync(() async {
        await t.tap(f);
        for (var i = 0; i < 180 && !done(); i++) {
          await t.pump(const Duration(milliseconds: 35));
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
      });
      await tick(8);
      expect(done(), isTrue);
    }

    expect((await BookCatalog.load()).editions.any((e) => e.title == title),
        false);
    await t.pumpWidget(app());
    await tick(15);
    expect(
        find.textContaining('Здесь будут только твои книги'), findsOneWidget);
    expect(calls, isEmpty);
    await tap(find.text('Онлайн-каталог'));
    await tap(find.byType(DropdownButtonFormField<BookSource>));
    await tap(find.text('Project Gutenberg').last);
    final input = find.byType(TextField);
    await t.enterText(input, title);
    FocusManager.instance.primaryFocus?.unfocus();
    await tick(10);
    final download = find.text('Скачать и читать').first;
    await asyncTap(find.text('Искать онлайн'),
        () => find.text('Скачать и читать').evaluate().isNotEmpty);
    await tick(13);
    await tap(download);
    expect(find.text('Скачать и открыть?'), findsOneWidget);
    expect(calls, ['/ebooks/search/']);
    await tick(11);
    await asyncTap(find.text('Скачать'),
        () => find.byTooltip('Закладка').evaluate().isNotEmpty);
    expect(calls, [
      '/ebooks/search/',
      '/cache/epub/113/pg113.rdf',
      '/cache/epub/113/pg113.txt'
    ]);
    await tick(15);
    final savedBook = ReaderShelf.decode(saved).books.single;
    expect(savedBook.name, title);
    expect(savedBook.author, author);
    expect(savedBook.totalPages, greaterThan(3));
    expect(find.text(author), findsOneWidget);
    final bookScaffold = find
        .ancestor(
            of: find.byTooltip('Закладка'), matching: find.byType(Scaffold))
        .first;
    final bg = t.widget<Scaffold>(bookScaffold).backgroundColor!;
    expect(bg.computeLuminance(), lessThan(.25));
    final fg = t.widget<Text>(find.text(author)).style!.color!;
    double contrast(Color a, Color b) {
      final l = a.computeLuminance(), r = b.computeLuminance();
      return l > r ? (l + .05) / (r + .05) : (r + .05) / (l + .05);
    }

    expect(contrast(bg, fg), greaterThanOrEqualTo(4.5));
    final inherited =
        Theme.of(t.element(find.byTooltip('Закладка'))).colorScheme;
    for (var i = 0; i <= 4; i++) {
      final palette = readerColors(i, inherited);
      expect(contrast(palette.$1, palette.$2), greaterThanOrEqualTo(4.5),
          reason: 'reader theme ' + i.toString());
    }
    await asyncTap(find.byTooltip('Следующая страница'),
        () => ReaderShelf.decode(saved).books.single.ordinal == 2);
    await asyncTap(find.byTooltip('Закладка'),
        () => ReaderShelf.decode(saved).books.single.bookmarks.isNotEmpty);
    final pos = ReaderShelf.decode(saved).books.single.position;
    expect(pos, '0:1');
    await tick(13);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    connected = false;
    await t.pumpWidget(app());
    await tick(10);
    await tap(find.text('Продолжить чтение'));
    await tick(13);
    expect(ReaderShelf.decode(saved).books.single.bookmarks, {pos});
    expect(find.byIcon(Icons.bookmark), findsOneWidget);
    expect(find.text('Страница 2 из ' + savedBook.totalPages.toString()),
        findsOneWidget);
    expect(calls.length, 3);
    expect(disk.where((s) => s == 'load').length, 2);
    debugPrint('Evidence: ' +
        title +
        ' / ' +
        author +
        ' / ' +
        savedBook.totalPages.toString() +
        ' pages; author contrast ' +
        contrast(bg, fg).toStringAsFixed(2) +
        '; saved & reopened ' +
        pos);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    expect(t.takeException(), isNull);
  });
}

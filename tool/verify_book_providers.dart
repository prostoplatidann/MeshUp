// Optional live public-only smoke test. Never sends a school account or reads a diary.
import 'dart:convert';
import 'dart:io';
import 'package:meshup_app/features/book_catalog/providers.dart';
import 'package:meshup_app/features/book_catalog/online_source.dart';

Future<void> main(List<String> args) async {
  final dir = args.isEmpty ? null : Directory(args.first);
  if (dir != null) await dir.create(recursive: true);
  final transport = PublicBookHttp();
  final engine = BookProviders(fetch: (u, max, mimes) async {
    final raw = await transport.read(u, max, mimes);
    stdout.writeln(
        jsonEncode({'host': u.host, 'path': u.path, 'bytes': raw.length}));
    if (dir != null && u.host != 'covers.openlibrary.org') {
      final name = u.path == '/ebooks/search/'
          ? 'search.html'
          : u.path.endsWith('.rdf')
              ? 'rights.rdf'
              : u.path.endsWith('.txt')
                  ? 'book.txt'
                  : u.host == 'openlibrary.org'
                      ? 'openlibrary.json'
                      : 'wiki.json';
      await File.fromUri(dir.uri.resolve(name)).writeAsBytes(raw);
    }
    return raw;
  });
  var ok = true;
  for (final (src, q) in [
    (BookSource.gutenberg, 'The Secret Garden'),
    (BookSource.openLibrary, '9780141321066'),
    (BookSource.wikisource, 'Каштанка')
  ]) {
    try {
      final hits = await engine.search(src, q);
      if (hits.isEmpty) throw StateError('No real results');
      stdout.writeln(jsonEncode({
        'source': src.name,
        'count': hits.length,
        'first': hits.first.title
      }));
      if (src == BookSource.gutenberg) {
        final h = hits.firstWhere((b) => b.id == '113' && b.file != null);
        final full = await engine.acquire(h);
        if (full.totalPages < 5 ||
            full.name != h.title ||
            (full.author?.isEmpty ?? true))
          throw StateError('Incomplete real book');
        stdout.writeln(jsonEncode({
          'verified': h.key,
          'title': full.name,
          'author': full.author,
          'pages': full.totalPages
        }));
      }
    } catch (e) {
      ok = false;
      stderr.writeln(
          src.name + ': ' + (e is WikiFailure ? e.message : e.toString()));
    }
  }
  try {
    final results = await engine.search(BookSource.wikisource, 'Слон Куприн');
    final hit = results.firstWhere((v) => v.title == 'Слон (Куприн)');
    final book = await engine.acquire(hit);
    if (book.totalPages < 3 ||
        book.author != 'Александр Куприн' ||
        book.provenance?.contains('oldid=') != true)
      throw StateError('Russian revision not verified');
    stdout.writeln(jsonEncode({
      'verified': hit.key,
      'author': book.author,
      'pages': book.totalPages,
      'attribution': book.provenance
    }));
  } catch (e) {
    ok = false;
    stderr.writeln(
        'ru acquisition: ' + (e is WikiFailure ? e.message : e.toString()));
  }
  engine.cancel();
  if (!ok) exitCode = 1;
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:xml/xml.dart';
import 'package:html/parser.dart' as html;
import '../local_reader/reader_model.dart';
import 'online_source.dart';
import 'verified_russian.dart';

enum BookSource { gutenberg, openLibrary, wikisource }

extension BookSourceLabel on BookSource {
  String get label => switch (this) {
        BookSource.gutenberg => 'Project Gutenberg',
        BookSource.openLibrary => 'Open Library',
        BookSource.wikisource => 'Русская Викитека'
      };
  String get destination => switch (this) {
        BookSource.gutenberg => 'www.gutenberg.org · индекс и файлы издателя',
        BookSource.openLibrary => 'openlibrary.org',
        BookSource.wikisource => 'ru.wikisource.org'
      };
}

class BookHit {
  const BookHit(
      {required this.source,
      required this.id,
      required this.title,
      required this.author,
      required this.page,
      this.summary = '',
      this.file,
      this.cover,
      this.formats = const [],
      this.size,
      this.rights = ''});
  final BookSource source;
  final String id, title, author, summary, rights;
  final Uri page;
  final Uri? file, cover;
  final List<String> formats;
  final int? size;
  String get key => source.name.toLowerCase() + '.' + id;
}

typedef PublicFetch = Future<Uint8List> Function(
    Uri url, int max, Set<String> types);

class PublicBookHttp {
  final _clients = <HttpClient>{};
  int _epoch = 0;
  void cancel() {
    _epoch++;
    for (final c in _clients) {
      c.close(force: true);
    }
    _clients.clear();
  }

  static bool approved(Uri u) =>
      u.scheme == 'https' &&
      u.userInfo.isEmpty &&
      !u.hasPort &&
      const {
        'gutendex.com',
        'www.gutenberg.org',
        'openlibrary.org',
        'ru.wikisource.org',
        'covers.openlibrary.org',
        'raw.githubusercontent.com'
      }.contains(u.host);
  Future<Uint8List> read(Uri url, int max, Set<String> types) async {
    if (!approved(url) || max > readerMaxArchive)
      throw const WikiFailure('Неизвестный источник.');
    final start = _epoch,
        client = HttpClient()
          ..findProxy = HttpClient.findProxyFromEnvironment
          ..connectionTimeout = const Duration(seconds: 12)
          ..userAgent =
              'MeshUp-Reader/2 (public book metadata; no school session)';
    _clients.add(client);
    try {
      return await (() async {
        final rq = await client.getUrl(url);
        rq.followRedirects = false;
        final response = await rq.close();
        if (response.statusCode != 200 ||
            !types.contains(response.headers.contentType?.mimeType) ||
            response.contentLength > max)
          throw WikiFailure('Источник вернул неподходящий ответ (HTTP ' +
              response.statusCode.toString() +
              ').');
        final out = BytesBuilder(copy: false);
        await for (final c in response) {
          if (start != _epoch || out.length + c.length > max)
            throw const WikiFailure(
                'Загрузка отменена или превышен лимит размера.');
          out.add(c);
        }
        if (start != _epoch) throw const WikiFailure('Запрос отменён.');
        return out.takeBytes();
      })()
          .timeout(const Duration(seconds: 30));
    } on WikiFailure {
      rethrow;
    } on TimeoutException {
      throw const WikiFailure('Источник не ответил вовремя.');
    } on IOException {
      throw const WikiFailure('Нет безопасного соединения с каталогом.');
    } finally {
      client.close(force: true);
      _clients.remove(client);
    }
  }
}

class BookProviders {
  BookProviders({PublicBookHttp? transport, PublicFetch? fetch})
      : _http = transport ?? PublicBookHttp(),
        _injected = fetch;
  final PublicBookHttp _http;
  final PublicFetch? _injected;
  int _ticket = 0;
  PublicFetch get _read => _injected ?? _http.read;
  void cancel() {
    _ticket++;
    _http.cancel();
  }

  void _guard(int id) {
    if (id != _ticket) throw const WikiFailure('Запрос отменён.');
  }

  static String _clean(Object? x, int max) => x is String
      ? String.fromCharCodes(
              x.runes.where((c) => c >= 32 && c != 127).take(max))
          .trim()
      : '';
  static bool validQuery(String raw) =>
      raw.trim().runes.length >= 2 &&
      raw.trim().runes.length <= 120 &&
      !raw.runes.any((r) => r < 32 || r == 127);
  static bool isbn(String s) =>
      RegExp(r'^(?:\d{9}[\dXx]|\d{13})$').hasMatch(s.replaceAll('-', ''));
  Future<List<BookHit>> search(BookSource src, String q,
      {bool topic = false}) async {
    q = q.trim();
    if (!validQuery(q))
      throw const WikiFailure('Введите от 2 до 120 символов.');
    final t = _ticket;
    if (src == BookSource.gutenberg) {
      // The publisher's own index, not an optional sometimes-unreachable intermediary.
      final u = Uri.https('www.gutenberg.org', '/ebooks/search/',
          {'query': topic ? 's. ' + q : q});
      final markup = await _read(u, 1024 * 1024, {'text/html'});
      _guard(t);
      final result = await Isolate.run(() => publisherResults(markup));
      _guard(t);
      final key = q.toLowerCase();
      return [
        ...result.where((b) => b.title.toLowerCase() == key),
        ...result.where((b) => b.title.toLowerCase() != key)
      ];
    }
    final url = switch (src) {
      BookSource.gutenberg => Uri.https('gutendex.com', '/books/',
          {if (topic) 'topic': q else 'search': q, 'copyright': 'false'}),
      BookSource.openLibrary => Uri.https('openlibrary.org', '/search.json', {
          if (isbn(q)) 'isbn': q.replaceAll('-', '') else 'q': q,
          'limit': '16',
          'fields': 'key,title,author_name,first_publish_year,cover_i'
        }),
      BookSource.wikisource => Uri.https('ru.wikisource.org', '/w/api.php', {
          'action': 'query',
          'format': 'json',
          'formatversion': '2',
          'list': 'search',
          'srnamespace': '0',
          'srlimit': '15',
          'srprop': '',
          'srsearch': q
        })
    };
    final bytes = await _read(url, 768 * 1024, {'application/json'});
    _guard(t);
    final hits = await Isolate.run(
        () => decodeResults(src, jsonDecode(utf8.decode(bytes))));
    _guard(t);
    return hits;
  }

  static List<BookHit> publisherResults(Uint8List bytes) {
    final doc = html.parse(utf8.decode(bytes));
    final out = <BookHit>[];
    for (final a in doc.querySelectorAll('li.booklink a.link').take(24)) {
      final href = a.attributes['href'] ?? '',
          id = RegExp(r'^/ebooks/([0-9]{1,8})$').firstMatch(href)?.group(1);
      final title = _clean(a.querySelector('.title')?.text, 210);
      if (id == null || title.isEmpty) continue;
      final author = _clean(a.querySelector('.subtitle')?.text, 150);
      final cover = Uri.https('www.gutenberg.org',
          '/cache/epub/' + id + '/pg' + id + '.cover.small.jpg');
      out.add(BookHit(
          source: BookSource.gutenberg,
          id: id,
          title: title,
          author: author,
          cover: cover,
          page: Uri.https('www.gutenberg.org', href),
          file: Uri.https(
              'www.gutenberg.org', '/cache/epub/' + id + '/pg' + id + '.txt'),
          formats: const ['TXT: после проверки'],
          rights:
              'Перед получением текста приложение проверит права и формат в записи издателя. Пометка в США не определяет права в других странах.'));
    }
    return List.unmodifiable(out);
  }

  static List<BookHit> decodeResults(BookSource src, Object? raw) {
    if (raw is! Map) throw const FormatException();
    final rs = switch (src) {
      BookSource.gutenberg => raw['results'],
      BookSource.openLibrary => raw['docs'],
      BookSource.wikisource =>
        raw['query'] is Map ? raw['query']['search'] : null
    };
    if (rs is! List || rs.length > 100) throw const FormatException();
    final out = <BookHit>[];
    for (final mv in rs.take(24)) {
      if (mv is! Map) continue;
      final title = _clean(mv['title'], 210);
      if (title.isEmpty) continue;
      if (src == BookSource.gutenberg) {
        final id = mv['id'];
        if (id is! int || id < 1 || id > 10000000) continue;
        final formats = mv['formats'];
        if (formats is! Map) continue;
        final code = id.toString();
        Uri? safeItem(Object? s) {
          if (s is! String || s.length > 400) return null;
          final u = Uri.tryParse(s);
          return u != null &&
                  PublicBookHttp.approved(u) &&
                  u.host == 'www.gutenberg.org' &&
                  RegExp('^/(cache/epub/' + code + '/|ebooks/' + code + '[./])')
                      .hasMatch(u.path)
              ? u
              : null;
        }

        final txt = formats.entries.any((e) =>
            e.key is String &&
            (e.key as String).toLowerCase().startsWith('text/plain') &&
            safeItem(e.value) != null);
        final authors = mv['authors'];
        final summary = mv['summaries'];
        out.add(BookHit(
            source: src,
            id: code,
            title: title,
            author: authors is List
                ? authors
                    .whereType<Map>()
                    .take(4)
                    .map((v) => _clean(v['name'], 90))
                    .where((v) => v.isNotEmpty)
                    .join('; ')
                : '',
            summary: summary is List && summary.isNotEmpty
                ? _clean(summary.first, 350)
                : '',
            page: Uri.https('www.gutenberg.org', '/ebooks/' + code),
            cover: safeItem(formats['image/jpeg']),
            formats: [
              if (txt) 'TXT',
              if (safeItem(formats['application/epub+zip']) != null)
                'EPUB (на сайте)'
            ],
            file: txt && mv['copyright'] == false
                ? Uri.https('www.gutenberg.org',
                    '/cache/epub/' + code + '/pg' + code + '.txt')
                : null,
            rights:
                'Статус общественного достояния в США; для скачивания убедись, что издание разрешено в твоей стране.'));
      } else if (src == BookSource.openLibrary) {
        final id = mv['key'];
        if (id is! String || !RegExp(r'^/works/OL[0-9]+W$').hasMatch(id))
          continue;
        final authors = mv['author_name'], cover = mv['cover_i'];
        out.add(BookHit(
            source: src,
            title: title,
            id: id.split('/').last.toLowerCase(),
            author: authors is List
                ? authors
                    .take(4)
                    .map((s) => _clean(s, 90))
                    .where((v) => v.isNotEmpty)
                    .join('; ')
                : '',
            page: Uri.https('openlibrary.org', id),
            cover: cover is int && cover > 0
                ? Uri.https(
                    'covers.openlibrary.org',
                    '/b/id/' + cover.toString() + '-S.jpg',
                    {'default': 'false'})
                : null,
            summary: mv['first_publish_year'] is int
                ? 'Первая публикация: ' + mv['first_publish_year'].toString()
                : '',
            rights:
                'Библиографическая запись. Доступ и права проверяются у библиотеки.'));
      } else {
        final id = mv['pageid'];
        if (id is! int || id < 1 || mv['ns'] != 0) continue;
        out.add(BookHit(
            source: src,
            id: id.toString(),
            title: title,
            author: '',
            page: Uri.https(
                'ru.wikisource.org', '/w/index.php', {'curid': id.toString()}),
            rights:
                'Страница источника; доступность проверенного текста определяется отдельно.'));
      }
    }
    return List.unmodifiable(out);
  }

  Future<Uint8List> cover(BookHit h) async {
    if (h.cover == null) throw const FormatException();
    return _read(h.cover!, 192 * 1024, {'image/jpeg', 'image/png'});
  }

  Future<ReaderBook> acquire(BookHit hit) async {
    final t = _ticket, uri = hit.file;
    if (hit.source == BookSource.wikisource) {
      final id = int.tryParse(hit.id);
      if (id == null || id < 1 || id > 2147483647)
        throw const WikiFailure('Издание не подтверждено.');
      final u = Uri.https('ru.wikisource.org', '/w/api.php', {
        'action': 'parse',
        'format': 'json',
        'formatversion': '2',
        'pageid': id.toString(),
        'prop': 'text|categories|displaytitle|revid|sections'
      });
      final bytes = await _read(u, 2 * 1024 * 1024, {'application/json'});
      _guard(t);
      final result = await Isolate.run(
          () => VerifiedRussianText.parse(bytes, id, hit.title, hit.key));
      _guard(t);
      return result;
    }
    if (hit.source != BookSource.gutenberg ||
        uri == null ||
        !RegExp(r'^\d{1,8}$').hasMatch(hit.id) ||
        uri !=
            Uri.https('www.gutenberg.org',
                '/cache/epub/' + hit.id + '/pg' + hit.id + '.txt'))
      throw const WikiFailure('Прямой файл издания не подтверждён.');
    // Check publisher RDF at acquisition time; a third-party catalogue alone
    // is never the authority for rights, file type or a downloadable address.
    final metadata = await _read(
        Uri.https('www.gutenberg.org',
            '/cache/epub/' + hit.id + '/pg' + hit.id + '.rdf'),
        192 * 1024,
        {'application/rdf+xml', 'application/xml', 'text/xml'});
    _guard(t);
    final allowed = await Isolate.run(() => _allowedRdf(metadata, hit.id));
    _guard(t);
    if (!allowed)
      throw const WikiFailure('Издатель не подтвердил права или полный текст.');
    final b = await _read(uri, readerMaxXml, {'text/plain'});
    _guard(t);
    final book = await Isolate.run(() {
      final parsed =
          parseReaderFile({'name': 'project-gutenberg.txt', 'bytes': b});
      return ReaderBook(hit.title, parsed.chapters,
          catalogEditionId: hit.key,
          author: hit.author,
          provenance: 'Project Gutenberg · ' +
              hit.page.toString() +
              ' · Public domain in the USA, rights checked in publisher RDF; territory outside US may differ. Plain text, paginated locally.');
    });
    _guard(t);
    return book;
  }

  static bool _allowedRdf(Uint8List bytes, String id) {
    final raw = utf8.decode(bytes);
    if (RegExp(r'<!\s*(DOCTYPE|ENTITY)', caseSensitive: false).hasMatch(raw))
      return false;
    final xml = XmlDocument.parse(raw);
    final e = xml.descendants
        .whereType<XmlElement>()
        .where((x) =>
            x.name.local == 'ebook' &&
            x.attributes.any(
                (a) => a.name.local == 'about' && a.value == 'ebooks/' + id))
        .firstOrNull;
    if (e == null) return false;
    return e.descendants.whereType<XmlElement>().any((v) =>
            v.name.local == 'rights' &&
            v.innerText.trim() == 'Public domain in the USA.') &&
        e.descendants.whereType<XmlElement>().any((v) =>
            v.name.local == 'value' &&
            v.innerText.trim().toLowerCase().startsWith('text/plain'));
  }
}

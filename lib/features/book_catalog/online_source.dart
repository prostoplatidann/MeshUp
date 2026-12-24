import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:html/parser.dart' as html;
import 'package:html/dom.dart' as dom;

Future<Object?> _decodeResponse(Uint8List bytes) =>
    Isolate.run(() => jsonDecode(utf8.decode(bytes)));

/// Separate public-only client. Never use MeshApiClient or school credentials.
/// Each operation makes exactly one bounded HTTPS GET, with no redirects.
class WikisourceClient {
  WikisourceClient({HttpClient Function()? clientFactory})
      : _createClient = clientFactory ?? _defaultClient;
  final HttpClient Function() _createClient;
  static HttpClient _defaultClient() =>
      HttpClient()..findProxy = HttpClient.findProxyFromEnvironment;
  static const host = 'ru.wikisource.org';
  static const timeout = Duration(seconds: 25);
  HttpClient? _active;
  int _epoch = 0;

  void cancel() {
    _epoch++;
    _active?.close(force: true);
    _active = null;
  }

  static const repositoryHost = 'raw.githubusercontent.com';
  static const libraryTag = 'v1.11.1-beta.6';

  /// Fixed project-owned, versioned edition. The catalogue pins every byte
  /// using SHA-256 independently of GitHub. No search terms or student IDs.
  static Uri canonicalUri(String id) {
    if (!RegExp(r'^[a-z0-9._-]{1,120}$').hasMatch(id)) {
      throw const WikiFailure('Некорректный номер издания.');
    }
    return Uri.https(repositoryHost,
        '/prostoplatidann/MeshUp/refs/tags/$libraryTag/book_library/v1/$id.txt');
  }

  Future<Uint8List> _bytes(Uri uri, int cap,
      {required bool jsonResponse}) async {
    cancel();
    final generation = _epoch;
    final client = _createClient()
      ..connectionTimeout = const Duration(seconds: 9);
    // Bound the *decoded* body: a gzip response must not break valid access,
    // nor may it inflate beyond the cap. No custom CA or unsafe redirect.
    client.autoUncompress = true;
    _active = client;
    final service = jsonResponse ? 'Викитека' : 'GitHub';
    try {
      return await (() async {
        final request = await client.getUrl(uri);
        request.followRedirects = false;
        request.headers.set(
            HttpHeaders.acceptHeader,
            jsonResponse
                ? 'application/json'
                : 'text/plain, application/octet-stream');
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip, identity');
        request.headers.set(HttpHeaders.userAgentHeader,
            'MeshUpReader/1.1 (+https://github.com/prostoplatidann/MeshUp)');
        final response = await request.close();
        final status = response.statusCode;
        if (status == 429 || status == 503)
          throw WikiFailure(
              '$service временно перегружен (HTTP $status). Попробуйте позже.');
        if (status == 404 && !jsonResponse)
          throw const WikiFailure(
              'Издание ещё не доступно для этой версии МЭШапа (HTTP 404).');
        if (status != 200 || response.redirects.isNotEmpty)
          throw WikiFailure(
              '$service не выдал файл или каталог (HTTP $status).');
        final type = response.headers.contentType?.mimeType;
        if (jsonResponse
            ? type != 'application/json'
            : !const {'text/plain', 'application/octet-stream'}
                .contains(type)) {
          throw WikiFailure('$service вернул неожиданный формат.');
        }
        if (response.contentLength > cap)
          throw const WikiFailure('Размер ответа превышает безопасный предел.');
        final data = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (generation != _epoch) throw const WikiFailure('Запрос отменён.');
          if (data.length + chunk.length > cap)
            throw const WikiFailure(
                'Размер ответа превышает безопасный предел.');
          data.add(chunk);
        }
        if (generation != _epoch) throw const WikiFailure('Запрос отменён.');
        return data.takeBytes();
      })()
          .timeout(const Duration(seconds: 25),
              onTimeout: () => throw WikiFailure(
                  '$service не ответил за 25 секунд. Проверьте соединение и повторите.'));
    } on WikiFailure {
      rethrow;
    } on HandshakeException {
      throw WikiFailure('Не удалось проверить HTTPS-соединение с $service.');
    } on SocketException {
      throw WikiFailure(
          'Нет соединения с $service (DNS или сеть). Встроенные книги доступны.');
    } on TimeoutException {
      throw WikiFailure('$service не ответил вовремя.');
    } catch (_) {
      throw WikiFailure(
          'Не удалось получить данные от $service. Встроенные книги доступны.');
    } finally {
      client.close(force: true);
      if (identical(_active, client)) _active = null;
    }
  }

  Future<Uint8List> legacyText(String id,int size)async{
    if(!RegExp(r'^[a-z0-9._-]{1,120}$').hasMatch(id)||size<1||size>2*1024*1024)throw const WikiFailure('Некорректное издание.');
    return _bytes(Uri.https(repositoryHost,'/prostoplatidann/MeshUp/852019ebc9b13bbac0cd39465c55af176c2bff7d/assets/books/$id.txt'),size,jsonResponse:false);
  }
  Future<Uint8List> canonicalText(
      {required String editionId, required int expectedSize}) async {
    if (expectedSize < 1 || expectedSize > 2 * 1024 * 1024)
      throw const WikiFailure('Размер книги превышает предел читалки.');
    final data = await _bytes(canonicalUri(editionId), expectedSize,
        jsonResponse: false);
    if (data.length != expectedSize)
      throw const WikiFailure('Получена неполная книга. Скачивание отменено.');
    return data;
  }

  Future<Map<String, dynamic>> _get(
      Map<String, String> parameters, int cap) async {
    final uri = Uri.https(host, '/w/api.php',
        {'format': 'json', 'formatversion': '2', ...parameters});
    final bytes = await _bytes(uri, cap, jsonResponse: true);
    final generation = _epoch;
    final decoded = await _decodeResponse(bytes);
    if (generation != _epoch) throw const WikiFailure('Запрос отменён.');
    if (decoded is! Map<String, dynamic> || decoded.containsKey('error'))
      throw const WikiFailure('Викитека не смогла выполнить запрос.');
    return decoded;
  }

  Future<WikiSearchPage> search(String raw, {int offset = 0}) async {
    final query = raw.trim();
    if (query.runes.length < 2 ||
        query.runes.length > 120 ||
        offset < 0 ||
        offset > 2000 ||
        query.runes.any((r) => r < 32 || r == 127)) {
      throw const WikiFailure('Введите от 2 до 120 символов.');
    }
    final value = await _get({
      'action': 'query',
      'list': 'search',
      'srnamespace': '0',
      'srlimit': '10',
      'srprop': '',
      'sroffset': '$offset',
      'srsearch': query,
    }, 256 * 1024);
    return WikiSearchPage.decode(value);
  }

  Future<Uint8List> editionText(
      {required int revision,
      required String expectedTitle,
      required String block,
      required int blockIndex,
      required bool verse}) async {
    if (revision < 1) throw const WikiFailure('Редакция неизвестна.');
    final value = await _get({
      'action': 'parse',
      'oldid': '$revision',
      'prop': 'text|revid',
    }, 3 * 1024 * 1024);
    return Isolate.run(() => extractVerifiedText(value,
        revision: revision,
        expectedTitle: expectedTitle,
        block: block,
        blockIndex: blockIndex,
        verse: verse));
  }
}

class WikiFailure implements Exception {
  const WikiFailure(this.message);
  final String message;
}

class WikiHit {
  const WikiHit(this.pageId, this.title);
  final int pageId;
  final String title;
  Uri get uri =>
      Uri.https(WikisourceClient.host, '/w/index.php', {'curid': '$pageId'});
}

class WikiSearchPage {
  const WikiSearchPage(this.hits, this.nextOffset);
  final List<WikiHit> hits;
  final int? nextOffset;
  factory WikiSearchPage.decode(Map data) {
    final q = data['query'];
    final list = q is Map ? q['search'] : null;
    if (list is! List || list.length > 10)
      throw const WikiFailure('Некорректная выдача.');
    final hits = <WikiHit>[];
    final seen = <int>{};
    for (final x in list) {
      if (x is! Map ||
          x['ns'] != 0 ||
          x['pageid'] is! int ||
          x['title'] is! String) continue;
      final id = x['pageid'] as int, title = x['title'] as String;
      if (id < 1 ||
          !seen.add(id) ||
          title.isEmpty ||
          title.length > 300 ||
          title.runes.any((r) => r < 32 || r == 127)) continue;
      hits.add(WikiHit(id, title));
    }
    final continuation = data['continue'];
    final offset = continuation is Map ? continuation['sroffset'] : null;
    return WikiSearchPage(List.unmodifiable(hits),
        offset is int && offset > 0 && offset <= 2000 ? offset : null);
  }
}

/// Convert only a curator-selected block of a pinned revision to inert text.
/// The caller checks the exact curated byte count and hash before the existing
/// bounded reader parser ever receives it. An unexpected page shape fails.
Uint8List extractVerifiedText(Map data,
    {required int revision,
    required String expectedTitle,
    required String block,
    required int blockIndex,
    required bool verse}) {
  final p = data['parse'];
  if (p is! Map ||
      p['revid'] != revision ||
      p['title'] != expectedTitle ||
      p['text'] is! String ||
      !const {'indent', 'text', 'poem'}.contains(block) ||
      blockIndex < 0 ||
      blockIndex > 16) {
    throw const WikiFailure('Редакция не совпадает с проверенным источником.');
  }
  final raw = p['text'] as String;
  if (raw.length > 3 * 1024 * 1024)
    throw const WikiFailure('Документ слишком большой.');
  final parsed = html.parse(raw);
  final candidates = parsed.querySelectorAll('div.$block');
  if (blockIndex >= candidates.length)
    throw const WikiFailure('Структура издания изменилась.');
  final selected = candidates[blockIndex];
  for (final element in selected.querySelectorAll(
      'script,style,link,iframe,object,embed,svg,img,video,audio,form,.toc,.ws-noexport,.mw-editsection,.reference,.references,.references-small,.linenum,.linenumright')) {
    element.remove();
  }
  String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
  String poem(dom.Element e) {
    final out = StringBuffer();
    void visit(dom.Node n) {
      if (n is dom.Text) {
        out.write(n.data.replaceAll(RegExp(r'[\r\n]+'), ' '));
        return;
      }
      if (n is dom.Element && n.localName == 'br') {
        out.write('\n');
        return;
      }
      for (final child in n.nodes) {
        visit(child);
      }
    }

    visit(e);
    return out
        .toString()
        .split('\n')
        .map(clean)
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim()
        .replaceFirst(RegExp(r'\n\s*<\d{4}>\s*$'), '');
  }

  final parts = <String>[];
  if (verse) {
    parts.add(poem(selected));
  } else {
    bool visitBlocks(dom.Element node) {
      for (final child in node.children) {
        final name = child.localName;
        dom.Element? heading;
        if (const {'h2', 'h3', 'h4', 'h5'}.contains(name)) heading = child;
        if (child.classes.contains('mw-heading'))
          heading = child.querySelector('h2,h3,h4,h5');
        if (heading != null) {
          final value = clean(heading.text);
          if (value.toLowerCase().startsWith('примечан') ||
              value.toLowerCase().startsWith('комментар') ||
              value.toLowerCase().startsWith('приложен') ||
              value.toLowerCase().startsWith('см. также')) return false;
          if (value.isNotEmpty) parts.add(value);
        } else if (name == 'p' || name == 'blockquote' || name == 'table') {
          final value = child.querySelector('br') == null
              ? clean(child.text)
              : poem(child);
          if (value.isNotEmpty) parts.add(value);
        } else if (child.classes.contains('poem')) {
          final value = poem(child);
          if (value.isNotEmpty) parts.add(value);
        } else if (name == 'div' || name == 'section') {
          if (child.children.isEmpty ||
              !child.children.any((e) => const {
                    'p',
                    'div',
                    'section',
                    'h2',
                    'h3',
                    'h4',
                    'table'
                  }.contains(e.localName))) {
            final value = clean(child.text);
            if (value.isNotEmpty) parts.add(value);
          } else if (!visitBlocks(child)) return false;
        }
      }
      return true;
    }

    visitBlocks(selected);
  }
  final text = parts.where((s) => s.isNotEmpty).join('\n\n').trim();
  if (text.isEmpty || text.runes.length > 600000)
    throw const WikiFailure('Текст не входит в пределы читалки.');
  return Uint8List.fromList(utf8.encode(text));
}

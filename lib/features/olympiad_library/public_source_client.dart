import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'library_models.dart';
import 'publication_parser.dart';

/// Deliberately no AuthSession, cookie jar, student IDs, API base or WebView.
class PublicSourceClient {
  final http.Client Function() createClient;
  PublicSourceClient({http.Client Function()? createClient})
      : createClient = createClient ?? http.Client.new;
  static const maxBytes = 2 * 1024 * 1024;
  Future<List<Publication>> load(SourcePage page) async {
    final client = createClient();
    try {
      Future<List<Publication>> run() async {
        final parsed = await _get(client, page.url, page.kind);
        if (parsed.feed != null &&
            page.kind != PageKind.materials &&
            parsed.feed != page.url) {
          try {
            final rss = await _get(client, parsed.feed!, PageKind.news);
            final seen = <Uri>{};
            return [...rss.entries, ...parsed.entries]
                .where((e) => seen.add(e.url))
                .take(40)
                .toList();
          } catch (_) {
            if (parsed.entries.isEmpty) rethrow;
          }
        }
        return parsed.entries;
      }

      return await run().timeout(const Duration(seconds: 15));
    } finally {
      client.close();
    }
  }

  Future<ParsedPage> _get(http.Client client, Uri uri, PageKind kind) async {
    for (var redirects = 0; redirects <= 3; redirects++) {
      if (publicLink('$uri', httpsOnly: true) == null)
        throw const FormatException('Нужен публичный HTTPS-адрес');
      final req = http.Request('GET', uri)..followRedirects = false;
      final res = await client.send(req);
      if ({301, 302, 303, 307, 308}.contains(res.statusCode)) {
        final next = publicLink(res.headers['location'] ?? '',
            base: uri, httpsOnly: true);
        await res.stream.listen((_) {}).cancel();
        if (next == null) throw const FormatException('Недопустимый переход');
        uri = next;
        continue;
      }
      if (res.statusCode != 200)
        throw FormatException('Ответ сайта: ${res.statusCode}');
      final type = (res.headers['content-type'] ?? '').toLowerCase();
      if (type.isNotEmpty && !['html', 'xml', 'text/plain'].any(type.contains))
        throw const FormatException(
            'Укажите страницу материалов, а не отдельный файл');
      final buffer = BytesBuilder(copy: false);
      await for (final bytes in res.stream) {
        if (buffer.length + bytes.length > maxBytes)
          throw const FormatException('Страница больше 2 МБ');
        buffer.add(bytes);
      }
      final body = utf8.decode(buffer.takeBytes());
      return PublicationParser.parse(body, uri, kind);
    }
    throw const FormatException('Слишком много перенаправлений');
  }
}

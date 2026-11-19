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
    final doc = await _open(client, uri), res = doc.response;
    final type = (res.headers['content-type'] ?? '').toLowerCase();
    if (type.isNotEmpty && !['html', 'xml', 'text/plain'].any(type.contains))
      throw const FormatException(
          'Нужна страница материалов, не отдельный файл');
    final body = utf8.decode(await _read(res, maxBytes));
    return PublicationParser.parse(body, doc.url, kind);
  }

  static Future<({Uri url, http.StreamedResponse response})> _open(
      http.Client client, Uri uri) async {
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
      return (url: uri, response: res);
    }
    throw const FormatException('Слишком много перенаправлений');
  }

  static Future<Uint8List> _read(
      http.StreamedResponse response, int limit) async {
    final buf = BytesBuilder(copy: false);
    if ((response.contentLength ?? 0) > limit)
      throw const FormatException('Файл слишком большой');
    await for (final chunk in response.stream) {
      if (buf.length + chunk.length > limit)
        throw const FormatException('Файл слишком большой');
      buf.add(chunk);
    }
    return buf.takeBytes();
  }

  static bool canDownload(Publication p) =>
      p.kind == PublicationKind.material &&
      publicLink('${p.url}', httpsOnly: true) != null &&
      RegExp(r'\.(?:pdf|zip)$', caseSensitive: false).hasMatch(p.url.path);
  Future<({Uint8List bytes, String mime, String name})> download(
      Publication p) async {
    if (!canDownload(p))
      throw const FormatException('Нет прямой ссылки на PDF/ZIP');
    final client = createClient();
    try {
      Future<({Uint8List bytes, String mime, String name})> run() async {
        final doc = await _open(client, p.url),
            bytes = await _read(doc.response, 20 * 1024 * 1024);
        final pdf = p.url.path.toLowerCase().endsWith('.pdf');
        final signature = pdf ? [37, 80, 68, 70, 45] : [80, 75];
        if (bytes.length < signature.length ||
            !signature.asMap().entries.every((e) => bytes[e.key] == e.value))
          throw const FormatException('Вместо файла сайт вернул другой ответ');
        final label =
            p.title.replaceAll(RegExp(r'[^a-zA-Zа-яА-ЯёЁ0-9 _-]'), ' ').trim();
        final basename = label.isEmpty
            ? 'Материал'
            : label.substring(0, label.length.clamp(0, 85));
        return (
          bytes: bytes,
          mime: pdf ? 'application/pdf' : 'application/zip',
          name: '$basename.${pdf ? "pdf" : "zip"}'
        );
      }

      return await run().timeout(const Duration(seconds: 45));
    } finally {
      client.close();
    }
  }
}

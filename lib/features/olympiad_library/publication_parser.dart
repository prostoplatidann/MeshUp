import '../../core/models/practice_grade.dart';
import 'package:html/parser.dart' as html;
import 'package:html/dom.dart' show Element;
import 'package:xml/xml.dart';
import 'library_models.dart';

typedef ParsedPage = ({List<Publication> entries, Uri? feed});

/// Parse links, never render/execute organizer HTML in the diary. A menu entry
/// named «Новости» is not a news story. A cloud folder is a link, not a PDF.
class PublicationParser {
  static final _file = RegExp(r'\.(pdf|docx?|pptx?|xlsx?|zip|rar|rtf|odt)$',
      caseSensitive: false);
  static final _article = RegExp(
      r'/(?:news|novosti|tpost|post|articles?)/[^/]+',
      caseSensitive: false);
  static final _spaces = RegExp(r'\s+');
  static bool _insideArticle(Element link) {
    for (var parent = link.parent; parent != null; parent = parent.parent) {
      if (parent.localName == 'article') return true;
    }
    return false;
  }

  static String _label(String text) {
    final s = text.replaceAll(_spaces, ' ').trim();
    return s.length > 160 ? '${s.substring(0, 157)}…' : s;
  }

  static ParsedPage parse(String body, Uri origin, PageKind kind) {
    if (RegExp(r'<(?:rss|feed|rdf:RDF)(?:\s|>)', caseSensitive: false)
        .hasMatch(body.substring(0, body.length.clamp(0, 2048)))) {
      return (entries: _syndicated(body, origin, kind), feed: null);
    }
    final doc = html.parse(body), seen = <Uri>{};
    final news = <Publication>[], files = <Publication>[];
    final feed = doc
        .querySelectorAll('link[rel~=alternate][href]')
        .where((e) => {'application/rss+xml', 'application/atom+xml'}
            .contains(e.attributes['type']))
        .map((e) =>
            publicLink(e.attributes['href']!, base: origin, httpsOnly: true))
        .nonNulls
        .where((u) => u.host == origin.host)
        .firstOrNull;
    String heading = '';
    for (final a in doc.querySelectorAll('h2,h3,h4,a[href]')) {
      if (a.localName != 'a') {
        heading = _label(a.text);
        continue;
      }
      final u = publicLink(a.attributes['href']!, base: origin);
      if (u == null || u == origin || seen.contains(u)) continue;
      final path = u.path;
      final material = _file.hasMatch(path) ||
          kind == PageKind.materials &&
              ({'disk.yandex.ru', 'yadi.sk', 'drive.google.com'}
                      .contains(u.host) ||
                  u.queryParameters['accept'] == 'zip');
      final newsLink = kind != PageKind.materials &&
          u.host == origin.host &&
          (_article.hasMatch(path) ||
              kind == PageKind.news && _insideArticle(a));
      if (!material && !newsLink) continue;
      var label = _label(a.text.isEmpty ? a.attributes['title'] ?? '' : a.text);
      if (material &&
          (label.isEmpty ||
              {'скачать', 'открыть', 'загрузить'}
                  .contains(label.toLowerCase())))
        label = u.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
      if (label.isEmpty || !material && label.length < 5) continue;
      // Do not inherit a previous article's grade just because a heading preceded this link.
      final task = material &&
          RegExp(r'задани|условия|решения|вариант', caseSensitive: false)
              .hasMatch(label);
      final grades =
          task ? PracticeGrade.explicitCaption(label) : const <int>[];
      if (material &&
          kind == PageKind.materials &&
          heading.isNotEmpty &&
          heading != label) label = '$heading · $label';
      seen.add(u);
      final bucket = material ? files : news;
      if (bucket.length < (kind == PageKind.discover ? 20 : 40))
        bucket.add(Publication(_label(label), u,
            material ? PublicationKind.material : PublicationKind.news,
            practice: task, grades: grades));
    }
    return (entries: [...news, ...files].take(40).toList(), feed: feed);
  }

  static List<Publication> _syndicated(String body, Uri origin, PageKind kind) {
    final result = <Publication>[], seen = <Uri>{};
    final doc = XmlDocument.parse(body);
    for (final item in doc.descendants
        .whereType<XmlElement>()
        .where((e) => {'item', 'entry'}.contains(e.name.local))) {
      final children = item.childElements;
      String text(String name) =>
          children
              .where((e) => e.name.local == name)
              .firstOrNull
              ?.innerText
              .trim() ??
          '';
      final link = children
          .where((e) =>
              e.name.local == 'link' &&
              (e.getAttribute('rel') ?? 'alternate') == 'alternate')
          .firstOrNull;
      final uri = publicLink(
          link?.getAttribute('href') ?? link?.innerText ?? '',
          base: origin);
      final title = _label(text('title'));
      if (uri == null || title.isEmpty || !seen.add(uri)) continue;
      result.add(Publication(
          title,
          uri,
          kind == PageKind.materials
              ? PublicationKind.material
              : PublicationKind.news,
          practice: kind == PageKind.materials &&
              RegExp(r'задани|условия|решения|вариант', caseSensitive: false)
                  .hasMatch(title),
          grades: kind == PageKind.materials
              ? PracticeGrade.explicitCaption(title)
              : const [],
          date: _label([text('published'), text('pubDate'), text('updated')]
                  .where((s) => s.isNotEmpty)
                  .firstOrNull ??
              '')));
      if (result.length >= 40) break;
    }
    return result;
  }
}

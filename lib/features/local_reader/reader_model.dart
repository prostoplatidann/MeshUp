import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

const readerMaxXml = 2 * 1024 * 1024;
const readerMaxArchive = 12 * 1024 * 1024;

/// Extension only, never inspect or follow the source URL for format selection.
String? readerAttachmentFormat(String name) {
  final ext = name.trim().split('.').last.toLowerCase();
  return name.trim().contains('.') && const {'txt', 'epub', 'fb2'}.contains(ext)
      ? ext
      : null;
}

int readerAttachmentLimit(String format) =>
    format == 'epub' ? readerMaxArchive : readerMaxXml;

/// Filename metadata is never a path. Keep a safe, bounded display name.
String readerAttachmentName(String raw, String format) {
  if (!const {'txt', 'epub', 'fb2'}.contains(format))
    throw const FormatException();
  final dot = raw.lastIndexOf('.');
  final stem = dot > 0 ? raw.substring(0, dot) : raw;
  final cleaned = String.fromCharCodes(
    stem.runes.map(
      (r) => r < 32 || r == 127 || r == 47 || r == 92 || r == 58 ? 95 : r,
    ),
  ).trim();
  final short = String.fromCharCodes(cleaned.runes.take(80));
  return '${short.isEmpty ? 'Материал' : short}.$format';
}

const readerMaxText = 600000;
const readerMaxChapters = 200;
const readerMaxBooks = 20;
const readerMaxShelf = 8 * 1024 * 1024;

class ReaderChapter {
  ReaderChapter(this.title, this.pages);
  final String title;
  final List<String> pages;

  Map<String, Object> toJson() => {'title': title, 'pages': pages};

  factory ReaderChapter.fromJson(Map data) {
    final title = data['title'];
    final pages = data['pages'];
    if (title is! String ||
        title.length > 400 ||
        pages is! List ||
        pages.isEmpty ||
        pages.length > 800 ||
        pages.any((p) => p is! String || p.isEmpty || p.length > 3600)) {
      throw const FormatException();
    }
    return ReaderChapter(title, pages.cast<String>().toList());
  }
}

class ReaderBook {
  ReaderBook(
    this.name,
    this.chapters, {
    this.chapter = 0,
    this.page = 0,
    this.catalogEditionId,
    this.author,
    this.provenance,
    Set<String>? bookmarks,
  }) : bookmarks = bookmarks ?? {};
  final String name;
  final String? catalogEditionId, author, provenance;
  final List<ReaderChapter> chapters;
  int chapter;
  int page;
  final Set<String> bookmarks;

  int get totalPages => chapters.fold(0, (n, c) => n + c.pages.length);
  int get ordinal =>
      chapters.take(chapter).fold(0, (n, c) => n + c.pages.length) + page + 1;
  String get position => '$chapter:$page';
  double get progress => ordinal / totalPages;

  Map<String, Object> toJson() => {
        'name': name,
        if (author != null) 'author': author!,
        if (provenance != null) 'provenance': provenance!,
        if (catalogEditionId != null) 'catalogEditionId': catalogEditionId!,
        'chapters': chapters.map((c) => c.toJson()).toList(),
        'chapter': chapter,
        'page': page,
        'bookmarks': bookmarks.toList(),
      };

  factory ReaderBook.fromJson(Map data) {
    final name = data['name'];
    final raw = data['chapters'];
    final chapter = data['chapter'];
    final page = data['page'];
    final marks = data['bookmarks'];
    final catalogId = data['catalogEditionId'];
    if ((catalogId != null &&
            (catalogId is! String ||
                !RegExp(r'^[a-z0-9._-]{1,120}$').hasMatch(catalogId))) ||
        name is! String ||
        name.isEmpty ||
        name.length > 255 ||
        raw is! List ||
        raw.isEmpty ||
        raw.length > readerMaxChapters ||
        chapter is! int ||
        chapter < 0 ||
        chapter >= raw.length ||
        page is! int ||
        page < 0 ||
        marks is! List ||
        marks.length > 800) {
      throw const FormatException();
    }
    final chapters = raw.map((c) => ReaderChapter.fromJson(c as Map)).toList();
    if (page >= chapters[chapter].pages.length ||
        chapters.fold<int>(
              0,
              (n, c) => n + c.pages.fold<int>(0, (n, p) => n + p.length),
            ) >
            readerMaxText * 2) {
      throw const FormatException();
    }
    final valid = <String>{
      for (var c = 0; c < chapters.length; c++)
        for (var p = 0; p < chapters[c].pages.length; p++) '$c:$p',
    };
    if (marks.any((m) => !valid.contains(m))) throw const FormatException();
    return ReaderBook(
      name,
      chapters,
      chapter: chapter,
      page: page,
      catalogEditionId: catalogId as String?,
      provenance: data['provenance'] is String
          ? _short(data['provenance'] as String, 850)
          : null,
      author: data['author'] is String
          ? _short(data['author'] as String, 200)
          : null,
      bookmarks: marks.cast<String>().toSet(),
    );
  }
}

String _short(String s, [int limit = 200]) =>
    String.fromCharCodes(s.trim().runes.take(limit));

String _decode(Uint8List bytes, int limit) {
  if (bytes.isEmpty || bytes.length > limit) throw const FormatException();
  final text = utf8.decode(bytes);
  if (text.runes.any(
    (r) => (r < 32 && r != 9 && r != 10 && r != 13) || r == 127,
  )) {
    throw const FormatException();
  }
  return text.replaceFirst('\uFEFF', '');
}

XmlElement _xml(Uint8List bytes, int limit) {
  final raw = _decode(bytes, limit);
  // No DTD/entity declarations, XML inclusion, or active object processing.
  if (RegExp(r'<!\s*(DOCTYPE|ENTITY)', caseSensitive: false).hasMatch(raw)) {
    throw const FormatException();
  }
  final root = XmlDocument.parse(raw).rootElement;
  final stack = <(XmlNode, int)>[(root, 1)];
  var visited = 0;
  while (stack.isNotEmpty) {
    final (node, depth) = stack.removeLast();
    if (++visited > 100000 || depth > 64) throw const FormatException();
    for (final child in node.children) {
      stack.add((child, depth + 1));
    }
  }
  return root;
}

Iterable<XmlElement> _elements(XmlNode n, String kind) =>
    n.descendants.whereType<XmlElement>().where((e) => e.name.local == kind);
XmlElement? _first(XmlNode n, String kind) => _elements(n, kind).firstOrNull;

const _excluded = {
  'script',
  'style',
  'head',
  'svg',
  'math',
  'iframe',
  'object',
  'embed',
  'audio',
  'video',
  'image',
  'img',
  'canvas',
  'binary',
  'form',
  'input',
  'button',
  'link',
  'meta',
  'noscript',
};
const _blocks = {
  'p',
  'div',
  'section',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'li',
  'title',
  'subtitle',
  'poem',
  'stanza',
  'v',
  'epigraph',
  'br',
  'empty-line',
  'blockquote',
  'tr',
};

String _plain(XmlNode root) {
  final text = StringBuffer();
  void visit(XmlNode n) {
    if (n is XmlElement) {
      final tag = n.name.local.toLowerCase();
      if (_excluded.contains(tag)) return;
      if (_blocks.contains(tag)) text.write('\n');
      for (final child in n.children) {
        visit(child);
      }
      if (_blocks.contains(tag)) text.write('\n');
    } else if (n is XmlText || n is XmlCDATA) {
      text.write(n.value);
    }
    if (text.length > readerMaxText * 2) throw const FormatException();
  }

  visit(root);
  return text
      .toString()
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r' *\r?\n *'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

List<String> _paginate(String text) {
  final points = text.runes.toList();
  final pages = <String>[];
  var offset = 0;
  while (offset < points.length) {
    var end = (offset + 1200).clamp(0, points.length);
    if (end < points.length) {
      for (var i = end - 1; i > offset + 850; i--) {
        if (points[i] == 10 || points[i] == 32) {
          end = i + 1;
          break;
        }
      }
    }
    final page = String.fromCharCodes(points.sublist(offset, end)).trim();
    if (page.isNotEmpty) pages.add(page);
    offset = end;
  }
  return pages;
}

String _resolve(String base, String href) {
  final uri = Uri.parse(href);
  if (uri.hasScheme ||
      uri.hasAuthority ||
      uri.hasQuery ||
      uri.hasFragment ||
      href.startsWith('/') ||
      href.contains(r'\')) {
    throw const FormatException();
  }
  final parts = base.split('/')..removeLast();
  for (final segment in uri.pathSegments) {
    if (segment == '..') {
      if (parts.isEmpty) throw const FormatException();
      parts.removeLast();
    } else if (segment != '.') {
      if (segment.isEmpty ||
          segment.contains('/') ||
          segment.contains(r'\') ||
          segment.contains(':') ||
          segment.runes.any((c) => c < 32)) {
        throw const FormatException();
      }
      parts.add(segment);
    }
  }
  if (parts.isEmpty) throw const FormatException();
  return parts.join('/');
}

/// Inputs are bounded by the native picker before being transported; the
/// parser validates format and limits independently. Only plain text survives.
ReaderBook parseReaderFile(
  Map<dynamic, dynamic> picked, {
  int xmlLimit = readerMaxXml,
  int textLimit = readerMaxText,
}) {
  final name = picked['name'];
  if (name is! String ||
      name.length > 255 ||
      name.isEmpty ||
      name.contains('/') ||
      name.contains(r'\') ||
      name.runes.any((c) => c < 32)) throw const FormatException();
  final ext = name.split('.').last.toLowerCase();
  final chapters = <ReaderChapter>[];
  var total = 0;
  void add(String title, String value) {
    final text = value.trim();
    if (text.isEmpty) return;
    total += text.runes.length;
    if (total > textLimit || chapters.length >= readerMaxChapters) {
      throw const FormatException();
    }
    chapters.add(
      ReaderChapter(
        _short(title).isEmpty ? 'Глава ${chapters.length + 1}' : _short(title),
        _paginate(text),
      ),
    );
  }

  if (ext == 'txt') {
    // TXT is UTF-8 only; divide explicitly at form headings rather than
    // trying to execute markup. A plain file has one logical chapter.
    add('Текст', _decode(picked['bytes'] as Uint8List, xmlLimit));
  } else if (ext == 'fb2') {
    final root = _xml(picked['bytes'] as Uint8List, xmlLimit);
    if (root.name.local != 'FictionBook') throw const FormatException();
    for (final body in root.childElements.where(
      (n) => n.name.local == 'body',
    )) {
      final sections = body.childElements.where(
        (n) => n.name.local == 'section',
      );
      if (sections.isEmpty) {
        add('Текст', _plain(body));
      }
      for (final section in sections) {
        final title = section.childElements
            .where((n) => n.name.local == 'title')
            .firstOrNull;
        add(title == null ? '' : _plain(title), _plain(section));
      }
    }
  } else if (ext == 'epub') {
    final entries = picked['entries'];
    if (entries is! Map ||
        entries.length > 768 ||
        entries['mimetype'] is! Uint8List ||
        utf8.decode(entries['mimetype'] as Uint8List) !=
            'application/epub+zip') {
      throw const FormatException();
    }
    Uint8List member(String path) {
      final bytes = entries[path];
      if (bytes is! Uint8List) throw const FormatException();
      return bytes;
    }

    // This MVP rejects encrypted/DRM EPUBs, not just malformed books.
    if (entries.containsKey('META-INF/encryption.xml'))
      throw const FormatException();
    final container = _xml(member('META-INF/container.xml'), xmlLimit);
    if (container.name.local != 'container') throw const FormatException();
    final rootfile = _first(container, 'rootfile')?.getAttribute('full-path');
    if (rootfile == null || rootfile != _resolve('_', rootfile))
      throw const FormatException();
    final opf = _xml(member(rootfile), xmlLimit);
    if (opf.name.local != 'package') throw const FormatException();
    final manifest = _first(opf, 'manifest');
    final spine = _first(opf, 'spine');
    if (manifest == null || spine == null) throw const FormatException();
    final items = <String, String>{};
    for (final item in manifest.childElements.where(
      (e) => e.name.local == 'item',
    )) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id == null || id.isEmpty || href == null || items.containsKey(id))
        throw const FormatException();
      if (item.getAttribute('media-type') == 'application/xhtml+xml' ||
          item.getAttribute('media-type') == 'text/html') {
        items[id] = _resolve(rootfile, href);
      }
    }
    final seen = <String>{};
    for (final ref in spine.childElements.where(
      (e) => e.name.local == 'itemref',
    )) {
      final path = items[ref.getAttribute('idref')];
      if (path == null || !seen.add(path) || seen.length > readerMaxChapters)
        throw const FormatException();
      final html = _xml(member(path), xmlLimit);
      if (html.name.local.toLowerCase() != 'html')
        throw const FormatException();
      final body = _first(html, 'body');
      if (body == null) throw const FormatException();
      final heading =
          _first(body, 'h1') ?? _first(body, 'h2') ?? _first(body, 'h3');
      add(heading == null ? '' : _plain(heading), _plain(body));
    }
  } else {
    throw const FormatException();
  }
  if (chapters.isEmpty) throw const FormatException();
  return ReaderBook(_short(name, 255), chapters);
}

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show compute;

import '../local_reader/reader_model.dart';
import 'online_source.dart';

part 'catalog_data.dart';
part 'online_catalog_data.dart';

/// Immutable curated metadata. Bundled editions require no network; pinned
/// online editions require an explicit client supplied by the guarded UI.
class CatalogEdition {
  const CatalogEdition({
    required this.id,
    required this.title,
    required this.author,
    required this.year,
    required this.genre,
    required this.description,
    required this.color,
    required this.asset,
    required this.sizeBytes,
    required this.sha,
    required this.sourceTitle,
    required this.sourceEdition,
    required this.revision,
    required this.authorDeathYear,
    this.remoteBlock,
    this.blockIndex = 0,
    this.verse = false,
  });

  final String id, title, author, genre, description, color, asset, sha;
  final String sourceTitle, sourceEdition;
  final int year, sizeBytes, revision, authorDeathYear;
  final String? remoteBlock;
  final int blockIndex;
  final bool verse;
  bool get online => remoteBlock != null;

  String get bookName => '$author — $title';
  Uri get sourceUri => Uri.https(
      'ru.wikisource.org', '/w/index.php', {'oldid': revision.toString()});
  Uri get historyUri => Uri.https('ru.wikisource.org', '/w/index.php',
      {'title': sourceTitle, 'action': 'history'});
  static final licenseUri =
      Uri.https('creativecommons.org', '/licenses/by-sa/4.0/deed.ru');

  bool matches(ReaderBook book) =>
      book.catalogEditionId == id && book.name == bookName;

  /// Use exactly the existing, bounded, inert text parser. A manifest hash
  /// protects against corrupted assets; the manifest is part of the APK.
  Future<ReaderBook> loadBook(
      {AssetBundle? bundle,
      WikisourceClient? wiki,
      bool Function()? stillCurrent}) async {
    void checkCurrent() {
      if (stillCurrent?.call() == false)
        throw const WikiFailure('Загрузка отменена.');
    }

    checkCurrent();
    final Uint8List bytes;
    if (online) {
      if (wiki == null)
        throw const WikiFailure('Загрузка книги требует явного действия.');
      bytes = await wiki.editionText(
          revision: revision,
          expectedTitle: sourceTitle,
          block: remoteBlock!,
          blockIndex: blockIndex,
          verse: verse);
    } else {
      final raw = await (bundle ?? rootBundle).load(asset);
      bytes = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
    }
    checkCurrent();
    final book =
        await compute(_verifiedBook, (id, bookName, bytes, sizeBytes, sha));
    checkCurrent();
    return book;
  }

  factory CatalogEdition.fromJson(Map data) {
    final id = data['id'];
    final asset = data['asset'];
    final bytes = data['sizeBytes'];
    final rev = data['revision'];
    final sha = data['sha256'];
    final remote = data['remoteBlock'];
    String s(String key) {
      final value = data[key];
      if (value is! String || value.trim().isEmpty || value.length > 2000) {
        throw const FormatException();
      }
      return value;
    }

    if (id is! String ||
        !RegExp(r'^[a-z0-9._-]{1,120}$').hasMatch(id) ||
        asset is! String ||
        (remote == null &&
            !RegExp(r'^assets/books/[a-z0-9_-]+\.txt$').hasMatch(asset)) ||
        (remote != null &&
            (!const {'text', 'indent', 'poem'}.contains(remote) ||
                asset.isNotEmpty)) ||
        rev is! int ||
        rev <= 0 ||
        bytes is! int ||
        bytes < 1 ||
        bytes > readerMaxXml ||
        sha is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha) ||
        data['year'] is! int ||
        data['authorDeathYear'] is! int) {
      throw const FormatException('Некорректная запись каталога');
    }
    return CatalogEdition(
      id: id,
      title: s('title'),
      author: s('author'),
      year: data['year'] as int,
      genre: s('genre'),
      description: s('description'),
      color: s('color'),
      asset: asset,
      sizeBytes: bytes,
      sha: sha,
      sourceTitle: s('sourceTitle'),
      sourceEdition: s('sourceEdition'),
      revision: rev,
      authorDeathYear: data['authorDeathYear'] as int,
      remoteBlock: remote as String?,
      blockIndex: ((data['blockIndex'] ?? 0) as int),
      verse: data['verse'] == true,
    );
  }
}

ReaderBook _verifiedBook((String, String, Uint8List, int, String) input) {
  final (id, name, bytes, size, sha) = input;
  if (bytes.length != size || sha256.convert(bytes).toString() != sha)
    throw const WikiFailure(
        'Текст не совпал с проверенной редакцией. Загрузка отменена.');
  final parsed = parseReaderFile({'name': '$id.txt', 'bytes': bytes});
  return ReaderBook(name, parsed.chapters, catalogEditionId: id);
}

class BookCatalog {
  const BookCatalog(this.editions);
  final List<CatalogEdition> editions;
  static Future<BookCatalog> load({AssetBundle? bundle}) async {
    final raw = bundle == null
        ? _catalogManifest
        : await bundle.loadString('assets/books/catalog.json');
    return decode(raw);
  }

  static BookCatalog get approvedOnline => decode(_onlineCatalogManifest);

  static BookCatalog decode(String raw) {
    if (raw.length > 1000000) throw const FormatException();
    final list = jsonDecode(raw);
    if (list is! List || list.length > 500) throw const FormatException();
    final editions = <CatalogEdition>[];
    final seen = <String>{};
    for (final item in list) {
      final edition = CatalogEdition.fromJson(item as Map);
      if (!seen.add(edition.id)) throw const FormatException();
      editions.add(edition);
    }
    return BookCatalog(List.unmodifiable(editions));
  }

  List<String> get genres => editions.map((e) => e.genre).toSet().toList();

  static String normalize(String text) => text
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[^а-яa-z0-9]+'), ' ')
      .trim();

  List<CatalogEdition> search(String query, {String? genre}) {
    final terms =
        normalize(query).split(' ').where((s) => s.isNotEmpty).toList();
    final results = <(CatalogEdition, int)>[];
    for (final edition in editions) {
      if (genre != null && edition.genre != genre) continue;
      final title = normalize(edition.title);
      final author = normalize(edition.author);
      final description = normalize('${edition.genre} ${edition.description}');
      var score = 0;
      var matches = true;
      for (final term in terms) {
        if (title.contains(term)) {
          score += title.startsWith(term) ? 5 : 4;
        } else if (author.contains(term)) {
          score += 3;
        } else if (description.contains(term)) {
          score += 1;
        } else {
          matches = false;
          break;
        }
      }
      if (matches) results.add((edition, score));
    }
    results.sort((a, b) {
      final ranked = b.$2.compareTo(a.$2);
      return ranked != 0
          ? ranked
          : editions.indexOf(a.$1).compareTo(editions.indexOf(b.$1));
    });
    return [for (final item in results) item.$1];
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:pub_semver/pub_semver.dart';

/// Public release metadata only. Never uses auth/session cookies or an APK URL
/// from the release body. Browser + Android own download and installation.
class CatalogRelease {
  static const repository = 'prostoplatidann/MeshUp';
  static const assetName = 'MEShUp-android-release.apk';
  final String tag;
  final Version version;
  final bool prerelease;
  final String body;
  final Uri? apk;
  final String? digest;

  String get label => tag.replaceFirst(RegExp('^[vV]'), '');
  Uri get page => Uri.https('github.com', '/$repository/releases/tag/$tag');

  const CatalogRelease._(
    this.tag,
    this.version,
    this.prerelease,
    this.body,
    this.apk,
    this.digest,
  );

  static CatalogRelease? parse(Object? value) {
    if (value is! Map || value['draft'] == true) return null;
    final tag = value['tag_name'];
    if (tag is! String ||
        tag.length > 128 ||
        !RegExp(
          r'^[vV]?\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$',
        ).hasMatch(tag))
      return null;
    late Version version;
    try {
      version = Version.parse(tag.replaceFirst(RegExp('^[vV]'), ''));
    } on FormatException {
      return null;
    }
    final expected = Uri.https(
      'github.com',
      '/$repository/releases/download/$tag/$assetName',
    );
    final assets = value['assets'];
    String? checksum;
    Uri? apk;
    if (assets is List) {
      for (final item in assets) {
        if (item is! Map ||
            item['name'] != assetName ||
            item['state'] != 'uploaded' ||
            item['size'] is! int ||
            (item['size'] as int) <= 0 ||
            item['browser_download_url'] != expected.toString())
          continue;
        apk = expected;
        final digest = item['digest'];
        if (digest is String &&
            RegExp(r'^sha256:[a-fA-F0-9]{64}$').hasMatch(digest)) {
          checksum = digest.substring(7).toLowerCase();
        }
        break;
      }
    }
    return CatalogRelease._(
      tag,
      version,
      value['prerelease'] == true || version.isPreRelease,
      value['body'] is String ? (value['body'] as String).trim() : '',
      apk,
      checksum,
    );
  }

  /// Human changes, not a signature, hash, or generic installation boilerplate.
  /// If a historic release has a templated body, read its *tagged* changelog.
  String get inlineNotes {
    final lines = body.split('\n').map((s) => s.trimRight()).toList();
    while (lines.isNotEmpty &&
        (lines.first.trim().isEmpty || lines.first.startsWith('#'))) {
      lines.removeAt(0);
    }
    final cutoff = lines.indexWhere(
      (s) =>
          s.startsWith('Подписанный APK') ||
          s.startsWith('Контрольная сумма') ||
          s.startsWith('**SHA-256') ||
          s.startsWith('SHA-256:'),
    );
    return (cutoff < 0 ? lines : lines.take(cutoff)).join('\n').trim();
  }
}

class CatalogPage {
  final List<CatalogRelease> releases;
  final bool hasMore;
  const CatalogPage(this.releases, this.hasMore);
}

class CatalogError implements Exception {
  final String message;
  const CatalogError(this.message);
}

/// Each user action fetches at most one bounded page from a fixed endpoint.
/// "Next" is reconstructed locally; no external Link URL is followed.
class ReleaseCatalog {
  final http.Client? client;
  const ReleaseCatalog({this.client});

  Future<({String text, String? links})> _read(
    Uri uri,
    int limit,
    String accept,
  ) async {
    final local = client ?? http.Client();
    try {
      final req = http.Request('GET', uri)..followRedirects = false;
      req.headers.addAll({
        'Accept': accept,
        'User-Agent': 'MeshUp-Android-release-picker',
      });
      final res = await local.send(req).timeout(const Duration(seconds: 12));
      if (res.statusCode == 403 || res.statusCode == 429) {
        throw const CatalogError(
          'GitHub временно ограничил запросы. Попробуйте позже.',
        );
      }
      if (res.statusCode != 200) {
        throw CatalogError(
          'Не удалось получить данные с GitHub (HTTP ${res.statusCode}).',
        );
      }
      final bytes = <int>[];
      await for (final chunk in res.stream.timeout(
        const Duration(seconds: 12),
      )) {
        if (bytes.length + chunk.length > limit) {
          throw const CatalogError('Ответ GitHub слишком большой.');
        }
        bytes.addAll(chunk);
      }
      return (text: utf8.decode(bytes), links: res.headers['link']);
    } on CatalogError {
      rethrow;
    } catch (_) {
      throw const CatalogError(
        'Нет ответа от GitHub. Проверьте подключение и повторите.',
      );
    } finally {
      if (client == null) local.close();
    }
  }

  static const pageSize = 20;
  Future<CatalogPage> loadPage(int page, {required bool includeBeta}) async {
    if (page < 1) throw ArgumentError.value(page);
    final res = await _read(
      Uri.https(
        'api.github.com',
        '/repos/${CatalogRelease.repository}/releases',
        {'per_page': '$pageSize', 'page': '$page'},
      ),
      2 * 1024 * 1024,
      'application/vnd.github+json',
    );
    final Object? rows;
    try {
      rows = jsonDecode(res.text);
    } on FormatException {
      throw const CatalogError('Не удалось прочитать список релизов.');
    }
    if (rows is! List)
      throw const CatalogError('Неожиданный формат списка релизов.');
    final releases = rows
        .map(CatalogRelease.parse)
        .whereType<CatalogRelease>()
        .where((r) => includeBeta || !r.prerelease)
        .toList();
    return CatalogPage(
      releases,
      res.links?.contains('rel="next"') ?? (rows.length >= pageSize),
    );
  }

  Future<String> notes(CatalogRelease release) async {
    if (release.inlineNotes.isNotEmpty) return release.inlineNotes;
    final uri = Uri.https(
      'raw.githubusercontent.com',
      '/${CatalogRelease.repository}/${release.tag}/CHANGELOG.md',
    );
    final res = await _read(uri, 512 * 1024, 'text/plain');
    final lines = res.text.split('\n');
    final title = RegExp(
      r'^##\s+[vV]?' + RegExp.escape(release.label) + r'(?=\s|$)',
    );
    final index = lines.indexWhere((s) => title.hasMatch(s.trimRight()));
    if (index >= 0) {
      final section = lines
          .skip(index + 1)
          .takeWhile((s) => !s.startsWith('## '))
          .join('\n')
          .trim();
      if (section.isNotEmpty) return section;
    }
    return 'Автор не опубликовал отдельное описание изменений этой версии.';
  }
}

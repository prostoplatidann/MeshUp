part of '../olympiad_models.dart';

class DraftJsLink {
  final String label;
  final String url;

  const DraftJsLink({
    required this.label,
    required this.url,
  });
}

class DraftJsContent {
  final String plainText;
  final List<DraftJsLink> links;

  const DraftJsContent({
    required this.plainText,
    this.links = const [],
  });

  bool get isEmpty => plainText.trim().isEmpty && links.isEmpty;

  /// Parses MESH `additionalInfo.contestDescription` stored as serialized Draft.js JSON
  /// (`{ "blocks": [...], "entityMap": { "0": { "type": "LINK", "data": { "url": "..." } } } }`),
  /// gracefully falling back to plain text.
  static DraftJsContent parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'null') {
      return const DraftJsContent(plainText: '');
    }

    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map && decoded['blocks'] is List) {
          final blocks = decoded['blocks'] as List;
          final entityMap = decoded['entityMap'] is Map
              ? Map<String, dynamic>.from(
                  (decoded['entityMap'] as Map).map(
                    (k, v) => MapEntry(k.toString(), v),
                  ),
                )
              : const <String, dynamic>{};

          final lines = <String>[];
          final links = <DraftJsLink>[];
          final seenUrls = <String>{};
          var orderedCounter = 0;

          for (final item in blocks) {
            if (item is! Map) continue;
            final text = item['text']?.toString() ?? '';
            final type = item['type']?.toString() ?? 'unstyled';
            final ranges = item['entityRanges'] as List? ?? const [];

            // Draft.js offsets count Unicode scalar values (runes), not UTF-16 units.
            final runes = text.runes.toList();
            for (final r in ranges) {
              if (r is! Map) continue;
              final key = r['key']?.toString() ?? '';
              final entity = entityMap[key];
              if (entity is! Map) continue;
              final entType = entity['type']?.toString().toUpperCase() ?? '';
              if (entType != 'LINK') continue;
              final data = entity['data'];
              if (data is! Map) continue;
              final rawUrl = OlympiadParsing.cleanStr(
                data['url'] ?? data['href'] ?? data['link'],
              );
              final safeUrl = OlympiadParsing.sanitizeHttpUrl(
                rawUrl,
                allowBareDomain: true,
              );
              if (safeUrl.isEmpty || !seenUrls.add(safeUrl)) continue;

              final offset = (OlympiadParsing.tryInt(r['offset']) ?? 0)
                  .clamp(0, runes.length);
              final length = (OlympiadParsing.tryInt(r['length']) ?? 0)
                  .clamp(0, runes.length - offset);
              final slice = length > 0
                  ? String.fromCharCodes(runes.sublist(offset, offset + length))
                      .trim()
                  : '';
              links.add(
                DraftJsLink(
                  label: slice.isNotEmpty ? slice : _hostLabel(safeUrl),
                  url: safeUrl,
                ),
              );
            }

            for (final bare in OlympiadParsing.extractBareUrls(text)) {
              if (seenUrls.add(bare)) {
                links.add(DraftJsLink(label: _hostLabel(bare), url: bare));
              }
            }

            final cleanLine = text.trim();
            if (cleanLine.isEmpty) {
              orderedCounter = 0;
              if (lines.isNotEmpty && lines.last.isNotEmpty) {
                lines.add('');
              }
              continue;
            }

            if (type == 'unordered-list-item') {
              orderedCounter = 0;
              lines.add('• $cleanLine');
            } else if (type == 'ordered-list-item') {
              orderedCounter++;
              lines.add('$orderedCounter. $cleanLine');
            } else {
              orderedCounter = 0;
              lines.add(cleanLine);
            }
          }

          while (lines.isNotEmpty && lines.last.isEmpty) {
            lines.removeLast();
          }

          return DraftJsContent(
            plainText: lines.join('\n'),
            links: links,
          );
        }
      } catch (_) {
        // Fall through to plain text treatment below.
      }
    }

    // Plain-text fallback (strip simple HTML tags if any).
    final stripped = trimmed
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&laquo;', '«')
        .replaceAll('&raquo;', '»')
        .replaceAll('&mdash;', '—')
        .replaceAll('&amp;', '&')
        .trim();

    final seen = <String>{};
    final links = <DraftJsLink>[];
    for (final bare in OlympiadParsing.extractBareUrls(stripped)) {
      if (seen.add(bare)) {
        links.add(DraftJsLink(label: _hostLabel(bare), url: bare));
      }
    }
    return DraftJsContent(plainText: stripped, links: links);
  }

  static String _hostLabel(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    return uri.host.replaceFirst(RegExp(r'^www\.'), '');
  }
}

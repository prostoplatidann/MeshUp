import 'dart:convert';

import '../models/olympiad_models.dart';

/// Only accepts rows that display a score or an explicit award.
List<PortfolioOlympiadEvent> parseMeshWebResults(Object raw, Uri page) {
  Object? decoded = raw;
  for (var i = 0; i < 2 && decoded is String; i++) {
    try {
      decoded = jsonDecode(decoded);
    } on FormatException {
      return const [];
    }
  }
  if (decoded is! List) return const [];
  final stages = RegExp(
    r'(школьный|муниципальный|региональный|заключительный|городской|отборочный|пригласительный)\s+этап',
    caseSensitive: false,
  );
  final scores = RegExp(
    r'(?:баллы|результат|набранные баллы)\s*[:–—]?\s*(\d+(?:[.,]\d+)?)(?:\s*(?:/|из)\s*(\d+(?:[.,]\d+)?))?|'
    r'(\d+(?:[.,]\d+)?)(?:\s*(?:/|из)\s*(\d+(?:[.,]\d+)?))?\s*балл(?:а|ов)?',
    caseSensitive: false,
  );
  final awards = RegExp(r'диплом\s+(?:победителя|приз[её]ра)|похвальная грамота',
      caseSensitive: false);
  final dates = RegExp(r'(?<!\d)(\d{2})\.(\d{2})\.(20\d{2})(?!\d)');
  final results = <String, PortfolioOlympiadEvent>{};
  for (final row in decoded.take(500).whereType<Map>()) {
    final lines = (row['text'] is String ? row['text'] as String : '')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final explicitTitle = (row['title'] is String ? row['title'] as String : '').trim();
    final stageLines = lines.where(stages.hasMatch).toList();
    final title = stages.hasMatch(explicitTitle)
        ? explicitTitle
        : stageLines.length == 1
            ? stageLines.single
            : explicitTitle;
    if (title.isEmpty || title.length > 240) continue;
    final content = lines.join(' ');
    final stage = stages.firstMatch(title) ??
        (stageLines.length == 1 ? stages.firstMatch(stageLines.single) : null);
    final rawLink = row['url'];
    final parsed = rawLink is String ? Uri.tryParse(rawLink) : null;
    final link = parsed == null ? null : page.resolveUri(parsed);
    final resultLink = link != null &&
            link.scheme == 'https' &&
            link.origin == page.origin &&
            link.pathSegments.length >= 3 &&
            link.pathSegments.first == 'contests' &&
            link.pathSegments.last == 'result'
        ? link.replace(query: '', fragment: '')
        : null;
    if (stage == null && resultLink == null) continue;
    final scoreMatch = scores.firstMatch(content.replaceAll(dates, ' '));
    final award = awards.firstMatch(content)?.group(0) ?? '';
    if (scoreMatch == null && award.isEmpty) continue;
    double? number(int a, int b) => double.tryParse(
      (scoreMatch?.group(a) ?? scoreMatch?.group(b) ?? '').replaceAll(',', '.'),
    );
    final date = dates.firstMatch(content);
    final dateIso = date == null
        ? ''
        : '${date.group(3)}-${date.group(2)}-${date.group(1)}';
    final contestId = resultLink == null ? '' :
      resultLink.pathSegments[resultLink.pathSegments.length - 2];
    final key = contestId.isEmpty ? '${title.toLowerCase()}|$dateIso' : contestId;
    results[key] = PortfolioOlympiadEvent(
      id: 'mesh-web:$key',
      name: title,
      sourceName: 'Веб-версия МЭШ',
      contestId: contestId,
      startDate: dateIso,
      stageEvent: stage?.group(0) ?? '',
      score: number(1, 3),
      maxScore: number(2, 4),
      resultText: award,
      resultUrl: resultLink?.toString() ?? '',
    );
  }
  return results.values.toList();
}

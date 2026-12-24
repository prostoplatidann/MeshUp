import 'providers.dart';

/// Ranking only. Private preferences never become an argument to HTTP search.
/// The provider-supplied list is stable for ties and contains actual editions.
List<BookHit> rankBookRecommendations(List<BookHit> hits,
    {required Iterable<String> localText, required Set<String> alreadyOwned}) {
  Set<String> words(String s) =>
      RegExp(r'[а-яёa-z0-9]{3,}', caseSensitive: false)
          .allMatches(s.toLowerCase())
          .map((x) => x.group(0)!)
          .where((w) => !const {
                'the',
                'это',
                'для',
                'мой',
                'про',
                'что',
                'как',
                'есть',
                'книг',
                'book',
                'and'
              }.contains(w))
          .take(80)
          .toSet();
  final tastes = localText.take(12).expand(words).take(100).toSet();
  final rows = hits.indexed.toList();
  int score(BookHit h) =>
      words(h.author + ' ' + h.title + ' ' + h.summary)
              .intersection(tastes)
              .length *
          2 -
      (alreadyOwned.contains(h.key) ? 12 : 0);
  rows.sort((a, b) {
    final n = score(b.$2).compareTo(score(a.$2));
    return n == 0 ? a.$1.compareTo(b.$1) : n;
  });
  return [for (final p in rows) p.$2];
}

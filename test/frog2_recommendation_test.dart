import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/book_catalog/providers.dart';
import 'package:meshup_app/features/book_catalog/recommend.dart';

void main() {
  test(
      'Explicit device-only ranking reorders existing published hits: previously read author then sources, no fake suggestions or requests',
      () {
    BookHit h(String id, String book, String author) => BookHit(
        source: BookSource.wikisource,
        id: id,
        title: book,
        author: author,
        page: Uri.https('ru.wikisource.org', '/wiki/' + book));
    final hits = [
      h('1', 'Собрание', 'Второй Автор'),
      h('2', 'Добро и ветер', 'Любимый автор'),
      h('3', 'Иной рассказ', 'Новый автор')
    ];
    expect(
        rankBookRecommendations(hits,
            localText: const [], alreadyOwned: const {}).map((h) => h.id),
        ['1', '2', '3']);
    final ranked = rankBookRecommendations(hits,
        localText: ['Любимый', 'ветер'], alreadyOwned: {hits.first.key});
    expect(ranked.map((h) => h.id), ['2', '3', '1']);
    expect(ranked.toSet(), hits.toSet());
    expect(hits.map((h) => h.id), ['1', '2', '3']);
  });
}

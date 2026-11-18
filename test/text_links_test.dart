import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/utils/text_links.dart';

void main() {
  group('TextLinksParser', () {
    test('extracts URLs and trims trailing punctuation', () {
      final segs = TextLinksParser.parse(
        'Решить тест на https://uchebnik.mos.ru/test, а также см. www.uchi.ru!',
      );
      final links = segs.where((s) => s.isLink).map((s) => s.url).toList();
      expect(links, [
        'https://uchebnik.mos.ru/test',
        'https://www.uchi.ru',
      ]);
    });

    test('keeps balanced parentheses in Wikipedia links', () {
      final segs = TextLinksParser.parse(
        'Читать: https://ru.wikipedia.org/wiki/Атом_(физика).',
      );
      final links = segs.where((s) => s.isLink).map((s) => s.url).toList();
      expect(links, ['https://ru.wikipedia.org/wiki/Атом_(физика)']);
      expect(segs.last.text, '.');
    });
  });
}

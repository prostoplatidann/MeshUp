import 'dart:convert';
import 'dart:typed_data';
import 'package:html/parser.dart' as html;
import '../local_reader/reader_model.dart';
import 'online_source.dart';

/// Positive, deliberately small provenance allow-list. A generic Wikimedia
/// footer permits sharing its editors' work, not necessarily every underlying
/// author's work. Single-page original Russian prose/verse only.
class VerifiedRussianText {
  static const authors = <String, String>{
    'Александра Сергеевича Пушкина': 'Александр Пушкин',
    'Михаила Юрьевича Лермонтова': 'Михаил Лермонтов',
    'Николая Васильевича Гоголя': 'Николай Гоголь',
    'Ивана Сергеевича Тургенева': 'Иван Тургенев',
    'Льва Николаевича Толстого': 'Лев Толстой',
    'Антона Павловича Чехова': 'Антон Чехов',
    'Николая Семёновича Лескова': 'Николай Лесков',
    'Александра Николаевича Островского': 'Александр Островский',
    'Ивана Андреевича Крылова': 'Иван Крылов',
    'Фёдора Михайловича Достоевского': 'Фёдор Достоевский',
    'Александра Ивановича Куприна': 'Александр Куприн',
  };
  static ReaderBook parse(
      Uint8List bytes, int id, String expected, String key) {
    if (bytes.length > 2 * 1024 * 1024)
      throw const WikiFailure(
          'Страница слишком велика для безопасного импорта.');
    final root = jsonDecode(utf8.decode(bytes));
    final p = root is Map ? root['parse'] : null;
    if (p is! Map ||
        p['pageid'] != id ||
        p['title'] != expected ||
        p['revid'] is! int ||
        (p['revid'] as int) < 1 ||
        p['categories'] is! List ||
        p['text'] is! String)
      throw const WikiFailure('Издание или его редакция не подтверждены.');
    final revision = p['revid'] as int;
    final cats = (p['categories'] as List)
        .whereType<Map>()
        .map((c) => c['category'])
        .whereType<String>()
        .map((c) => c.replaceAll('_', ' '))
        .toList();
    final matches = authors.entries
        .where((a) => cats.any((c) =>
            c == 'Проза ' + a.key ||
            c == 'Поэзия ' + a.key ||
            c == 'Стихотворения ' + a.key ||
            c == 'Басни ' + a.key))
        .toList();
    final years = cats
        .map((c) => RegExp(r'^Литература ([0-9]{4}) года$').firstMatch(c))
        .whereType<RegExpMatch>()
        .map((m) => int.parse(m.group(1)!))
        .toSet();
    final unsafe = cats.any((c) => RegExp(
            r'перевод|незаверш[её]н|неокончен|нарушени[ея] авторск|сомнени|фрагмент|неполный текст|отрывк',
            caseSensitive: false)
        .hasMatch(c));
    if (matches.length != 1 ||
        years.length != 1 ||
        years.single > 1929 ||
        unsafe)
      throw const WikiFailure(
          'Не получилось подтвердить общественное достояние и полную старую редакцию. Открой страницу источника.');
    final dom = html.parseFragment(p['text'] as String);
    final main = dom.querySelector('.mw-parser-output');
    if (main == null || main.querySelectorAll('a.new').length > 5)
      throw const WikiFailure('Это указатель или неполный текст.');
    for (final el in main.querySelectorAll(
        '.ws-noexport,.noprint,.mw-editsection,.reference,.reflist,.license,.licensetpl,.thumb,.hatnote,.toc,.catlinks,table,nav,figure,script,style,footer,sup')) {
      el.remove();
    }
    if (main.querySelectorAll('a[href]').any((a) {
      final ref = a.attributes['href'] ?? '';
      return ref.contains(expected.replaceAll(' ', '_') + '/') ||
          RegExp(r'^(Глава|Часть) [IVX0-9]', caseSensitive: false)
              .hasMatch(a.text.trim());
    }))
      throw const WikiFailure(
          'Эта книга разделена на внешние тома или главы. Чтобы не выдать фрагмент за книгу, открой источник.');
    final paragraphs = <String>[];
    for (final e in main.querySelectorAll('p,.poem,h2,h3')) {
      var nested = false;
      for (var ancestor = e.parent;
          ancestor != null && ancestor != main;
          ancestor = ancestor.parent) {
        if (ancestor.localName == 'p' || ancestor.classes.contains('poem')) {
          nested = true;
          break;
        }
      }
      if (nested) continue;
      final value = e.text.replaceAll(RegExp(r'[ \t\u00a0]+'), ' ').trim();
      if (value.isNotEmpty) paragraphs.add(value);
    }
    final full = paragraphs.join('\n\n');
    if (paragraphs.length < 3 ||
        full.runes.length < 220 ||
        full.length > 600000)
      throw const WikiFailure(
          'Нет безопасно извлекаемого полного текста. Открой источник.');
    final parsed = parseReaderFile({
      'name': 'Викитека.txt',
      'bytes': Uint8List.fromList(utf8.encode(full))
    });
    return ReaderBook(expected, parsed.chapters,
        author: matches.single.value,
        catalogEditionId: key,
        provenance: 'Русская Викитека · оригинал ' +
            years.single.toString() +
            ' · редакция ' +
            revision.toString() +
            ' · https://ru.wikisource.org/w/index.php?oldid=' +
            revision.toString() +
            ' · авторское произведение в общественном достоянии; вклад редакторов: CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/ · текст извлечён из HTML без оформления.');
  }
}

import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/practice_grade.dart';
import 'package:meshup_app/core/models/olympiad_models.dart';
import 'package:meshup_app/features/olympiad_library/library_controller.dart';
import 'package:meshup_app/features/olympiad_library/library_models.dart';
import 'package:meshup_app/features/olympiad_library/catalogue_topics.dart';
import 'package:meshup_app/features/olympiad_library/publication_parser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('profile grade, explicit task grades and unknown are separate', () {
    expect(PracticeGrade.profile('11 «А»'), 11);
    expect(PracticeGrade.profile('5Б'), 5);
    expect(PracticeGrade.profile('Школа №11'), null);
    expect(
        PracticeGrade.explicitCaption('Задания для 9–11 классов'), [9, 10, 11]);
    expect(PracticeGrade.matches(11, []), false);
    expect(PracticeGrade.matches(-1, []), true);
    final rows = PublicationParser.parse(
            '<h3>11 класс</h3><a href="/one.pdf">Задание без метки</a><a href="/two.pdf">Задания · 7 класс</a>',
            Uri.https('example.org', '/archive'),
            PageKind.materials)
        .entries;
    expect(rows.first.grades, isEmpty);
    expect(rows.last.grades, [7]);
  });
  test(
      'portal trial links do not inherit the competition’s registration parallels',
      () {
    final d = OlympiadContestDetail.fromApiJson({
      'id': 'one',
      'participationInfo': {
        'parallelIds': ['11']
      },
      'additionalInfo': {
        'testContests': [
          {
            'url': 'https://example.org/a',
            'grades': [7, 8]
          },
          'https://example.org/b'
        ]
      }
    });
    expect(d.testContestUrls, hasLength(2));
    expect(d.trialGrades[d.testContestUrls.first], [7, 8]);
    expect(d.trialGrades[d.testContestUrls.last] ?? [], isEmpty);
    expect(
        OlympiadContestDetail.fromApiJson(d.toJson())
            .trialGrades[d.testContestUrls.first],
        [7, 8]);
  });
  test(
      'catalogue subjects, organizer fallback and per-pupil bookmarks work without subscriptions',
      () async {
    SharedPreferences.setMockInitialValues({});
    final data = jsonDecode(
        await rootBundle.loadString('assets/olympiads/organizers.json')) as Map;
    final entries = (data['entries'] as List).map(Organizer.parse).nonNulls;
    final gas = entries.firstWhere((e) => e.id.endsWith('-51'));
    expect(gas.sites.first.host, 'unecon.ru');
    expect(CatalogueTopics.subjects(gas), contains('химия'));
    expect(CatalogueTopics.groups(gas), contains('Физмат и технологии'));
    final refs = entries
        .expand((s) => s.references)
        .where((r) => r.practice && PracticeGrade.matches(11, r.grades));
    expect(refs, isNotEmpty);
    LibraryController lib(String owner) =>
        LibraryController(owner, asset: () async => jsonEncode(data));
    final a = lib('a');
    await a.init();
    await a.favorite(gas, true);
    expect(a.following, isEmpty);
    expect(a.cache, isEmpty);
    a.dispose();
    final b = lib('b');
    await b.init();
    expect(b.favorites, isEmpty);
    b.dispose();
    final restored = lib('a');
    await restored.init();
    expect(restored.favorites, {gas.id});
    expect(restored.following, isEmpty);
    restored.dispose();
  });
}

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/features/olympiad_library/library_screen.dart';
import 'package:meshup_app/features/olympiad_library/publication_tile.dart';
import 'package:meshup_app/ui/widgets/practice_grade_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/practice_grade.dart';
import 'package:meshup_app/core/models/olympiad_models.dart';
import 'package:meshup_app/features/olympiad_library/library_controller.dart';
import 'package:meshup_app/features/olympiad_library/library_models.dart';
import 'package:meshup_app/features/olympiad_library/catalogue_topics.dart';
import 'package:meshup_app/features/olympiad_library/publication_parser.dart';

// No native asset I/O in a widget test's fake clock. The real bundled
// catalogue is loaded and checked by the data test below.
class _Catalogue extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key != LibraryController.assetPath) return rootBundle.load(key);
    final raw = jsonEncode({
      'season': 'test',
      'entries': [
        {
          'id': 'organizer',
          'title': 'Олимпиада',
          'subjects': 'физика',
          'sites': ['https://example.org'],
          'references': [
            for (final n in [0, 7, 11])
              {
                'title': 'Задание $n',
                'url': 'https://example.org/$n.pdf',
                'kind': 'material',
                'practice': true,
                'grades': [if (n > 0) n]
              }
          ]
        }
      ]
    });
    return ByteData.sublistView(utf8.encode(raw));
  }
}

class _Family extends AppController {
  var pupil = ChildAccount.fromJson({'id': 1, 'class_name': '11А'});
  @override
  bool get isAuthenticated => true;
  @override
  StudentProfile get profile =>
      StudentProfile(profileId: 10, children: [pupil]);
  @override
  ChildAccount get activeChild => pupil;
  void switchPupil() {
    pupil = ChildAccount.fromJson({'id': 2, 'class_name': '7Б'});
    notifyListeners();
  }
}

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
  testWidgets(
      'practice starts at the active class and resets a manual filter when the pupil changes',
      (w) async {
    SharedPreferences.setMockInitialValues({});
    final family = _Family();
    await w.pumpWidget(MaterialApp(
        home: DefaultAssetBundle(
            bundle: _Catalogue(),
            child: Builder(
                builder: (c) => Scaffold(
                    body: TextButton(
                        onPressed: () => openOlympiadLibrary(c, family),
                        child: const Text('Открыть каталог')))))));
    await w.tap(find.text('Открыть каталог'));
    await w.pumpAndSettle();
    Future<void> openPractice() async {
      await w.ensureVisible(find.text('Практика'));
      await w.tap(find.text('Практика'));
      await w.pumpAndSettle();
    }

    await openPractice();
    PracticeGradePicker picker() =>
        w.widget<PracticeGradePicker>(find.byType(PracticeGradePicker));
    expect(picker().selected, 11);
    expect(
        w
            .widgetList<PublicationTile>(find.byType(PublicationTile))
            .map((r) => r.entry.grades),
        everyElement(contains(11)));
    expect(find.byType(PublicationTile), findsWidgets);
    picker().onChanged(-1);
    await w.pumpAndSettle();
    expect(picker().selected, -1);
    expect(find.byType(PublicationTile), findsOneWidget);
    expect(
        w
            .widgetList<PublicationTile>(find.byType(PublicationTile))
            .every((r) => r.entry.grades.isEmpty),
        true);
    family.switchPupil();
    await w.pumpAndSettle();
    await openPractice();
    expect(picker().selected, 7);
    await w.pumpWidget(const SizedBox());
    family.dispose();
  });
}

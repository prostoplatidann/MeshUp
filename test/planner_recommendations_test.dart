import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/olympiad_library/planner_recommendations.dart';
import 'package:meshup_app/features/olympiad_library/library_models.dart';

void main() {
  final a = Organizer('a', 'Тест', 'математика', [
    Uri.parse('https://math.example')
  ], [], references: [
    Publication('Тест', Uri.parse('https://math.example/file.pdf'),
        PublicationKind.material,
        practice: true, grades: [9])
  ]);
  const b = Organizer('b', 'Олимпиада', 'физика', [], []);
  test('class matches explicit practice grade only', () {
    final p = RecommendationPreferences();
    expect(rankOrganizers([a, b], p, grade: 9).single.source, a);
    expect(rankOrganizers([a, b], p, grade: 10), isEmpty);
  });
  test(
      'local preferences survive round trip and disabled signals contribute nothing',
      () {
    final p = RecommendationPreferences()
      ..university = 'math.example'
      ..direction = 'Физмат и технологии';
    p.interests.add('математика');
    final copy = RecommendationPreferences.decode(p.encode());
    final ranked = rankOrganizers([b, a], copy,
        history: {'математика'}, awards: {'математика'});
    expect(ranked.first.source, a);
    expect(ranked.first.reasons.length, 5);
    copy.enabled.clear();
    expect(
        rankOrganizers([a, b], copy,
            history: {'математика'}, awards: {'математика'}, grade: 9),
        isEmpty);
  });
}

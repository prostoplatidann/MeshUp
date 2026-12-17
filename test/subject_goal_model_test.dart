import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/utils/virtual_marks_math.dart';
import 'package:meshup_app/features/marks/goal_math.dart';

void main() {
  group('SubjectGoal', () {
    test('grade presets use explicit average thresholds', () {
      expect(
        const SubjectGoal(grade: 4, threshold: 3.5),
        SubjectGoal.forGrade(4),
      );
      expect(SubjectGoal.forGrade(4).threshold, 3.5);
      expect(SubjectGoal.forGrade(5).threshold, 4.5);
      expect(SubjectGoal.forGrade(3).threshold, 2.5);
      // Grades outside 3..5 fall back into range.
      expect(SubjectGoal.forGrade(1).grade, 3);
      expect(SubjectGoal.forGrade(9).grade, 5);
    });

    test('explicit threshold is editable and clamped on copyWith', () {
      final g = const SubjectGoal(grade: 4, threshold: 3.5).copyWith(
        threshold: 3.75,
      );
      expect(g.grade, 4);
      expect(g.threshold, 3.75);

      expect(g.copyWith(threshold: 9.0).threshold, 5.0);
      expect(g.copyWith(threshold: 1.0).threshold, 2.5);
      expect(g.copyWith(threshold: double.nan).threshold, 2.5);
    });

    test('json roundtrip and malformed input safety', () {
      const goal = SubjectGoal(grade: 4, threshold: 3.6);
      expect(SubjectGoal.fromJson(goal.toJson()), goal);
      expect(
        jsonDecode(jsonEncode(goal.toJson())),
        {'grade': 4, 'threshold': 3.6},
      );

      final bad = SubjectGoal.fromJson({
        'grade': 99,
        'threshold': 'not-a-number',
      });
      expect(bad.grade, 5);
      expect(bad.threshold, 4.5);

      final clamped = SubjectGoal.fromJson({'grade': 1, 'threshold': 7});
      expect(clamped.grade, 3);
      expect(clamped.threshold, 5.0);

      final comma = SubjectGoal.fromJson({
        'grade': '4',
        'threshold': '3,80',
      });
      expect(comma.grade, 4);
      expect(comma.threshold, 3.8);

      expect(SubjectGoal.fromJson(null), SubjectGoal.forGrade(5));
    });
  });

  group('AppSettings goals', () {
    test('defaults keep old general target behavior', () {
      const s = AppSettings();
      expect(s.overallGoal, const SubjectGoal(grade: 5, threshold: 4.5));
      expect(s.subjectGoals, isEmpty);
      expect(s.hasSubjectGoal('Алгебра'), isFalse);
      expect(s.goalForSubject('Алгебра'), s.overallGoal);
    });

    test('legacy JSON without new keys migrates targetGpa', () {
      final s = AppSettings.fromJson({'targetGpa': 3.8});
      expect(s.targetGpa, 3.8);
      expect(s.overallGoalGrade, 4);
      expect(s.overallGoal, const SubjectGoal(grade: 4, threshold: 3.8));
      expect(s.goalForSubject('Геометрия').threshold, 3.8);

      expect(AppSettings.fromJson({'targetGpa': 4.5}).overallGoalGrade, 5);
      expect(AppSettings.fromJson({'targetGpa': 3.0}).overallGoalGrade, 3);
    });

    test('subject goals are saved, normalized and removable', () {
      const base = AppSettings();
      final withGoal = base.withSubjectGoal(
        'Алгебра (1 гр.)',
        const SubjectGoal(grade: 4, threshold: 3.5),
      );
      expect(withGoal.hasSubjectGoal('алгебра'), isTrue);
      expect(withGoal.goalForSubject('Алгебра').threshold, 3.5);
      expect(withGoal.goalForSubject('Физика'), base.overallGoal);

      final restored = AppSettings.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(withGoal.toJson()))),
      );
      expect(restored.subjectGoals, withGoal.subjectGoals);
      expect(restored.goalForSubject('Алгебра').grade, 4);
      expect(restored.goalForSubject('Алгебра').threshold, 3.5);
      expect(restored.overallGoalGrade, 5);

      final cleared = restored.withoutSubjectGoal('алгебра');
      expect(cleared.hasSubjectGoal('Алгебра'), isFalse);
      expect(cleared.goalForSubject('Алгебра'), cleared.overallGoal);
    });

    test('general goal edits stay compatible with targetGpa slider', () {
      const s = AppSettings();
      final viaGrade = s.withOverallGoal(const SubjectGoal(grade: 4, threshold: 3.5));
      expect(viaGrade.overallGoalGrade, 4);
      expect(viaGrade.targetGpa, 3.5);

      final viaSlider = viaGrade.copyWith(targetGpa: 4.1);
      expect(viaSlider.overallGoalGrade, 4);
      expect(viaSlider.goalForSubject('История').threshold, 4.1);
    });

    test('invalid subject goals in JSON are ignored or sanitized', () {
      final s = AppSettings.fromJson({
        'overallGoalGrade': 42,
        'subjectGoals': {
          '  ': {'grade': 4, 'threshold': 3.5},
          'Физика': {'grade': 2, 'threshold': 99},
          'Химия': 'broken',
          'Биология': {'grade': 5, 'threshold': 4.7},
        },
      });
      expect(s.overallGoalGrade, 5);
      expect(s.subjectGoals.containsKey(''), isFalse);
      expect(s.subjectGoals.containsKey('химия'), isFalse);
      expect(s.goalForSubject('Физика'), const SubjectGoal(grade: 3, threshold: 5.0));
      expect(s.goalForSubject('Биология'), const SubjectGoal(grade: 5, threshold: 4.7));
    });

    test('resetInterfaceDefaults keeps user goals like attestation norms', () {
      final s = const AppSettings()
          .withOverallGoal(const SubjectGoal(grade: 4, threshold: 3.5))
          .withSubjectGoal('Алгебра', const SubjectGoal(grade: 5, threshold: 4.6))
          .copyWith(fontScale: 1.08);
      final reset = s.resetInterfaceDefaults();
      expect(reset.fontScale, 1.0);
      expect(reset.overallGoal, const SubjectGoal(grade: 4, threshold: 3.5));
      expect(reset.goalForSubject('Алгебра').threshold, 4.6);
    });
  });

  group('SubjectGoalMath', () {
    test('computes fives needed and progress with virtual marks', () {
      final stats = VirtualMarksMath.computeStats(
        [
          const MarkItem(rawValue: '4', numericValue: 4, weight: 1),
          const MarkItem(rawValue: '4', numericValue: 4, weight: 1),
        ],
        virtualMarks: const [VirtualMarkEntry(value: 3, weight: 1)],
      );
      // (4 + 4 + 3) / 3 = 3.67 -> goal 4 at 3.50 already reached.
      final reached = SubjectGoalMath.evaluate(stats, SubjectGoal.forGrade(4))!;
      expect(reached.reached, isTrue);
      expect(reached.fivesNeeded, 0);
      expect(reached.fraction, 1.0);

      const low = MarksStats(
        average: 3.33,
        totalWeightedSum: 10,
        totalWeight: 3,
        countedCount: 3,
      );
      final pending = SubjectGoalMath.evaluate(low, SubjectGoal.forGrade(4))!;
      expect(pending.reached, isFalse);
      expect(pending.fivesNeeded, 1); // (10 + 5) / 4 = 3.75 >= 3.50
      expect(pending.fraction, greaterThan(0));
      expect(pending.fraction, lessThan(1));

      final custom = SubjectGoalMath.evaluate(
        low,
        const SubjectGoal(grade: 4, threshold: 4.25),
      )!;
      expect(custom.goal.threshold, 4.25);
      expect(custom.reached, isFalse);
    });

    test('empty stats have no goal status', () {
      const empty = MarksStats(
        average: 0,
        totalWeightedSum: 0,
        totalWeight: 0,
        countedCount: 0,
      );
      expect(SubjectGoalMath.evaluate(empty, SubjectGoal.forGrade(4)), isNull);
    });

    test('goal labels show grade and explicit threshold', () {
      const goal = SubjectGoal(grade: 4, threshold: 3.5);
      expect(SubjectGoalMath.goalLabel(goal), 'Цель 4 · от 3.50');
      expect(SubjectGoalMath.goalLabel(goal, overall: true), 'Общая цель 4 · от 3.50');
      expect(SubjectGoalMath.goalLabel(const SubjectGoal(grade: 5, threshold: 4.25)), 'Цель 5 · от 4.25');
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/utils/virtual_marks_math.dart';

void main() {
  group('VirtualMarksMath (MESH integer weights 1..5)', () {
    test('availableWeights contains strictly integer weights 1..5 and never 1.5', () {
      expect(VirtualMarksMath.availableWeights, const [1, 2, 3, 4, 5]);
      expect(VirtualMarksMath.availableWeights.every((w) => w >= 1 && w <= 5), isTrue);
    });

    test('computes weighted GPA accurately with integer weights', () {
      const marks = [
        MarkItem(rawValue: '5', numericValue: 5, weight: 2),
        MarkItem(rawValue: '4', numericValue: 4, weight: 1),
        MarkItem(rawValue: '3', numericValue: 3, weight: 1),
      ];
      // (10 + 4 + 3) / 4 = 4.25
      final stats = VirtualMarksMath.computeStats(marks, weighted: true);
      expect(stats.average, 4.25);
      expect(stats.totalWeight, 4);
      expect(stats.countedCount, 3);
    });

    test('computes unweighted GPA when weights disabled', () {
      const marks = [
        MarkItem(rawValue: '5', numericValue: 5, weight: 3),
        MarkItem(rawValue: '4', numericValue: 4, weight: 1),
        MarkItem(rawValue: '3', numericValue: 3, weight: 1),
      ];
      final stats = VirtualMarksMath.computeStats(marks, weighted: false);
      expect(stats.average, 4.0);
      expect(stats.totalWeight, 3);
    });

    test('merges virtual marks with integer weight and ignores non-numeric/point marks', () {
      const marks = [
        MarkItem(rawValue: '4', numericValue: 4, weight: 2),
        MarkItem(rawValue: '•', isPoint: true, weight: 1),
        MarkItem(rawValue: 'ЗЧ', weight: 1),
      ];
      const virtuals = [
        VirtualMarkEntry(value: 5, weight: 2),
      ];
      // (8 + 10) / 4 = 4.50
      final stats = VirtualMarksMath.computeStats(marks, virtualMarks: virtuals);
      expect(stats.average, 4.5);
      expect(stats.totalWeight, 4);
      expect(stats.countedCount, 2);
    });

    test('calculates consecutive 5s needed to reach target GPA', () {
      const marks = [
        MarkItem(rawValue: '4', numericValue: 4, weight: 1),
        MarkItem(rawValue: '4', numericValue: 4, weight: 1),
      ];
      final current = VirtualMarksMath.computeStats(marks);
      expect(current.average, 4.0);
      // (8 + 5*2) / 4 = 4.50 -> 2 fives of weight 1
      expect(VirtualMarksMath.fivesNeededForTarget(current, 4.5), 2);
      // Or 1 five of weight 2 -> (8 + 10) / 4 = 4.50
      expect(
        VirtualMarksMath.fivesNeededForTarget(current, 4.5, weightPerFive: 2),
        1,
      );
      expect(VirtualMarksMath.fivesNeededForTarget(current, 4.0), 0);
      expect(VirtualMarksMath.fivesNeededForTarget(current, 5.0), isNull);
    });
  });
}

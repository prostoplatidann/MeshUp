import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/utils/virtual_marks_math.dart';

void main() {
  group('VirtualMarksMath', () {
    test('calculates weighted vs unweighted average accurately', () {
      const marks = [
        MarkItem(rawValue: '5', numericValue: 5, weight: 2.0),
        MarkItem(rawValue: '4', numericValue: 4, weight: 1.0),
        MarkItem(rawValue: 'З', numericValue: null, weight: 1.0),
      ];

      final weighted = VirtualMarksMath.computeStats(marks, weighted: true);
      final unweighted = VirtualMarksMath.computeStats(marks, weighted: false);

      expect(weighted.countedCount, 2);
      expect(weighted.average, 4.67);
      expect(unweighted.average, 4.50);
    });

    test('excludes unexpired point and includes expired point as 2', () {
      final marks = [
        const MarkItem(rawValue: '5', numericValue: 5, weight: 1.0),
        const MarkItem(
          rawValue: '•',
          numericValue: 0,
          isPoint: true,
          pointDate: '2099-01-01',
          weight: 1.0,
        ),
        const MarkItem(
          rawValue: '•',
          numericValue: null,
          isPoint: true,
          pointDate: '2020-01-01',
          weight: 1.0,
        ),
      ];

      final stats = VirtualMarksMath.computeStats(marks, weighted: true);
      expect(stats.countedCount, 2);
      expect(stats.average, 3.50);
    });

    test('computes fives needed for target average', () {
      const marks = [
        MarkItem(rawValue: '4', numericValue: 4, weight: 2.0),
        MarkItem(rawValue: '4', numericValue: 4, weight: 1.0),
      ];
      final current = VirtualMarksMath.computeStats(marks, weighted: true);
      expect(current.average, 4.0);
      expect(VirtualMarksMath.fivesNeededForTarget(current, 4.50), 3);
      expect(VirtualMarksMath.fivesNeededForTarget(current, 5.00), isNull);
    });
  });
}

import '../models/mesh_models.dart';

class VirtualMarkEntry {
  final int value; // 2..5
  final double weight; // 1.0, 1.5, 2.0

  const VirtualMarkEntry({required this.value, this.weight = 1.0});
}

class MarksStats {
  final double average;
  final double totalWeightedSum;
  final double totalWeight;
  final int countedCount;

  const MarksStats({
    required this.average,
    required this.totalWeightedSum,
    required this.totalWeight,
    required this.countedCount,
  });
}

class VirtualMarksMath {
  static double round2(double n) => (n * 100.0).round() / 100.0;

  static MarksStats computeStats(
    List<MarkItem> realMarks, {
    List<VirtualMarkEntry> virtualMarks = const [],
    bool weighted = true,
  }) {
    var sum = 0.0;
    var weightSum = 0.0;
    var count = 0;

    for (final m in realMarks) {
      final v = m.countableValue;
      if (v == null) continue;
      final w = weighted ? (m.weight > 0 ? m.weight : 1.0) : 1.0;
      sum += v * w;
      weightSum += w;
      count++;
    }

    for (final vm in virtualMarks) {
      final w = weighted ? (vm.weight > 0 ? vm.weight : 1.0) : 1.0;
      sum += vm.value * w;
      weightSum += w;
      count++;
    }

    final avg = weightSum > 0 ? round2(sum / weightSum) : 0.0;
    return MarksStats(
      average: avg,
      totalWeightedSum: sum,
      totalWeight: weightSum,
      countedCount: count,
    );
  }

  /// Calculates how many consecutive 5s (of default weight 1.0) are needed to reach [targetAvg].
  /// Returns 0 if already reached, or null if unreachable (e.g., target == 5.0 with non-5 marks).
  static int? fivesNeededForTarget(
    MarksStats current,
    double targetAvg, {
    double weightPerFive = 1.0,
    int maxSteps = 50,
  }) {
    if (current.countedCount == 0) return targetAvg <= 5.0 ? 1 : null;
    if (current.average >= targetAvg - 1e-9) return 0;
    if (targetAvg >= 5.0 && current.average < 5.0) return null;

    var sum = current.totalWeightedSum;
    var w = current.totalWeight;
    for (var k = 1; k <= maxSteps; k++) {
      sum += 5.0 * weightPerFive;
      w += weightPerFive;
      if (round2(sum / w) >= targetAvg - 1e-9) {
        return k;
      }
    }
    return null;
  }
}

import '../models/mesh_models.dart';

class VirtualMarkEntry {
  final int value; // 2..5
  final int weight; // Strictly integer 1..5 (matches MESH weight scale)

  const VirtualMarkEntry({required this.value, this.weight = 1});
}

class MarksStats {
  final double average;
  final double totalWeightedSum;
  final int totalWeight;
  final int countedCount;

  const MarksStats({
    required this.average,
    required this.totalWeightedSum,
    required this.totalWeight,
    required this.countedCount,
  });
}

class VirtualMarksMath {
  /// Valid integer mark weights in MESH (1.5 does not exist in MESH).
  static const List<int> availableWeights = [1, 2, 3, 4, 5];

  static double round2(double n) => ((n + 1e-9) * 100.0).round() / 100.0;

  static MarksStats computeStats(
    List<MarkItem> realMarks, {
    List<VirtualMarkEntry> virtualMarks = const [],
    bool weighted = true,
  }) {
    var sum = 0.0;
    var weightSum = 0;
    var count = 0;

    for (final m in realMarks) {
      final v = m.countableValue;
      if (v == null) continue;
      final w = weighted ? (m.weight > 0 ? m.weight : 1) : 1;
      sum += v * w;
      weightSum += w;
      count++;
    }

    for (final vm in virtualMarks) {
      final w = weighted ? (vm.weight > 0 ? vm.weight : 1) : 1;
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

  /// Calculates how many consecutive 5s (of integer [weightPerFive], default 1)
  /// are needed to reach [targetAvg].
  /// Returns 0 if already reached, or null if unreachable.
  static int? fivesNeededForTarget(
    MarksStats current,
    double targetAvg, {
    int weightPerFive = 1,
    int maxSteps = 60,
  }) {
    final stepW = weightPerFive > 0 ? weightPerFive : 1;
    if (current.countedCount == 0) return targetAvg <= 5.0 ? 1 : null;
    if (current.average >= targetAvg - 1e-9) return 0;
    if (targetAvg >= 5.0 && current.average < 5.0) return null;

    var sum = current.totalWeightedSum;
    var w = current.totalWeight;
    for (var k = 1; k <= maxSteps; k++) {
      sum += 5.0 * stepW;
      w += stepW;
      if (round2(sum / w) >= targetAvg - 1e-9) {
        return k;
      }
    }
    return null;
  }

  /// Normalized 0..1 progress towards [targetAvg] starting from floor 2.0.
  static double progressTowardsTarget(double currentAvg, double targetAvg) {
    if (currentAvg <= 0 || targetAvg <= 2.0) return 0.0;
    if (currentAvg >= targetAvg - 1e-9) return 1.0;
    final ratio = (currentAvg - 2.0) / (targetAvg - 2.0);
    return ratio.clamp(0.06, 0.96);
  }
}

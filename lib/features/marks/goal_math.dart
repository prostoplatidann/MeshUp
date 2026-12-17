import '../../core/models/app_settings.dart';
import '../../core/utils/virtual_marks_math.dart';

/// Calculated goal state for a subject (or the overall GPA) in a period.
class SubjectGoalStatus {
  final SubjectGoal goal;
  final double currentAvg;
  final bool reached;
  final int? fivesNeeded;
  final double fraction; // 0..1 progress towards the threshold

  const SubjectGoalStatus({
    required this.goal,
    required this.currentAvg,
    required this.reached,
    required this.fivesNeeded,
    required this.fraction,
  });
}

/// Pure goal calculations shared by subject cards, the overall card and details.
class SubjectGoalMath {
  /// Returns `null` when there are no counted marks to compare with the goal.
  static SubjectGoalStatus? evaluate(MarksStats stats, SubjectGoal goal) {
    if (stats.countedCount <= 0 || stats.average <= 0) return null;
    final fivesNeeded =
        VirtualMarksMath.fivesNeededForTarget(stats, goal.threshold);
    final reached = stats.average >= goal.threshold - 1e-9 || fivesNeeded == 0;
    return SubjectGoalStatus(
      goal: goal,
      currentAvg: stats.average,
      reached: reached,
      fivesNeeded: fivesNeeded,
      fraction:
          VirtualMarksMath.progressTowardsTarget(stats.average, goal.threshold),
    );
  }

  static String formatThreshold(double threshold) =>
      threshold.toStringAsFixed(2);

  /// «Цель 4 · от 3.50» for a subject or «Общая цель 5 · от 4.50».
  static String goalLabel(SubjectGoal goal, {bool overall = false}) {
    final prefix = overall ? 'Общая цель' : 'Цель';
    return '$prefix ${goal.grade} · от ${formatThreshold(goal.threshold)}';
  }
}

import 'package:flutter/material.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import 'goal_math.dart';

/// Goal label + progress bar + remaining fives caption for one subject/period.
///
/// The label is tappable (and shows a pencil) when [onEdit] is provided so the
/// subject-specific or general goal can be changed right from the card.
class SubjectGoalRow extends StatelessWidget {
  final SubjectGoalStatus status;
  final String label;
  final bool colorize;
  final VoidCallback? onEdit;

  const SubjectGoalRow({
    super.key,
    required this.status,
    required this.label,
    required this.colorize,
    this.onEdit,
  });

  String _caption() {
    if (status.reached) return 'Цель по баллу достигнута';
    final fives = status.fivesNeeded;
    if (fives != null && fives > 0) {
      return 'ещё ${MeshDateUtils.pluralFives(fives)} (×1) '
          'до ${SubjectGoalMath.formatThreshold(status.goal.threshold)}';
    }
    return 'цель ${SubjectGoalMath.formatThreshold(status.goal.threshold)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final barColor = colorize
        ? (status.reached ? MeshTheme.markFive : cs.primary)
        : cs.onSurfaceVariant;
    final labelStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color:
          status.reached && colorize ? MeshTheme.markFive : cs.onSurfaceVariant,
    );

    final labelChild = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            label,
            softWrap: true,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: labelStyle,
          ),
        ),
        if (onEdit != null) ...[
          const SizedBox(width: 4),
          Icon(
            Icons.edit_outlined,
            size: 13,
            color: cs.onSurfaceVariant.withValues(alpha: 0.8),
          ),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onEdit != null)
          Tooltip(
            message: 'Изменить цель',
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onEdit,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: labelChild,
              ),
            ),
          )
        else
          labelChild,
        const SizedBox(height: 5),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: status.fraction,
                  minHeight: 4,
                  backgroundColor: cs.surfaceContainerHigh,
                  color: barColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              flex: 3,
              child: Text(
                _caption(),
                softWrap: true,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight:
                      status.reached ? FontWeight.w600 : FontWeight.w500,
                  color: status.reached && colorize
                      ? MeshTheme.markFive
                      : cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

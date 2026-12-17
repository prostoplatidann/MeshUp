import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/theme/mesh_theme.dart';

class PostedFinalMarkBadge extends StatelessWidget {
  final String value;
  final String label;
  final bool colorize;

  const PostedFinalMarkBadge({
    super.key,
    required this.value,
    this.label = 'Итоговая',
    required this.colorize,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final parsed = int.tryParse(value.trim());
    Color checkColor = MeshTheme.markFive;
    if (colorize && parsed != null) {
      if (parsed == 3) checkColor = MeshTheme.markThree;
      if (parsed == 2) checkColor = MeshTheme.markTwo;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_rounded,
              size: 16,
              color: checkColor,
            ),
            const SizedBox(width: 5),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class AttestationBadgeRow extends StatelessWidget {
  final AttestationStatus status;
  final String displayMode;
  final VoidCallback onTap;

  const AttestationBadgeRow({
    super.key,
    required this.status,
    required this.displayMode,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Color tint = !status.hasMetMinimum
        ? MeshTheme.markThree
        : (!status.hasMetRecommended ? cs.primary : MeshTheme.markFive);
    final IconData icon = !status.hasMetMinimum
        ? Icons.hourglass_bottom_rounded
        : (!status.hasMetRecommended
            ? Icons.info_outline_rounded
            : Icons.check_circle_outline_rounded);

    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: tint),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                [
                  status.shortBadgeText(displayMode: displayMode),
                  if (status.workloadHint.isNotEmpty) status.workloadHint,
                ].join(' · '),
                softWrap: true,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: tint,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.tune_rounded,
              size: 12,
              color: tint.withValues(alpha: 0.8),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/virtual_marks_math.dart';

/// Rounded square mark tile modeled after the official «Дневник МЭШ» mobile app:
/// centered grade digit + bottom-right integer weight subscript + dot for points/corrections.
/// Respects [AppSettings.colorizeMarks] and [AppSettings.showUnitWeight].
class MarkTileBadge extends StatelessWidget {
  final MarkItem mark;
  final AppSettings settings;
  final VoidCallback? onTap;
  final double size;
  final Color? backdrop;

  const MarkTileBadge({
    super.key,
    required this.mark,
    required this.settings,
    this.onTap,
    this.size = 38,
    this.backdrop,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = MeshTheme.styleForRealMark(
      cs,
      mark,
      colorizeMarks: settings.colorizeMarks,
    );
    final custom = settings.colorizeMarks && !mark.isPoint
        ? settings.markFills[mark.numericValue.toString()]
        : null;
    final fill = custom == null
        ? Color.alphaBlend(style.background, cs.surface)
        : Color(custom);
    final luminance = fill.computeLuminance();
    final ink = luminance > 0.179 ? Colors.black : Colors.white;
    final base = style.foreground.computeLuminance();
    final contrast = base > luminance
        ? (base + .05) / (luminance + .05)
        : (luminance + .05) / (base + .05);
    final textColor =
        custom == null && contrast >= 4.5 ? style.foreground : ink;
    final outline = settings.markOutlineColor;
    final backdrop = this.backdrop;
    Color? separation;
    if (backdrop != null) {
      final surface = Color.alphaBlend(backdrop, cs.surface).computeLuminance();
      final lighter = surface > luminance ? surface : luminance;
      final darker = surface < luminance ? surface : luminance;
      if ((lighter + .05) / (darker + .05) < 3) {
        separation = surface > 0.179 ? Colors.black : Colors.white;
      }
    }
    final showWeight = settings.showWeightedGpa &&
        (mark.weight > 1 || settings.showUnitWeight);
    final radius = (size * 0.28).clamp(8.0, 14.0);

    final tile = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        border: settings.outlineMarks
            ? Border.all(
                color: outline == null ? separation ?? ink : Color(outline),
                width: mark.isExam ? 2.4 : 1.2,
              )
            : mark.isExam
                ? Border.all(
                    color: separation ?? (custom == null ? style.border : ink),
                    width: 1.4,
                  )
                : separation == null
                    ? null
                    : Border.all(color: separation),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(
            child: Padding(
              padding: EdgeInsets.only(
                right: showWeight ? 4 : 0,
                bottom: showWeight ? 2 : 0,
              ),
              child: Text(
                mark.displayText,
                style: TextStyle(
                  fontSize: size * 0.43,
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ),
          ),
          if (showWeight)
            Positioned(
              right: 3.5,
              bottom: 2.5,
              child: Text(
                '${mark.weight}',
                style: TextStyle(
                  fontSize: (size * 0.24).clamp(8.5, 11.0),
                  height: 1.0,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ),
          if (style.dotColor != null && mark.displayText != '•')
            Positioned(
              top: 3.5,
              right: 3.5,
              child: Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: custom == null ? style.dotColor : ink,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );

    if (onTap == null) return tile;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: tile,
      ),
    );
  }
}

/// Distinct virtual mark tile (purple accent, tap to delete) so virtual grades
/// always stand out from real grades even when real-mark highlighting is off.
class VirtualMarkTileBadge extends StatelessWidget {
  final VirtualMarkEntry entry;
  final bool showUnitWeight;
  final VoidCallback onRemove;
  final double size;

  const VirtualMarkTileBadge({
    super.key,
    required this.entry,
    this.showUnitWeight = false,
    required this.onRemove,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = cs.secondary;
    final showWeight = entry.weight > 1 || showUnitWeight;
    final radius = (size * 0.28).clamp(8.0, 14.0);

    return Tooltip(
      message: 'Виртуальная оценка (нажмите, чтобы убрать)',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onRemove,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: tint.withValues(alpha: 0.72),
                width: 1.3,
              ),
            ),
            child: Stack(
              children: [
                Center(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: showWeight ? 4 : 0,
                      bottom: showWeight ? 2 : 0,
                    ),
                    child: Text(
                      '${entry.value}',
                      style: TextStyle(
                        fontSize: size * 0.42,
                        height: 1.0,
                        fontWeight: FontWeight.w800,
                        color: tint,
                      ),
                    ),
                  ),
                ),
                if (showWeight)
                  Positioned(
                    right: 3.5,
                    bottom: 2.5,
                    child: Text(
                      '${entry.weight}',
                      style: TextStyle(
                        fontSize: (size * 0.24).clamp(8.5, 11.0),
                        height: 1.0,
                        fontWeight: FontWeight.w700,
                        color: tint,
                      ),
                    ),
                  ),
                Positioned(
                  top: 2,
                  right: 2,
                  child: Icon(
                    Icons.close_rounded,
                    size: 10,
                    color: tint.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Average score pill styled after official «Дневник МЭШ» (with optional trend indicator).
class AveragePillBadge extends StatelessWidget {
  final double average;
  final String? fallbackText;
  final String dynamicTrend;
  final bool colorizeAverages;
  final bool large;

  const AveragePillBadge({
    super.key,
    required this.average,
    this.fallbackText,
    this.dynamicTrend = '',
    required this.colorizeAverages,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasAvg = average > 0;
    final fg = MeshTheme.colorForAverage(
      cs,
      average,
      colorizeAverages: colorizeAverages,
    );
    final bg = hasAvg && colorizeAverages
        ? fg.withValues(alpha: 0.14)
        : cs.surfaceContainerHigh;

    final trendUp = dynamicTrend.toUpperCase() == 'UP';
    final trendDown = dynamicTrend.toUpperCase() == 'DOWN';
    final label = hasAvg ? average.toStringAsFixed(2) : (fallbackText ?? '—');

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 14 : 10,
        vertical: large ? 10 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(large ? 14 : 10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasAvg && !large && (trendUp || trendDown)) ...[
            Icon(
              trendUp
                  ? Icons.arrow_drop_up_rounded
                  : Icons.arrow_drop_down_rounded,
              size: 16,
              color: colorizeAverages
                  ? (trendUp ? MeshTheme.markFive : MeshTheme.markThree)
                  : cs.onSurfaceVariant,
            ),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: large ? 21 : 14.5,
              fontWeight: FontWeight.w800,
              color: hasAvg ? fg : cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

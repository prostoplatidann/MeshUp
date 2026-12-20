import 'package:flutter/material.dart';

import '../../core/models/app_settings.dart';
import '../../core/models/native_section.dart';
import '../../core/utils/date_utils.dart';
import '../studio/studio_block.dart';

/// Width is determined by the available line, not the title, values, or the
/// number of cells left on the last line. Allow long labels to grow in height.
class ClassRankTiles extends StatelessWidget {
  final List<SectionRecord> rows;
  final bool compact;
  const ClassRankTiles(this.rows, {super.key, this.compact = false});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          const gap = 8.0;
          final minWidth = MediaQuery.textScalerOf(context).scale(155);
          final cols = compact
              ? 1
              : ((box.maxWidth + gap) / (minWidth + gap)).floor().clamp(1, 3);
          final width = (box.maxWidth - (cols - 1) * gap) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final r in rows)
                SizedBox(width: width, child: _RankTile(r, compact)),
            ],
          );
        },
      );
}

class _RankTile extends StatelessWidget {
  final SectionRecord r;
  final bool compact;
  const _RankTile(this.r, this.compact);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        cs = theme.colorScheme,
        title = r.day.isEmpty
            ? r.title
            : '${r.title} · ${MeshDateUtils.formatDayMonthShort(r.day)}';
    final accent = cs.secondary;
    void open() => showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          backgroundColor: cs.surfaceContainerLow,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (c) {
            final ccs = Theme.of(c).colorScheme;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: ccs.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(
                            Icons.workspace_premium_rounded,
                            size: 21,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  height: 1.25,
                                ),
                              ),
                              if (r.value != null) ...[
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ccs.primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${r.value!.toInt()} место',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: ccs.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (final e
                        in r.facts.entries.where((e) => e.key != 'Место'))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color:
                                ccs.surfaceContainerHigh.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  e.key,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: ccs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  e.value,
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Закрыть'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
    return StudioBlock(
      id: 'rank-${InteractionStyle.elementKey(r.title)}',
      role: 'rank',
      label: r.title,
      open: open,
      builder: (bg) => Card(
        margin: EdgeInsets.zero,
        color: bg ?? cs.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.55)),
        ),
        child: InkWell(
          onTap: open,
          child: compact
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StudioText(
                              'title',
                              title,
                              style: theme.textTheme.titleSmall,
                            ),
                            if (r.facts['Средний балл'] case final mark?)
                              StudioText(
                                'fact-${InteractionStyle.elementKey('Средний балл')}',
                                'Средний балл ${mark.replaceAll('.', ',')}',
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      StudioText(
                        'place',
                        r.value == null ? '—' : '${r.value!.toInt()} место',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right_rounded, size: 20),
                    ],
                  ),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 124),
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Icon(
                                Icons.workspace_premium_rounded,
                                size: 16,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: StudioText(
                                'title',
                                title,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (r.value != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: StudioText(
                              'place',
                              '${r.value!.toInt()} место',
                              style: TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                                color: cs.primary,
                              ),
                            ),
                          ),
                        for (final e in r.facts.entries)
                          if (e.key != 'Место')
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: StudioText(
                                'fact-${InteractionStyle.elementKey(e.key)}',
                                '${e.key}: ${e.value}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.3,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class ClassRankSummary extends StatelessWidget {
  final SectionRecord record;
  const ClassRankSummary(this.record, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final delta = int.tryParse(record.facts['Изменение'] ?? '');
    final place = record.value;
    final marks = [
      ('Твой средний балл', record.facts['Мой средний балл'], cs.primary),
      ('Средний по классу', record.facts['Средний по классу'], cs.secondary),
    ];
    return StudioBlock(
      id: 'rank-${InteractionStyle.elementKey(record.title)}',
      role: 'rank',
      label: record.title,
      builder: (background) => Card(
        color: background ?? cs.surfaceContainerLow,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StudioText(
                'title',
                record.title,
                style: theme.textTheme.titleMedium,
              ),
              StudioText(
                'place',
                place == null
                    ? 'Место пока неизвестно'
                    : '${place.toInt()} место',
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: cs.primary,
                ),
              ),
              if (delta != null)
                StudioText(
                  'fact-${InteractionStyle.elementKey('Изменение')}',
                  delta == 0
                      ? 'Место не изменилось'
                      : delta > 0
                          ? 'На ${delta.abs()} поз. выше'
                          : 'На ${delta.abs()} поз. ниже',
                  style: theme.textTheme.bodyMedium,
                ),
              for (final (label, raw, color) in marks)
                if (double.tryParse(raw?.replaceAll(',', '.') ?? '')
                    case final score?
                    when score.isFinite && score >= 0 && score <= 5) ...[
                  const SizedBox(height: 12),
                  StudioText(
                    'fact-${InteractionStyle.elementKey(label == 'Твой средний балл' ? 'Мой средний балл' : label)}',
                    '$label · ${raw!.replaceAll('.', ',')} из 5',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: score / 5,
                      minHeight: 6,
                      color: color,
                      backgroundColor: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

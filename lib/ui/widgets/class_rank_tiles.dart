import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/native_section.dart';
import '../../core/utils/date_utils.dart';
import '../studio/studio_block.dart';

/// Width is determined by the available line, not the title, values, or the
/// number of cells left on the last line. Allow long labels to grow in height.
class ClassRankTiles extends StatelessWidget {
  final List<SectionRecord> rows;
  const ClassRankTiles(this.rows, {super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const gap = 8.0;
        final minWidth = MediaQuery.textScalerOf(context).scale(155);
        final cols =
            ((box.maxWidth + gap) / (minWidth + gap)).floor().clamp(1, 3);
        final width = (box.maxWidth - (cols - 1) * gap) / cols;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final r in rows) SizedBox(width: width, child: _RankTile(r))
        ]);
      });
}

class _RankTile extends StatelessWidget {
  final SectionRecord r;
  const _RankTile(this.r);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        title = r.day.isEmpty
            ? r.title
            : '${r.title} · ${MeshDateUtils.formatDayMonthShort(r.day)}';
    void open() => showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        builder: (c) => SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  title: Text(title),
                  subtitle: r.value == null
                      ? null
                      : Text('${r.value!.toInt()} место')),
              for (final e in r.facts.entries.where((e) => e.key != 'Место'))
                ListTile(title: Text(e.key), trailing: Text(e.value)),
              TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Закрыть'))
            ])));
    return StudioBlock(
        id: 'rank-${InteractionStyle.elementKey(r.title)}',
        role: 'rank',
        label: r.title,
        open: open,
        builder: (bg) => Card(
            margin: EdgeInsets.zero,
            color: bg,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: open,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 124),
                    child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              StudioText('title', title,
                                  style: theme.textTheme.titleMedium),
                              if (r.value != null)
                                StudioText('place', '${r.value!.toInt()} место',
                                    style: theme.textTheme.headlineSmall),
                              for (final e in r.facts.entries)
                                if (e.key != 'Место')
                                  StudioText(
                                      'fact-${InteractionStyle.elementKey(e.key)}',
                                      '${e.key}: ${e.value}')
                            ]))))));
  }
}

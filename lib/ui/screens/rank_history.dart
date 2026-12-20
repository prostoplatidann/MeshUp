part of 'native_sections.dart';

/// Real calendar days on X (including gaps), official rankPlace on Y; a
/// smaller rank is better, so 1 is at the top. Never plot a mark or a score.
class _RankHistory extends StatefulWidget {
  final List<SectionRecord> rows;
  final DateTime end;
  const _RankHistory(this.rows, this.end);
  @override
  State<_RankHistory> createState() => _RankHistoryState();
}

class _RankHistoryState extends State<_RankHistory> {
  int? selectedDay;

  @override
  void didUpdateWidget(covariant _RankHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.end != oldWidget.end) selectedDay = null;
  }

  @override
  Widget build(BuildContext context) {
    final end = widget.end;
    final last = DateTime.utc(end.year, end.month, end.day);
    final first = last.subtract(const Duration(days: 27));
    final points = <int, int>{};
    for (final r in widget.rows) {
      final d = DateTime.tryParse(r.day), v = r.value;
      if (d == null || v == null || !v.isFinite || v < 1 || v != v.round())
        continue;
      final x = DateTime.utc(d.year, d.month, d.day).difference(first).inDays;
      if (x >= 0 && x <= 27) points[x] = v.toInt();
    }
    final cs = Theme.of(context).colorScheme;
    if (points.isEmpty)
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
        ),
        child: Column(
          children: [
            Icon(
              Icons.show_chart_rounded,
              size: 30,
              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 8),
            const Text(
              'За эти четыре недели нет данных о месте в классе',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ],
        ),
      );
    final days = points.keys.toList()..sort();
    final activeDay =
        points.containsKey(selectedDay) ? selectedDay! : days.last;
    final maxPlace = points.values.fold(2, (int a, int b) => a > b ? a : b);
    String label(int day) => MeshDateUtils.formatDayMonthShort(
          MeshDateUtils.toIsoDate(first.add(Duration(days: day))),
        );
    final theme = Theme.of(context);
    final accent = cs.primary;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: cs.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.leaderboard_rounded,
                    size: 20,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Место в классе',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${label(activeDay)} · ${points[activeDay]} место',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                SizedBox(
                  height: 150,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '1',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        '$maxPlace',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    label:
                        'График мест за четыре недели. Первое место сверху. Значения перечислены ниже.',
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        void pick(double x) {
                          final ideal =
                              (x - 5) * 27 / (constraints.maxWidth - 10);
                          setState(
                            () => selectedDay = days.reduce(
                              (a, b) => (a - ideal).abs() <= (b - ideal).abs()
                                  ? a
                                  : b,
                            ),
                          );
                        }

                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (event) => pick(event.localPosition.dx),
                          child: CustomPaint(
                            size: const Size(double.infinity, 150),
                            painter: _RankLine(
                              [
                                for (final d in days)
                                  Offset(d.toDouble(), points[d]!.toDouble()),
                              ],
                              maxPlace,
                              accent,
                              cs.outlineVariant.withValues(alpha: 0.55),
                              accent.withValues(alpha: 0.10),
                              cs.surfaceContainerLow,
                              activeDay,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    label(0),
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  ),
                  Text(
                    label(27),
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)),
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 2),
              childrenPadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              iconColor: cs.onSurfaceVariant,
              collapsedIconColor: cs.onSurfaceVariant,
              title: const Text(
                'Значения по датам',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              children: [
                for (final (i, d) in days.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      border: i == days.length - 1
                          ? null
                          : Border(
                              bottom: BorderSide(
                                color: cs.outlineVariant.withValues(
                                  alpha: 0.35,
                                ),
                              ),
                            ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 13,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            label(d),
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(
                          '${points[d]} место',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RankLine extends CustomPainter {
  final List<Offset> samples;
  final int maxPlace, activeDay;
  final Color line, grid, fill, base;
  const _RankLine(
    this.samples,
    this.maxPlace,
    this.line,
    this.grid,
    this.fill,
    this.base,
    this.activeDay,
  );
  @override
  void paint(Canvas canvas, Size size) {
    const pad = 5.0;
    if (size.width <= 2 * pad || size.height <= 2 * pad) return;
    final w = size.width - 2 * pad, h = size.height - 2 * pad;
    final pens = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final t in [0.0, .5, 1.0]) {
      canvas.drawLine(
        Offset(pad, pad + t * h),
        Offset(pad + w, pad + t * h),
        pens,
      );
    }
    final pts = <Offset>[
      for (final p in samples)
        Offset(pad + p.dx / 27 * w, pad + (p.dy - 1) / (maxPlace - 1) * h),
    ];
    if (pts.length > 1) {
      final area = Path()..moveTo(pts.first.dx, size.height - pad);
      for (final p in pts) {
        area.lineTo(p.dx, p.dy);
      }
      area
        ..lineTo(pts.last.dx, size.height - pad)
        ..close();
      canvas.drawPath(area, Paint()..color = fill);
    }
    final ink = Paint()
      ..color = line
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    for (var i = 1; i < pts.length; i++) {
      canvas.drawLine(pts[i - 1], pts[i], ink);
    }
    final ring = Paint()..color = base;
    for (final (i, point) in pts.indexed) {
      final selected = samples[i].dx == activeDay;
      canvas.drawCircle(point, selected ? 7 : 5, ring);
      canvas.drawCircle(point, selected ? 5 : 3.4, ink);
    }
  }

  @override
  bool shouldRepaint(_RankLine old) =>
      activeDay != old.activeDay ||
      samples != old.samples ||
      line != old.line ||
      grid != old.grid ||
      fill != old.fill ||
      base != old.base ||
      maxPlace != old.maxPlace;
}

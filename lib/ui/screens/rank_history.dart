part of 'native_sections.dart';

/// Real calendar days on X (including gaps), official rankPlace on Y; a
/// smaller rank is better, so 1 is at the top. Never plot a mark or a score.
class _RankHistory extends StatelessWidget {
  final List<SectionRecord> rows;
  final DateTime end;
  const _RankHistory(this.rows, this.end);
  @override
  Widget build(BuildContext context) {
    final last = DateTime.utc(end.year, end.month, end.day);
    final first = last.subtract(const Duration(days: 27));
    final points = <int, int>{};
    for (final r in rows) {
      final d = DateTime.tryParse(r.day), v = r.value;
      if (d == null || v == null || !v.isFinite || v < 1 || v != v.round())
        continue;
      final x = DateTime.utc(d.year, d.month, d.day).difference(first).inDays;
      if (x >= 0 && x <= 27) points[x] = v.toInt();
    }
    if (points.isEmpty)
      return const ListTile(
          title: Text('За эти четыре недели нет данных о месте в классе'));
    final days = points.keys.toList()..sort();
    final maxPlace = points.values.fold(2, (int a, int b) => a > b ? a : b);
    String label(int day) => MeshDateUtils.formatDayMonthShort(
        MeshDateUtils.toIsoDate(first.add(Duration(days: day))));
    final theme = Theme.of(context), cs = theme.colorScheme;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Место в классе', style: theme.textTheme.titleMedium),
              Text('${label(days.last)}: ${points[days.last]} место'),
              const SizedBox(height: 14),
              Row(children: [
                SizedBox(
                    height: 150,
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [const Text('1'), Text('$maxPlace')])),
                const SizedBox(width: 8),
                Expanded(
                    child: Semantics(
                        label:
                            'График мест за четыре недели. Первое место сверху. Значения перечислены ниже.',
                        child: CustomPaint(
                            size: const Size(double.infinity, 150),
                            painter: _RankLine([
                              for (final d in days)
                                Offset(d.toDouble(), points[d]!.toDouble())
                            ], maxPlace, cs.primary, cs.outlineVariant))))
              ]),
              Padding(
                  padding: const EdgeInsets.only(left: 24),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [Text(label(0)), Text(label(27))])),
              ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Значения по датам'),
                  children: [
                    for (final d in days)
                      ListTile(
                          dense: true,
                          title: Text(label(d)),
                          trailing: Text('${points[d]} место'))
                  ]),
            ])));
  }
}

class _RankLine extends CustomPainter {
  final List<Offset> samples;
  final int maxPlace;
  final Color line, grid;
  const _RankLine(this.samples, this.maxPlace, this.line, this.grid);
  @override
  void paint(Canvas canvas, Size size) {
    const pad = 5.0;
    final w = size.width - 2 * pad, h = size.height - 2 * pad;
    final pens = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final t in [0.0, .5, 1.0]) {
      canvas.drawLine(
          Offset(pad, pad + t * h), Offset(pad + w, pad + t * h), pens);
    }
    final ink = Paint()
      ..color = line
      ..strokeWidth = 2.5
      ..isAntiAlias = true;
    Offset? prev;
    for (final p in samples) {
      final point =
          Offset(pad + p.dx / 27 * w, pad + (p.dy - 1) / (maxPlace - 1) * h);
      if (prev != null) canvas.drawLine(prev, point, ink);
      canvas.drawCircle(point, 3.5, ink);
      prev = point;
    }
  }

  @override
  bool shouldRepaint(_RankLine old) =>
      samples != old.samples ||
      line != old.line ||
      grid != old.grid ||
      maxPlace != old.maxPlace;
}

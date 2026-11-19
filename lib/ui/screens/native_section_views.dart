part of 'native_sections.dart';

class _Picker extends StatelessWidget {
  final String title, value;
  final List<String> options;
  final ValueChanged<String> changed;
  final bool allowAll;
  const _Picker(this.title, this.value, this.options, this.changed,
      {this.allowAll = true});
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
      tooltip: title,
      onSelected: changed,
      itemBuilder: (_) => [
            if (allowAll) const PopupMenuItem(value: '', child: Text('Все')),
            for (final v in options)
              CheckedPopupMenuItem(
                  value: v, checked: value == v, child: Text(v))
          ],
      child: Chip(
          avatar: const Icon(Icons.tune, size: 15),
          label: Text(value.isEmpty ? title : value)));
}

class _RecordCard extends StatelessWidget {
  final SectionRecord record;
  final IconData icon;
  final AppController ctrl;
  final VoidCallback? edit;
  const _RecordCard(this.record,
      {required this.icon, required this.ctrl, this.edit});
  @override
  Widget build(BuildContext context) {
    final r = record, cs = Theme.of(context).colorScheme;
    final meta = [
      r.group,
      r.kind == 'Диагностика' || r.kind == 'Государственный экзамен'
          ? MeshDateUtils.formatRuDate(r.day)
          : MeshDateUtils.formatDateRangeRu(r.day, r.until),
      r.kind
    ].where((s) => s.isNotEmpty).join(' · ');
    return Card(
        color: r.kind == 'Государственный экзамен' ? cs.primaryContainer : null,
        child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (meta.isNotEmpty)
                Text(meta,
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: cs.primary)),
              Text(r.title, style: Theme.of(context).textTheme.titleMedium),
              if (r.description.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: r.description.length > 280
                        ? ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text(r.description,
                                maxLines: 2, overflow: TextOverflow.ellipsis),
                            children: [SelectableText(r.description)])
                        : SelectableText(r.description)),
              for (final e in r.facts.entries)
                if (e.value.isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text('${e.key}: ${e.value}')),
              if (edit != null)
                TextButton.icon(
                    onPressed: edit,
                    icon: const Icon(Icons.edit_calendar),
                    label: const Text('Изменить событие')),
              for (final link in r.links.entries)
                if (SectionRecord.validLink(link.value))
                  TextButton.icon(
                      onPressed: () =>
                          MeshApiClient.isTrustedMeshUri(Uri.parse(link.value))
                              ? openMeshSectionUrl(context, ctrl,
                                  title: link.key, url: link.value)
                              : launchExternalUrl(context, link.value),
                      icon: const Icon(Icons.link, size: 16),
                      label: Text(link.key)),
            ])));
  }
}

class _FinalTable extends StatelessWidget {
  final List<SectionRecord> rows;
  const _FinalTable(this.rows);
  @override
  Widget build(BuildContext context) {
    final cols = {for (final r in rows) ...r.facts.keys}.toList()
      ..remove('Год');
    cols.add('Год');
    final marks =
        rows.map((r) => r.facts['Год'] ?? '').where((s) => s.isNotEmpty);
    final nums = marks
        .map(int.tryParse)
        .whereType<int>()
        .where((n) => n >= 2 && n <= 5)
        .toList();
    final stages =
        rows.map((r) => r.kind).where((s) => s.isNotEmpty).toSet().join(' · ');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (stages.isNotEmpty) Text(stages),
      Text(
          nums.isEmpty
              ? 'Годовые оценки ещё не выставлены'
              : 'Средний балл аттестата: ${(nums.reduce((a, b) => a + b) / nums.length).toStringAsFixed(2)}',
          style: Theme.of(context).textTheme.titleMedium),
      Wrap(spacing: 8, children: [
        for (final n in ['5', '4', '3', '2', 'зачёт'])
          Chip(
              label: Text(
                  '$n: ${marks.where((v) => n == 'зачёт' ? v.toLowerCase().replaceAll('ё', 'е').contains('зач') : v == n).length}'))
      ]),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(columnSpacing: 20, columns: [
            const DataColumn(label: Text('Предмет')),
            for (final c in cols) DataColumn(label: Text(c))
          ], rows: [
            for (final r in rows)
              DataRow(cells: [
                DataCell(ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 190),
                    child: Text(r.title))),
                for (final c in cols)
                  DataCell(Text((r.facts[c] ?? '').isEmpty ? '—' : r.facts[c]!))
              ])
          ])),
    ]);
  }
}

class _RankView extends StatelessWidget {
  final List<SectionRecord> rows;
  const _RankView(this.rows);
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (final r in rows)
        Card(
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          r.day.isNotEmpty
                              ? '${r.title} · ${MeshDateUtils.formatDayMonthShort(r.day)}'
                              : r.title,
                          style: Theme.of(context).textTheme.titleMedium),
                      if (r.value != null)
                        Text('${r.value!.toInt()} место',
                            style: Theme.of(context).textTheme.headlineSmall),
                      for (final e in r.facts.entries)
                        if (e.key != 'Место') Text('${e.key}: ${e.value}'),
                    ])))
    ]);
  }
}

class _YearView extends StatelessWidget {
  final List<SectionRecord> rows;
  const _YearView(this.rows);
  @override
  Widget build(BuildContext context) {
    final y = rows.firstWhere((r) => r.kind == 'Год');
    final start = DateTime.tryParse(y.day), end = DateTime.tryParse(y.until);
    if (start == null || end == null)
      return const Text('Границы учебного года не опубликованы');
    final cs = Theme.of(context).colorScheme,
        today = MeshDateUtils.dateOnly(DateTime.now()),
        iso = MeshDateUtils.toIsoDate(today);
    bool covers(SectionRecord r, String d) =>
        r.day.isNotEmpty &&
        r.day.compareTo(d) <= 0 &&
        (r.until.isEmpty ? r.day : r.until).compareTo(d) >= 0;
    final current = rows
        .where((r) => r.kind == 'Учебный период' && covers(r, iso))
        .firstOrNull;
    final vacations = rows
        .where((r) => r.kind == 'Каникулы' && r.day.compareTo(iso) > 0)
        .map((r) => r.day)
        .toList()
      ..sort();
    Widget progress(String title, DateTime a, DateTime b) {
      final v =
          ((today.difference(a).inDays + 1) / (b.difference(a).inDays + 1))
              .clamp(0.0, 1.0);
      return ListTile(
          title: Text('$title · ${(v * 100).round()} %'),
          subtitle: LinearProgressIndicator(value: v));
    }

    final colors = {
      'Каникулы': cs.tertiaryContainer,
      'Праздник': cs.secondaryContainer,
      'Аттестация': cs.errorContainer,
      'Учебный день': cs.primaryContainer
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      progress('Учебный год', start, end),
      if (current != null &&
          DateTime.tryParse(current.day) != null &&
          DateTime.tryParse(current.until) != null)
        progress(current.title, DateTime.parse(current.day),
            DateTime.parse(current.until)),
      if (vacations.isNotEmpty)
        Text(
            'До каникул: ${MeshDateUtils.pluralDays(DateTime.parse(vacations.first).difference(today).inDays)}'),
      Wrap(spacing: 8, children: [
        for (final e in colors.entries)
          Chip(backgroundColor: e.value, label: Text(e.key))
      ]),
      LayoutBuilder(builder: (context, c) {
        final columns = c.maxWidth >= 600
            ? 3
            : c.maxWidth >= 300
                ? 2
                : 1;
        final w = (c.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (var n = 0; n < 12; n++)
            SizedBox(
                width: w,
                child: Builder(builder: (_) {
                  final m = DateTime(start.year, start.month + n),
                      count = DateTime(m.year, m.month + 1, 0).day;
                  return Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Column(children: [
                            Text('${MeshDateUtils.monthName(m)} ${m.year}',
                                style: Theme.of(context).textTheme.labelLarge),
                            GridView.count(
                                crossAxisCount: 7,
                                physics: const NeverScrollableScrollPhysics(),
                                shrinkWrap: true,
                                children: [
                                  for (final d in const [
                                    'П',
                                    'В',
                                    'С',
                                    'Ч',
                                    'П',
                                    'С',
                                    'В'
                                  ])
                                    Center(
                                        child: Text(d,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall)),
                                  for (var j = 1; j < m.weekday; j++)
                                    const SizedBox.shrink(),
                                  for (var day = 1; day <= count; day++)
                                    Builder(builder: (_) {
                                      final dt = DateTime(m.year, m.month, day),
                                          key = MeshDateUtils.toIsoDate(dt);
                                      final entries = rows
                                          .where((r) =>
                                              r.kind != 'Год' && covers(r, key))
                                          .toList();
                                      final period = entries.any(
                                          (r) => r.kind == 'Учебный период');
                                      final kind = entries
                                              .any((r) => r.kind == 'Праздник')
                                          ? 'Праздник'
                                          : entries.any(
                                                  (r) => r.kind == 'Каникулы')
                                              ? 'Каникулы'
                                              : entries.any((r) =>
                                                      r.kind == 'Аттестация' ||
                                                      r.kind.isEmpty)
                                                  ? 'Аттестация'
                                                  : entries.any((r) =>
                                                              r.kind ==
                                                              'Перенос') ||
                                                          period &&
                                                              dt.weekday <= 5
                                                      ? 'Учебный день'
                                                      : '';
                                      return Tooltip(
                                          message:
                                              '${MeshDateUtils.formatRuDate(key)} · ${entries.map((r) => r.title).join(', ')}',
                                          child: Container(
                                              margin: const EdgeInsets.all(1),
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                  color: colors[kind],
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                  border: key == iso
                                                      ? Border.all(
                                                          color: cs.primary)
                                                      : null),
                                              child: Text('$day',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall)));
                                    })
                                ])
                          ])));
                }))
        ]);
      }),
    ]);
  }
}

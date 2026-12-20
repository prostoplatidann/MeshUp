part of 'native_sections.dart';

class _Picker extends StatelessWidget {
  final String title, value;
  final List<String> options;
  final ValueChanged<String> changed;
  final bool allowAll;
  const _Picker(this.title, this.value, this.options, this.changed,
      {this.allowAll = true});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = value.isNotEmpty;
    return PopupMenuButton<String>(
        tooltip: title,
        onSelected: changed,
        itemBuilder: (_) => [
              if (allowAll) const PopupMenuItem(value: '', child: Text('Все')),
              for (final v in options)
                CheckedPopupMenuItem(
                    value: v, checked: value == v, child: Text(v))
            ],
        child: Container(
            padding: const EdgeInsets.fromLTRB(11, 7, 8, 7),
            decoration: BoxDecoration(
                color: active
                    ? cs.primary.withValues(alpha: 0.14)
                    : cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: active
                        ? cs.primary.withValues(alpha: 0.45)
                        : cs.outlineVariant.withValues(alpha: 0.7))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.tune_rounded,
                  size: 14, color: active ? cs.primary : cs.onSurfaceVariant),
              const SizedBox(width: 6),
              ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 190),
                  child: Text(value.isEmpty ? title : value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active ? cs.primary : cs.onSurface))),
              const SizedBox(width: 3),
              Icon(Icons.expand_more_rounded,
                  size: 16, color: active ? cs.primary : cs.onSurfaceVariant),
            ])));
  }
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
    final r = record;
    final key = InteractionStyle.elementKey(
        '${r.reference}|${r.title}|${r.group}|${r.year}|${r.day}|${r.kind}');
    return StudioBlock(
      id: 'record-$key',
      role: 'record',
      day: r.day,
      label: r.title,
      builder: (color) => _card(context, color),
    );
  }

  Widget _card(BuildContext context, Color? color) {
    final r = record, cs = StudioBlock.palette(context, color);
    final meta = [
      r.group,
      r.kind == 'Диагностика' || r.kind == 'Государственный экзамен'
          ? MeshDateUtils.formatRuDate(r.day)
          : MeshDateUtils.formatDateRangeRu(r.day, r.until),
      r.kind
    ].where((s) => s.isNotEmpty).join(' · ');
    final exam = r.kind == 'Государственный экзамен';
    final personal = r.kind == 'Личное событие';
    final accent = exam
        ? cs.secondary
        : personal
            ? cs.tertiary
            : cs.primary;
    final base = cs.surfaceContainerLow;
    final facts =
        r.facts.entries.where((e) => e.value.isNotEmpty).toList(growable: false);
    final links = r.links.entries
        .where((l) => SectionRecord.validLink(l.value))
        .toList(growable: false);
    return Card(
        margin: const EdgeInsets.only(bottom: 10),
        color: color ?? (exam || personal
            ? Color.alphaBlend(accent.withValues(alpha: 0.09), base)
            : base),
        clipBehavior: Clip.antiAlias,
        child: Container(
            decoration: exam || personal
                ? BoxDecoration(
                    border: Border(
                        left: BorderSide(
                            color: accent.withValues(alpha: 0.75), width: 3)))
                : null,
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (meta.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: StudioText('metadata', meta,
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.3,
                                color: accent))),
                  StudioText('title', r.title,
                      style: const TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.25)),
                  if (r.description.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: r.description.length > 280
                            ? ExpansionTile(
                                tilePadding: EdgeInsets.zero,
                                childrenPadding: const EdgeInsets.only(top: 4),
                                shape: const Border(),
                                collapsedShape: const Border(),
                                iconColor: cs.onSurfaceVariant,
                                collapsedIconColor: cs.onSurfaceVariant,
                                title: Text(r.description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 13,
                                        height: 1.35,
                                        color: cs.onSurfaceVariant)),
                                children: [
                                  Align(
                                      alignment: Alignment.centerLeft,
                                      child: SelectableText(r.description,
                                          style: const TextStyle(
                                              fontSize: 13, height: 1.4)))
                                ])
                            : SelectableText(r.description,
                                style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: cs.onSurfaceVariant))),
                  if (facts.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final e in facts)
                                Padding(
                                    padding: const EdgeInsets.only(bottom: 5),
                                    child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 6),
                                              child: Container(
                                                  width: 4,
                                                  height: 4,
                                                  decoration: BoxDecoration(
                                                      color: accent
                                                          .withValues(
                                                              alpha: 0.75),
                                                      shape:
                                                          BoxShape.circle))),
                                          const SizedBox(width: 8),
                                          Expanded(
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                StudioText(
                                                    'fact-${InteractionStyle.elementKey(e.key)}',
                                                    e.key,
                                                    style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        letterSpacing: 0.5,
                                                        color:
                                                            cs.onSurfaceVariant)),
                                                const SizedBox(height: 1),
                                                Text(e.value,
                                                    style: const TextStyle(
                                                        fontSize: 13,
                                                        height: 1.3)),
                                              ]))
                                        ]))
                            ])),
                  if (edit != null || links.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(spacing: 8, runSpacing: 6, children: [
                          if (edit != null)
                            _SoftAction(
                                icon: Icons.edit_calendar_rounded,
                                label: 'Изменить событие',
                                color: cs.tertiary,
                                onTap: edit!),
                          for (final link in links)
                            _SoftAction(
                                icon: Icons.link_rounded,
                                label: link.key,
                                color: cs.primary,
                                onTap: () => MeshApiClient.isTrustedMeshUri(
                                        Uri.parse(link.value))
                                    ? openMeshSectionUrl(context, ctrl,
                                        title: link.key, url: link.value)
                                    : launchExternalUrl(context, link.value)),
                        ])),
                ])));
  }
}

class _SoftAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _SoftAction(
      {required this.icon, required this.label, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: onTap,
          child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 6),
                Flexible(
                    child: Text(label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: color))),
              ]))));
}

class _FinalTable extends StatelessWidget {
  final List<SectionRecord> rows;
  const _FinalTable(this.rows);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cols = {for (final r in rows) ...r.facts.keys}.toList()
      ..remove('Год');
    if (rows.any((r) => r.facts.containsKey('Год'))) cols.add('Год');
    final marks = rows
        .map((r) => r.facts['Год'] ?? '')
        .where((s) => s.isNotEmpty);
    final nums = marks
        .map(int.tryParse)
        .whereType<int>()
        .where((n) => n >= 1 && n <= 5)
        .toList();
    final stages = rows
        .map((r) => r.kind)
        .where((s) => s.isNotEmpty)
        .toSet()
        .join(' · ');
    final avg = nums.isEmpty
        ? null
        : nums.reduce((a, b) => a + b) / nums.length;
    final counts = <String, int>{
      for (final n in ['5', '4', '3', '2', '1'])
        n: nums.where((mark) => mark.toString() == n).length,
    };
    final maxCount = counts.values.fold(1, (a, b) => a > b ? a : b);
    Color tone(String n) => switch (n) {
      '5' => MeshTheme.markFive,
      '4' => cs.primary,
      '3' => MeshTheme.markThree,
      '1' || '2' => MeshTheme.markTwo,
      _ => cs.secondary,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.secondary.withValues(alpha: 0.20),
                cs.surfaceContainerLow,
              ],
            ),
            border: Border.all(color: cs.secondary.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stages.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    stages,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (avg != null) ...[
                    Text(
                      avg.toStringAsFixed(2),
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          'Средний балл по годовым оценкам',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.3,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ] else
                    const Expanded(
                      child: Text(
                        'Нет числовых годовых оценок',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              if (nums.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Распределение годовых оценок',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                for (final entry in counts.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Semantics(
                      label: 'Оценка ${entry.key}, предметов: ${entry.value}',
                      excludeSemantics: true,
                      child: Row(
                        children: [
                          Text(entry.key),
                          const SizedBox(width: 12),
                          Expanded(
                            child: LinearProgressIndicator(
                              value: entry.value / maxCount,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(4),
                              color: tone(entry.key),
                              backgroundColor: cs.surfaceContainerHighest,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text('${entry.value}'),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  color: cs.surfaceContainerHigh.withValues(alpha: 0.7),
                  child: Row(
                    children: [
                      _FinalCell(
                        width: 176,
                        header: true,
                        text: 'Предмет',
                        color: cs.onSurfaceVariant,
                      ),
                      for (final c in cols)
                        _FinalCell(
                          width: 82,
                          header: true,
                          text: c,
                          color: cs.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
                for (final (i, r) in rows.indexed)
                  Container(
                    color: i.isOdd
                        ? cs.surfaceContainerHigh.withValues(alpha: 0.28)
                        : null,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _FinalCell(
                          width: 176,
                          text: r.title,
                          bold: true,
                          color: cs.onSurface,
                        ),
                        for (final c in cols)
                          _FinalCell(
                            width: 82,
                            text: (r.facts[c] ?? '').isEmpty
                                ? '—'
                                : r.facts[c]!,
                            color: (r.facts[c] ?? '').isEmpty
                                ? cs.onSurfaceVariant
                                : cs.onSurface,
                            bold: c == 'Год',
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FinalCell extends StatelessWidget {
  final double width;
  final String text;
  final bool header, bold;
  final Color color;
  const _FinalCell(
      {required this.width,
      required this.text,
      required this.color,
      this.header = false,
      this.bold = false});
  @override
  Widget build(BuildContext context) => Container(
      width: width,
      padding: EdgeInsets.symmetric(
          horizontal: 10, vertical: header ? 9 : 10),
      child: Text(text,
          style: TextStyle(
              fontSize: header ? 10.5 : 13,
              fontWeight:
                  header || bold ? FontWeight.w700 : FontWeight.w500,
              letterSpacing: header ? 0.5 : 0,
              height: 1.25,
              color: color)));
}

class _YearView extends StatelessWidget {
  final List<SectionRecord> rows;
  const _YearView(this.rows);
  @override
  Widget build(BuildContext context) {
    final y = rows.firstWhere((r) => r.kind == 'Год');
    final start = DateTime.tryParse(y.day), end = DateTime.tryParse(y.until);
    if (start == null || end == null)
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('Границы учебного года не опубликованы',
              style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)));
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

    final tones = <String, Color>{
      'Каникулы': cs.tertiary,
      'Праздник': cs.secondary,
      'Аттестация': cs.error,
      'Учебный день': cs.primary,
      'Перенос': MeshTheme.markThree,
    };

    Widget progress(String title, DateTime a, DateTime b, Color tone) {
      final v =
          ((today.difference(a).inDays + 1) / (b.difference(a).inDays + 1))
              .clamp(0.0, 1.0);
      final pct = (v * 100).round();
      return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.6))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text('$title · $pct %',
                      style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          height: 1.25))),
              Icon(Icons.timelapse_rounded, size: 17, color: tone),
            ]),
            const SizedBox(height: 9),
            ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: Container(
                    height: 7,
                    color: cs.surfaceContainerHigh,
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                        widthFactor: v <= 0 ? 0.015 : v,
                        child: Container(
                            decoration: BoxDecoration(
                                color: tone,
                                borderRadius:
                                    BorderRadius.circular(999)))))),
          ]));
    }

    final futureVac = vacations.isEmpty
        ? null
        : DateTime.tryParse(vacations.first);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      progress('Учебный год', start, end, cs.secondary),
      if (current != null &&
          DateTime.tryParse(current.day) != null &&
          DateTime.tryParse(current.until) != null)
        progress(current.title, DateTime.parse(current.day),
            DateTime.parse(current.until), cs.primary),
      if (futureVac != null)
        Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(
                color: cs.tertiary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: cs.tertiary.withValues(alpha: 0.35))),
            child: Row(children: [
              Icon(Icons.beach_access_rounded, size: 18, color: cs.tertiary),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(
                      'До каникул: ${MeshDateUtils.pluralDays(futureVac.difference(today).inDays)}',
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 1.3))),
            ])),
      Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(spacing: 8, runSpacing: 6, children: [
            for (final e in tones.entries)
              Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                      color: cs.surfaceContainerLow.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.5))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            color: e.value, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text(e.key,
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w600)),
                  ]))
          ])),
      LayoutBuilder(builder: (context, c) {
        final columns = c.maxWidth >= 600
            ? 3
            : c.maxWidth >= 300
                ? 2
                : 1;
        final w = (c.maxWidth - 8 * (columns - 1)) / columns;
        final offset = (today.year - start.year) * 12 + today.month - start.month;
        final first = offset > 0 && offset < 12 && !today.isAfter(end) ? offset : 0;
        Widget months(int from, int until) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (var n = from; n < until; n++)
            SizedBox(
                width: w,
                child: Builder(builder: (_) {
                  final m = DateTime(start.year, start.month + n),
                      count = DateTime(m.year, m.month + 1, 0).day;
                  return Container(
                      decoration: BoxDecoration(
                          color: cs.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.55))),
                      padding: const EdgeInsets.fromLTRB(7, 9, 7, 7),
                      child: Column(children: [
                        Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                                '${MeshDateUtils.monthName(m)} ${m.year}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700))),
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
                                        style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: cs.onSurfaceVariant))),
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
                                  final period =
                                      entries.any((r) => r.kind == 'Учебный период');
                                  final kind = entries.any((r) => r.kind == 'Праздник')
                                      ? 'Праздник'
                                      : entries.any((r) => r.kind == 'Каникулы')
                                          ? 'Каникулы'
                                          : entries.any((r) =>
                                                  r.kind == 'Аттестация' ||
                                                  r.kind.isEmpty)
                                              ? 'Аттестация'
                                              : entries.any(
                                                          (r) => r.kind == 'Перенос') ||
                                                      period && dt.weekday <= 5
                                                  ? 'Учебный день'
                                                  : '';
                                  final tone = tones[kind];
                                  final isToday = key == iso;
                                  return Tooltip(
                                      message:
                                          '${MeshDateUtils.formatRuDate(key)} · ${entries.map((r) => r.title).join(', ')}',
                                      child: Container(
                                          margin: const EdgeInsets.all(1.5),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              color: tone == null
                                                  ? Colors.transparent
                                                  : tone.withValues(
                                                      alpha: isToday ? 0.34 : 0.20),
                                              borderRadius:
                                                  BorderRadius.circular(7),
                                              border: Border.all(
                                                  color: isToday
                                                      ? cs.primary
                                                      : tone == null
                                                          ? Colors.transparent
                                                          : tone.withValues(
                                                              alpha: 0.38),
                                                  width: isToday ? 1.6 : 1)),
                                          child: Text('$day',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: isToday
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                  color: cs.onSurface))));
                                })
                            ])
                      ]));
                }))
        ]);
        if (first == 0) return months(0, 12);
        return Column(children: [
          months(first, 12),
          ExpansionTile(
            title: const Text('Прошедшие месяцы'),
            children: [months(0, first)],
          ),
        ]);
      }),
    ]);
  }
}

import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/models/pinned_material.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import 'cdz_browser_sheet.dart';

/// Prompts the user to pin (with editable friendly name) or unpin [attachment]
/// strictly under [subject].
Future<void> handlePinAttachmentTap(
  BuildContext context,
  AppController ctrl, {
  required LessonAttachment attachment,
  required String subject,
  required String teacher,
  required String sourceDateIso,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final existing = ctrl.findPinnedAttachment(
    subject: subject,
    attachment: attachment,
  );
  if (existing != null) {
    await ctrl.unpinMaterial(existing.id);
    if (context.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Файл «${existing.title}» убран из закреплённых по предмету «$subject»',
          ),
        ),
      );
    }
    return;
  }

  final nameCtrl = TextEditingController(text: attachment.name);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      return AlertDialog(
        title: const Text('Закрепить файл'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Файл будет доступен в выпадающем списке «Закреплённые файлы» '
              'на всех уроках предмета «$subject» (и сохранится для офлайн-открытия).',
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nameCtrl,
              autofocus: false,
              decoration: const InputDecoration(
                labelText: 'Название в списке',
                hintText: 'Например: Учебник 10 кл.',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.push_pin_rounded, size: 17),
            label: const Text('Закрепить'),
          ),
        ],
      );
    },
  );
  final chosenTitle = nameCtrl.text.trim();
  nameCtrl.dispose();
  if (confirmed != true || !context.mounted) return;

  final pinned = await ctrl.pinAttachment(
    attachment,
    subject: subject,
    teacher: teacher,
    sourceDateIso: sourceDateIso,
    customTitle: chosenTitle.isNotEmpty ? chosenTitle : attachment.name,
  );
  if (context.mounted) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('Закреплено для «${pinned.subjectName}»: ${pinned.title}'),
      ),
    );
  }
}

Future<void> openPinnedMaterialWithFeedback(
  BuildContext context,
  AppController ctrl,
  PinnedMaterial item,
) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text('Открываем «${item.title}»...'),
      duration: const Duration(seconds: 2),
    ),
  );
  try {
    final res = await ctrl.openPinnedMaterial(item);
    if (!context.mounted) return;
    messenger.hideCurrentSnackBar();
    if (!res.opened) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Сохранено: ${res.displayPath}'),
          action: res.shareFallbackPath != null &&
                  !res.shareFallbackPath!.startsWith('content://')
              ? SnackBarAction(
                  label: 'Открыть',
                  onPressed: () =>
                      ctrl.shareLocalFile(res.shareFallbackPath!, res.formattedName),
                )
              : null,
        ),
      );
    }
  } catch (e) {
    if (!context.mounted) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text('Не удалось открыть файл: $e')),
    );
  }
}

Future<void> promptRenamePinnedMaterial(
  BuildContext context,
  AppController ctrl,
  PinnedMaterial item,
) async {
  final textCtrl = TextEditingController(text: item.title);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Переименовать материал'),
      content: TextField(
        controller: textCtrl,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Название',
          border: OutlineInputBorder(),
          isDense: true,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Сохранить'),
        ),
      ],
    ),
  );
  final next = textCtrl.text.trim();
  textCtrl.dispose();
  if (ok == true && next.isNotEmpty) {
    await ctrl.renamePinnedMaterial(item.id, next);
  }
}

/// Compact collapsible «Закреплённые файлы (N)» dropdown rendered directly
/// beneath teacher-attached files for a single subject.
class PinnedMaterialsDropdown extends StatefulWidget {
  final AppController ctrl;
  final String subject;
  final bool initiallyExpanded;

  const PinnedMaterialsDropdown({
    super.key,
    required this.ctrl,
    required this.subject,
    this.initiallyExpanded = false,
  });

  @override
  State<PinnedMaterialsDropdown> createState() =>
      _PinnedMaterialsDropdownState();
}

class _PinnedMaterialsDropdownState extends State<PinnedMaterialsDropdown> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final items = widget.ctrl.pinnedMaterialsForSubject(widget.subject);
    if (items.isEmpty) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: cs.outline.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(11),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Icon(
                    Icons.push_pin_rounded,
                    size: 14,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Закреплённые файлы (${items.length})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, color: cs.outline.withValues(alpha: 0.6)),
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 10,
                  endIndent: 10,
                  color: cs.outline.withValues(alpha: 0.35),
                ),
              _PinnedRow(ctrl: widget.ctrl, item: items[i]),
            ],
          ],
        ],
      ),
    );
  }
}

class _PinnedRow extends StatelessWidget {
  final AppController ctrl;
  final PinnedMaterial item;

  const _PinnedRow({required this.ctrl, required this.item});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dateShort = item.sourceDateIso.isNotEmpty
        ? MeshDateUtils.formatDayMonthShort(item.sourceDateIso)
        : '';

    return InkWell(
      onTap: () => openPinnedMaterialWithFeedback(context, ctrl, item),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                item.extensionBadge,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  color: cs.primary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (dateShort.isNotEmpty || item.hasOfflineCopy)
                    Text(
                      [
                        if (dateShort.isNotEmpty) 'от $dateShort',
                        if (item.hasOfflineCopy) 'доступен офлайн',
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Действия с файлом',
              icon: Icon(
                Icons.more_vert_rounded,
                size: 17,
                color: cs.onSurfaceVariant,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              onSelected: (action) async {
                if (action == 'open') {
                  await openPinnedMaterialWithFeedback(context, ctrl, item);
                } else if (action == 'rename') {
                  await promptRenamePinnedMaterial(context, ctrl, item);
                } else if (action == 'unpin') {
                  await ctrl.unpinMaterial(item.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Откреплено: ${item.title}'),
                      ),
                    );
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'open',
                  child: Text('Открыть файл'),
                ),
                PopupMenuItem(
                  value: 'rename',
                  child: Text('Переименовать'),
                ),
                PopupMenuItem(
                  value: 'unpin',
                  child: Text('Открепить'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Native summary sheet displaying all posted trimester/semester & annual final marks.
Future<void> showFinalMarksSummarySheet(
  BuildContext context,
  AppController ctrl,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _FinalMarksSheet(ctrl: ctrl),
  );
}

class _FinalMarksSheet extends StatelessWidget {
  final AppController ctrl;

  const _FinalMarksSheet({required this.ctrl});

  Color _colorForFinal(ColorScheme cs, String raw) {
    final n = int.tryParse(raw.trim());
    if (!ctrl.settings.colorizeMarks) return cs.onSurface;
    switch (n) {
      case 5:
        return MeshTheme.markFive;
      case 4:
        return cs.primary;
      case 3:
        return MeshTheme.markThree;
      case 2:
        return MeshTheme.markTwo;
      default:
        return MeshTheme.markFive;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final subjects = List<SubjectMarksSummary>.from(ctrl.subjects)
      ..sort((a, b) => a.subjectName.compareTo(b.subjectName));

    final periodOrder = <String>[];
    final seenPeriods = <String>{};
    for (final s in subjects) {
      for (final p in s.periods) {
        if (p.title.isNotEmpty && seenPeriods.add(p.title)) {
          periodOrder.add(p.title);
        }
      }
    }

    int count5 = 0;
    int count4 = 0;
    int count3 = 0;
    int count2 = 0;
    int numericTotal = 0;
    int numericSum = 0;

    for (final s in subjects) {
      final active = s.activePeriod();
      final latestPosted = active?.fixedValue ??
          s.periods
              .map((p) => p.fixedValue)
              .whereType<String>()
              .lastOrNull ??
          s.finalMark ??
          s.yearMark;
      final n = latestPosted != null ? int.tryParse(latestPosted.trim()) : null;
      if (n != null && n >= 2 && n <= 5) {
        numericTotal++;
        numericSum += n;
        if (n == 5) count5++;
        if (n == 4) count4++;
        if (n == 3) count3++;
        if (n == 2) count2++;
      }
    }

    final finalAvg = numericTotal > 0 ? numericSum / numericTotal : 0.0;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: cs.outline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.verified_rounded, color: MeshTheme.markFive),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Итоговые оценки',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                if (!ctrl.isDemo)
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      openMeshSectionUrl(
                        context,
                        ctrl,
                        title: 'Итоговые оценки МЭШ',
                        url: 'https://school.mos.ru/diary/marks/final-marks',
                      );
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('По годам'),
                  ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
          if (numericTotal > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _StatPill(
                      label: 'Ср. итог',
                      value: finalAvg.toStringAsFixed(2),
                      color: MeshTheme.markFive,
                    ),
                    _StatPill(
                      label: '«5»',
                      value: '$count5',
                      color: MeshTheme.markFive,
                    ),
                    _StatPill(
                      label: '«4»',
                      value: '$count4',
                      color: cs.primary,
                    ),
                    _StatPill(
                      label: '«3»',
                      value: '$count3',
                      color: MeshTheme.markThree,
                    ),
                    if (count2 > 0)
                      _StatPill(
                        label: '«2»',
                        value: '$count2',
                        color: MeshTheme.markTwo,
                      ),
                  ],
                ),
              ),
            ),
          Divider(height: 1, color: cs.outline),
          Expanded(
            child: subjects.isEmpty
                ? Center(
                    child: Text(
                      'Данные об оценках пока не загружены',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    itemCount: subjects.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: cs.outline.withValues(alpha: 0.5)),
                    itemBuilder: (_, idx) {
                      final s = subjects[idx];
                      final byTitle = {
                        for (final p in s.periods) p.title: p,
                      };
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.subjectName,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (periodOrder.isEmpty && s.finalMark != null)
                                  _FinalCell(
                                    label: 'Итог',
                                    value: s.finalMark!,
                                    color: _colorForFinal(cs, s.finalMark!),
                                  ),
                                for (final pTitle in periodOrder)
                                  _FinalCell(
                                    label: _shortPeriodLabel(pTitle),
                                    value: byTitle[pTitle]?.fixedValue ?? '—',
                                    color: byTitle[pTitle]?.fixedValue != null
                                        ? _colorForFinal(
                                            cs,
                                            byTitle[pTitle]!.fixedValue!,
                                          )
                                        : cs.onSurfaceVariant,
                                    posted: byTitle[pTitle]?.fixedValue != null,
                                  ),
                                if (s.yearMark != null &&
                                    s.yearMark!.isNotEmpty)
                                  _FinalCell(
                                    label: 'Год',
                                    value: s.yearMark!,
                                    color: _colorForFinal(cs, s.yearMark!),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static String _shortPeriodLabel(String title) {
    final m = RegExp(r'(\d+)').firstMatch(title);
    final lower = title.toLowerCase();
    if (m != null) {
      final num = m.group(1)!;
      if (lower.contains('трим')) return '$num тр.';
      if (lower.contains('четв')) return '$num чт.';
      if (lower.contains('полуг')) return '$num п/г';
      if (lower.contains('мод')) return '$num мод.';
      return num;
    }
    return title.length > 6 ? title.substring(0, 6) : title;
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _FinalCell extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool posted;

  const _FinalCell({
    required this.label,
    required this.value,
    required this.color,
    this.posted = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 42),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: posted
            ? color.withValues(alpha: 0.14)
            : cs.surfaceContainerHigh.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 9.5, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

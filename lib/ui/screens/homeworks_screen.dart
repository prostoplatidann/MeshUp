import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/clickable_homework_text.dart';

enum _HwFilter { upcoming, tomorrow, withCdz, done }

/// Dedicated helper (also unit-tested) ensuring default «Задания» view strictly
/// shows current & upcoming assignments (`dueDate >= todayIso`) and never drops
/// the user onto stale week-old homework.
List<HomeworkItem> filterUpcomingHomeworks(
  List<HomeworkItem> all, {
  required String todayIso,
}) {
  final list = all
      .where((h) => !h.isDone && h.dueDate.compareTo(todayIso) >= 0)
      .toList()
    ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  return list;
}

class HomeworksScreen extends StatefulWidget {
  final AppController ctrl;

  const HomeworksScreen({super.key, required this.ctrl});

  @override
  State<HomeworksScreen> createState() => _HomeworksScreenState();
}

class _HomeworksScreenState extends State<HomeworksScreen> {
  _HwFilter _filter = _HwFilter.upcoming;

  List<HomeworkItem> _filtered(List<HomeworkItem> all) {
    final now = DateTime.now();
    final todayIso = MeshDateUtils.toIsoDate(now);
    final tomorrowIso = MeshDateUtils.toIsoDate(now.add(const Duration(days: 1)));

    switch (_filter) {
      case _HwFilter.upcoming:
        return filterUpcomingHomeworks(all, todayIso: todayIso);
      case _HwFilter.tomorrow:
        return all.where((h) => h.dueDate == tomorrowIso).toList();
      case _HwFilter.withCdz:
        final list = all
            .where(
              (h) =>
                  h.cdzTests.isNotEmpty && h.dueDate.compareTo(todayIso) >= 0,
            )
            .toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
        return list;
      case _HwFilter.done:
        final list = all
            .where((h) => h.isDone && h.dueDate.compareTo(todayIso) >= 0)
            .toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
        if (list.isNotEmpty) return list;
        // If no upcoming ones are marked done yet, show recently completed newest-first
        final recent = all.where((h) => h.isDone).toList()
          ..sort((a, b) => b.dueDate.compareTo(a.dueDate));
        return recent;
    }
  }

  String _formatDateBanner(String iso, String todayIso, String tomorrowIso) {
    final formatted = MeshDateUtils.formatIsoDayHeader(iso).toUpperCase();
    if (iso == todayIso) return 'СЕГОДНЯ · $formatted';
    if (iso == tomorrowIso) return 'ЗАВТРА · $formatted';
    return formatted;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final now = DateTime.now();
    final todayIso = MeshDateUtils.toIsoDate(now);
    final tomorrowIso = MeshDateUtils.toIsoDate(now.add(const Duration(days: 1)));
    final items = _filtered(ctrl.homeworks);
    final upcomingCount = ctrl.pendingHomeworksCount;

    final grouped = <String, List<HomeworkItem>>{};
    for (final hw in items) {
      final key = hw.dueDate.isNotEmpty ? hw.dueDate : 'Без даты';
      grouped.putIfAbsent(key, () => []).add(hw);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Задания',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            icon: ctrl.isLoading
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: cs.primary,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, size: 21),
            onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              border: Border(bottom: BorderSide(color: cs.outline, width: 1)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
              child: Row(
                children: [
                  _chip(
                    _HwFilter.upcoming,
                    upcomingCount > 0
                        ? 'Предстоящие ($upcomingCount)'
                        : 'Предстоящие',
                  ),
                  const SizedBox(width: 8),
                  _chip(_HwFilter.tomorrow, 'На завтра'),
                  const SizedBox(width: 8),
                  _chip(_HwFilter.withCdz, 'С ЦДЗ'),
                  const SizedBox(width: 8),
                  _chip(_HwFilter.done, 'Выполненные'),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ctrl.refreshAll(),
              child: items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(32),
                      children: [
                        const SizedBox(height: 54),
                        Icon(
                          Icons.task_alt_rounded,
                          size: 52,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _filter == _HwFilter.upcoming
                              ? 'Все предстоящие задания выполнены!'
                              : 'Нет заданий в этом разделе',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (_filter == _HwFilter.upcoming) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Здесь отображаются актуальные задания на сегодня и ближайшие дни',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                      children: [
                        for (final entry in grouped.entries) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                            child: Text(
                              _formatDateBanner(
                                entry.key,
                                todayIso,
                                tomorrowIso,
                              ),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                                color: entry.key == todayIso ||
                                        entry.key == tomorrowIso
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          ...entry.value.map(
                            (hw) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _HomeworkCard(ctrl: ctrl, hw: hw),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(_HwFilter f, String label) {
    final selected = _filter == f;
    final cs = Theme.of(context).colorScheme;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? Colors.white : cs.onSurface,
        ),
      ),
      selectedColor: cs.primary,
      backgroundColor: cs.surfaceContainerHigh,
      side: BorderSide(color: selected ? cs.primary : cs.outline),
      onSelected: (_) => setState(() => _filter = f),
    );
  }
}

class _HomeworkCard extends StatefulWidget {
  final AppController ctrl;
  final HomeworkItem hw;

  const _HomeworkCard({required this.ctrl, required this.hw});

  @override
  State<_HomeworkCard> createState() => _HomeworkCardState();
}

class _HomeworkCardState extends State<_HomeworkCard> {
  String? _busyAttId;

  Future<void> _download(LessonAttachment att) async {
    setState(() => _busyAttId = att.id);
    final res = await widget.ctrl.downloadHomeworkAttachment(widget.hw, att);
    if (!mounted) return;
    setState(() => _busyAttId = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? 'Сохранено в Загрузки: ${res.fileName}'
              : 'Ошибка: ${res.error}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = widget.ctrl.settings;
    final hw = widget.hw;
    final pad = s.compactCards ? 11.0 : 14.0;
    final radius = s.cardRadius.clamp(10.0, 26.0);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: cs.outline),
      ),
      child: Padding(
        padding: EdgeInsets.all(pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => widget.ctrl.toggleHomeworkDone(hw),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 10, top: 2, bottom: 2),
                    child: Icon(
                      hw.isDone
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 23,
                      color: hw.isDone
                          ? MeshTheme.markFive
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hw.subjectName,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          decoration:
                              hw.isDone ? TextDecoration.lineThrough : null,
                          color:
                              hw.isDone ? cs.onSurfaceVariant : cs.onSurface,
                        ),
                      ),
                      if (s.showTeacher && hw.teacherName.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            MeshUpFilenameFormatter.formatTeacher(
                              hw.teacherName,
                              s.teacherFormat,
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (hw.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              ClickableHomeworkText(
                text: hw.description,
                enableLinks: s.directHomeworkLinks,
                style: TextStyle(
                  fontSize: 13.8,
                  height: 1.4,
                  color: hw.isDone
                      ? cs.onSurfaceVariant
                      : cs.onSurface.withValues(alpha: 0.94),
                ),
              ),
            ],
            if (s.showCdzButtons &&
                (hw.cdzTests.isNotEmpty || hw.secondaryMaterials.isNotEmpty)) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  ...hw.cdzTests.map(
                    (mat) => ActionChip(
                      avatar: Icon(
                        Icons.play_arrow_rounded,
                        size: 17,
                        color: cs.primary,
                      ),
                      label: Text(
                        'ЦДЗ: ${mat.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.primary,
                        ),
                      ),
                      backgroundColor: cs.primaryContainer,
                      side: BorderSide(
                        color: cs.primary.withValues(alpha: 0.35),
                      ),
                      onPressed: () => openCdzMaterial(
                        context,
                        widget.ctrl,
                        material: mat,
                        homeworkEntryId:
                            mat.homeworkEntryId ?? hw.homeworkEntryId,
                      ),
                    ),
                  ),
                  ...hw.secondaryMaterials.map(
                    (mat) => ActionChip(
                      avatar: Icon(
                        Icons.menu_book_rounded,
                        size: 15,
                        color: cs.secondary,
                      ),
                      label: Text(
                        mat.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.secondary,
                        ),
                      ),
                      backgroundColor: cs.secondary.withValues(alpha: 0.12),
                      side: BorderSide(
                        color: cs.secondary.withValues(alpha: 0.3),
                      ),
                      onPressed: () => openCdzMaterial(
                        context,
                        widget.ctrl,
                        material: mat,
                        homeworkEntryId:
                            mat.homeworkEntryId ?? hw.homeworkEntryId,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (hw.attachments.isNotEmpty) ...[
              const SizedBox(height: 10),
              ...hw.attachments.map((att) {
                final formatted = MeshUpFilenameFormatter.format(
                  originalFilename: att.name,
                  subject: hw.subjectName,
                  teacher: hw.teacherName,
                  dateIso: hw.dueDate,
                  config: s.filename,
                );
                final busy = _busyAttId == att.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(11),
                    onTap: busy ? null : () => _download(att),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: cs.outline),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.attach_file_rounded,
                            size: 17,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  att.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  formatted,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(
                                  Icons.download_rounded,
                                  size: 18,
                                  color: cs.primary,
                                ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

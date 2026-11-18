import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/clickable_homework_text.dart';

enum _HwFilter { upcoming, tomorrow, withCdz, done }

/// Ensures default «Задания» view strictly shows current & upcoming assignments
/// (`dueDate >= todayIso`) sorted today -> tomorrow -> upcoming, never surfacing
/// stale past-week homework.
List<HomeworkItem> filterUpcomingHomeworks(
  List<HomeworkItem> all, {
  required String todayIso,
}) {
  final list = all
      .where((h) => !h.isDone && h.dueDate.compareTo(todayIso) >= 0)
      .toList()
    ..sort((a, b) {
      final d = a.dueDate.compareTo(b.dueDate);
      if (d != 0) return d;
      return a.subjectName.compareTo(b.subjectName);
    });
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
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String? _downloadingKey;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<HomeworkItem> _filtered(
    List<HomeworkItem> all, {
    required String todayIso,
    required String tomorrowIso,
  }) {
    List<HomeworkItem> base;
    switch (_filter) {
      case _HwFilter.upcoming:
        base = filterUpcomingHomeworks(all, todayIso: todayIso);
        break;
      case _HwFilter.tomorrow:
        base = all.where((h) => h.dueDate == tomorrowIso).toList()
          ..sort((a, b) => a.subjectName.compareTo(b.subjectName));
        break;
      case _HwFilter.withCdz:
        base = all
            .where(
              (h) =>
                  (h.hasDigitalTest || h.materials.isNotEmpty) &&
                  h.dueDate.compareTo(todayIso) >= 0,
            )
            .toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
        break;
      case _HwFilter.done:
        final upcomingDone = all
            .where((h) => h.isDone && h.dueDate.compareTo(todayIso) >= 0)
            .toList()
          ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
        base = upcomingDone.isNotEmpty
            ? upcomingDone
            : (all.where((h) => h.isDone).toList()
              ..sort((a, b) => b.dueDate.compareTo(a.dueDate)));
        break;
    }

    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return base;
    return base
        .where(
          (h) =>
              h.subjectName.toLowerCase().contains(q) ||
              h.description.toLowerCase().contains(q),
        )
        .toList();
  }

  Future<void> _downloadAttachment(HomeworkItem hw, LessonAttachment att) async {
    final key = '${hw.id}_${att.id}_${att.name}';
    setState(() => _downloadingKey = key);
    try {
      final outcome = await widget.ctrl.downloadAttachment(
        att,
        subject: hw.subjectName,
        teacher: hw.teacherName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Сохранено: ${outcome.displayPath}')),
      );
      if (!outcome.opened && outcome.shareFallbackPath != null) {
        await widget.ctrl.shareLocalFile(
          outcome.shareFallbackPath!,
          outcome.formattedName,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка скачивания: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingKey = null);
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
    final items = _filtered(
      ctrl.homeworks,
      todayIso: todayIso,
      tomorrowIso: tomorrowIso,
    );
    final upcomingCount = ctrl.pendingHomeworksCount;

    final grouped = <String, List<HomeworkItem>>{};
    for (final hw in items) {
      final key = hw.dueDate.isNotEmpty ? hw.dueDate : 'Без даты';
      grouped.putIfAbsent(key, () => []).add(hw);
    }

    return Scaffold(
      appBar: AppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Поиск по предмету или тексту...',
                  border: InputBorder.none,
                  filled: false,
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              )
            : const Text(
                'Задания',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
        actions: [
          IconButton(
            tooltip: _searchOpen ? 'Закрыть поиск' : 'Поиск',
            icon: Icon(
              _searchOpen ? Icons.close_rounded : Icons.search_rounded,
              size: 21,
            ),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) {
                  _searchCtrl.clear();
                  _query = '';
                }
              });
            },
          ),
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
                            'Здесь показываются актуальные задания на сегодня и ближайшие дни',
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
                              child: _HomeworkCard(
                                ctrl: ctrl,
                                hw: hw,
                                downloadingKey: _downloadingKey,
                                onDownload: (att) =>
                                    _downloadAttachment(hw, att),
                              ),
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

class _HomeworkCard extends StatelessWidget {
  final AppController ctrl;
  final HomeworkItem hw;
  final String? downloadingKey;
  final ValueChanged<LessonAttachment> onDownload;

  const _HomeworkCard({
    required this.ctrl,
    required this.hw,
    required this.downloadingKey,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = ctrl.settings;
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
              children: [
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
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => ctrl.toggleHomeworkDone(
                    homeworkEntryStudentId: hw.homeworkEntryStudentId,
                    targetDone: !hw.isDone,
                    homeworkId: hw.id,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      hw.isDone
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 24,
                      color: hw.isDone
                          ? MeshTheme.markFive
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            if (hw.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              ClickableHomeworkText(
                text: hw.description,
                enableLinks: s.directHomeworkLinks,
                style: TextStyle(
                  fontSize: 13.8,
                  height: 1.38,
                  color: hw.isDone ? cs.onSurfaceVariant : cs.onSurface,
                ),
              ),
            ],
            if (s.showCdzButtons && hw.materials.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: hw.materials.map((mat) {
                  final tint = mat.isTest ? cs.primary : cs.secondary;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => openCdzMaterial(
                      context,
                      ctrl,
                      material: mat,
                      homeworkEntryId:
                          mat.homeworkEntryId ?? hw.homeworkEntryId,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: tint.withValues(alpha: 0.34),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            mat.isTest
                                ? Icons.play_arrow_rounded
                                : Icons.menu_book_rounded,
                            size: 15,
                            color: tint,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              mat.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: tint,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            if (hw.attachments.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: hw.attachments.map((att) {
                  final key = '${hw.id}_${att.id}_${att.name}';
                  final busy = downloadingKey == key;
                  return ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.download_rounded,
                            size: 16,
                            color: cs.primary,
                          ),
                    label: Text(
                      att.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                    onPressed: busy ? null : () => onDownload(att),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

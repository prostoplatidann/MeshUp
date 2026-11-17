import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/clickable_homework_text.dart';

enum _HwFilter { active, tomorrow, cdz, done, all }

class HomeworksScreen extends StatefulWidget {
  final AppController ctrl;

  const HomeworksScreen({super.key, required this.ctrl});

  @override
  State<HomeworksScreen> createState() => _HomeworksScreenState();
}

class _HomeworksScreenState extends State<HomeworksScreen> {
  _HwFilter _filter = _HwFilter.active;
  String _query = '';
  String? _downloadingKey;

  List<HomeworkItem> _filtered() {
    final tomorrowIso = MeshDateUtils.toIsoDate(
      DateTime.now().add(const Duration(days: 1)),
    );
    final q = _query.trim().toLowerCase();

    return widget.ctrl.homeworks.where((h) {
      if (q.isNotEmpty &&
          !h.subjectName.toLowerCase().contains(q) &&
          !h.description.toLowerCase().contains(q)) {
        return false;
      }
      switch (_filter) {
        case _HwFilter.active:
          return !h.isDone;
        case _HwFilter.tomorrow:
          return h.dueDate == tomorrowIso;
        case _HwFilter.cdz:
          return h.hasDigitalTest || h.materials.isNotEmpty;
        case _HwFilter.done:
          return h.isDone;
        case _HwFilter.all:
          return true;
      }
    }).toList()
      ..sort((a, b) {
        if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
        final d = a.dueDate.compareTo(b.dueDate);
        if (d != 0) return d;
        return a.subjectName.compareTo(b.subjectName);
      });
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final items = _filtered();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Домашние задания',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: widget.ctrl.isLoading ? null : () => widget.ctrl.refreshAll(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Поиск по предмету или заданию...',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                filled: true,
                fillColor: cs.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: cs.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: cs.outline),
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Row(
              children: [
                _chip(_HwFilter.active, 'Актуальные'),
                const SizedBox(width: 8),
                _chip(_HwFilter.tomorrow, 'На завтра'),
                const SizedBox(width: 8),
                _chip(_HwFilter.cdz, 'С ЦДЗ'),
                const SizedBox(width: 8),
                _chip(_HwFilter.done, 'Выполнено'),
                const SizedBox(width: 8),
                _chip(_HwFilter.all, 'Все'),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => widget.ctrl.refreshAll(),
              child: items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(32),
                      children: [
                        const SizedBox(height: 50),
                        Icon(
                          Icons.task_alt_rounded,
                          size: 54,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Заданий по фильтру не найдено',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                      itemCount: items.length,
                      separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                      itemBuilder: (ctx, idx) {
                        final hw = items[idx];
                        return _HomeworkCard(
                          ctrl: widget.ctrl,
                          hw: hw,
                          downloadingKey: _downloadingKey,
                          onDownload: (att) => _downloadAttachment(hw, att),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(_HwFilter val, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == val,
      onSelected: (_) => setState(() => _filter = val),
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
    this.downloadingKey,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final settings = ctrl.settings;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: hw.isDone,
                  visualDensity: VisualDensity.compact,
                  onChanged: (val) => ctrl.toggleHomeworkDone(
                    homeworkEntryStudentId: hw.homeworkEntryStudentId,
                    targetDone: val ?? false,
                    homeworkId: hw.id,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hw.subjectName,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          decoration: hw.isDone ? TextDecoration.lineThrough : null,
                          color: hw.isDone ? cs.onSurfaceVariant : cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'На ${MeshDateUtils.formatShortIso(hw.dueDate)} (${MeshDateUtils.formatRuDate(hw.dueDate)})',
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (hw.description.isNotEmpty) ...[
              const SizedBox(height: 6),
              ClickableHomeworkText(
                text: hw.description,
                enableLinks: settings.directHomeworkLinks,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.38,
                  color: hw.isDone ? cs.onSurfaceVariant : cs.onSurface,
                ),
              ),
            ],
            if (hw.attachments.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: hw.attachments.map((att) {
                  final key = '${hw.id}_${att.id}_${att.name}';
                  final busy = downloadingKey == key;
                  final previewName = MeshUpFilenameFormatter.formatDownloadName(
                    att.name,
                    FilenameMeta(subject: hw.subjectName, teacher: hw.teacherName),
                    settings.filename,
                  );
                  return ActionChip(
                    avatar: busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 16),
                    label: Text(
                      previewName,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: busy ? null : () => onDownload(att),
                  );
                }).toList(),
              ),
            ],
            if (hw.materials.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: hw.materials.map((mat) {
                  final tint = mat.isTest ? cs.secondary : cs.primary;
                  return ActionChip(
                    avatar: Icon(
                      mat.isTest ? Icons.play_arrow_rounded : Icons.menu_book_rounded,
                      size: 16,
                      color: tint,
                    ),
                    label: Text(mat.title),
                    onPressed: () => openCdzMaterial(
                      context,
                      ctrl,
                      material: mat,
                      homeworkEntryId: hw.homeworkEntryId,
                    ),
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

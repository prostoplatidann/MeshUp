import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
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
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String? _downloadingKey;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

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
        final d = a.dueDate.compareTo(b.dueDate);
        if (d != 0) return d;
        if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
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
    final compact = widget.ctrl.settings.compactCards;

    // Group by due date like the official «Дневник МЭШ» Задания screen
    final grouped = <String, List<HomeworkItem>>{};
    for (final hw in items) {
      final key = hw.dueDate.isNotEmpty ? hw.dueDate : 'Без даты';
      grouped.putIfAbsent(key, () => []).add(hw);
    }
    final dateKeys = grouped.keys.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Задания',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Поиск',
            icon: Icon(
              _searchOpen ? Icons.close_rounded : Icons.search_rounded,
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
            icon: const Icon(Icons.refresh_rounded),
            onPressed:
                widget.ctrl.isLoading ? null : () => widget.ctrl.refreshAll(),
          ),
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
            child: Column(
              children: [
                if (_searchOpen)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText: 'Поиск по предмету или тексту задания...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        isDense: true,
                        filled: true,
                        fillColor: cs.surfaceContainerHigh,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: cs.outline),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: cs.outline),
                        ),
                      ),
                    ),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                  child: Row(
                    children: [
                      _chip(_HwFilter.active, 'Невыполненные'),
                      const SizedBox(width: 8),
                      _chip(_HwFilter.tomorrow, 'На завтра'),
                      const SizedBox(width: 8),
                      _chip(_HwFilter.cdz, 'С ЦДЗ'),
                      const SizedBox(width: 8),
                      _chip(_HwFilter.done, 'Выполненные'),
                      const SizedBox(width: 8),
                      _chip(_HwFilter.all, 'Все'),
                    ],
                  ),
                ),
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
                        const SizedBox(height: 52),
                        Icon(
                          Icons.task_alt_rounded,
                          size: 52,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _filter == _HwFilter.active
                              ? 'Все задания выполнены'
                              : 'Заданий по выбранному фильтру нет',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                      itemCount: dateKeys.length,
                      itemBuilder: (ctx, gIdx) {
                        final dateKey = dateKeys[gIdx];
                        final groupItems = grouped[dateKey]!;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(4, 0, 4, 8),
                                child: Text(
                                  MeshDateUtils.formatIsoDayHeader(dateKey),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              ...groupItems.map(
                                (hw) => Padding(
                                  padding: EdgeInsets.only(
                                    bottom: compact ? 7 : 9,
                                  ),
                                  child: _HomeworkCard(
                                    ctrl: widget.ctrl,
                                    hw: hw,
                                    downloadingKey: _downloadingKey,
                                    onDownload: (att) =>
                                        _downloadAttachment(hw, att),
                                  ),
                                ),
                              ),
                            ],
                          ),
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
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      visualDensity: VisualDensity.compact,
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
    final pad = settings.compactCards ? 11.0 : 14.0;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    hw.subjectName,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      decoration:
                          hw.isDone ? TextDecoration.lineThrough : null,
                      color: hw.isDone ? cs.onSurfaceVariant : cs.onSurface,
                    ),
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
                      color:
                          hw.isDone ? MeshTheme.markFive : cs.onSurfaceVariant,
                    ),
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
            if (hw.materials.isNotEmpty) ...[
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

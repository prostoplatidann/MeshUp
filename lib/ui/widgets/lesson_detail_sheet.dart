import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/mesh_models.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import 'cdz_browser_sheet.dart';
import 'clickable_homework_text.dart';
import 'mark_detail_sheet.dart';

Future<void> showLessonDetailSheet(
  BuildContext context,
  AppController ctrl,
  LessonItem initialLesson,
) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => LessonDetailSheet(ctrl: ctrl, initialLesson: initialLesson),
  );
}

class LessonDetailSheet extends StatefulWidget {
  final AppController ctrl;
  final LessonItem initialLesson;

  const LessonDetailSheet({
    super.key,
    required this.ctrl,
    required this.initialLesson,
  });

  @override
  State<LessonDetailSheet> createState() => _LessonDetailSheetState();
}

class _LessonDetailSheetState extends State<LessonDetailSheet> {
  late LessonItem _lesson;
  bool _loadingDetails = false;
  String? _downloadingId;

  @override
  void initState() {
    super.initState();
    _lesson = widget.initialLesson;
    if (!_lesson.detailsLoaded && !widget.ctrl.isDemo) {
      _fetchRich();
    }
  }

  Future<void> _fetchRich() async {
    setState(() => _loadingDetails = true);
    final rich = await widget.ctrl.ensureLessonDetails(_lesson);
    if (mounted) {
      setState(() {
        _lesson = rich;
        _loadingDetails = false;
      });
    }
  }

  Future<void> _handleTeacherTap(String fullTeacher) async {
    await Clipboard.setData(ClipboardData(text: fullTeacher));
    if (!mounted) return;
    final staffUrl = widget.ctrl.settings.schoolStaffUrl.trim();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          staffUrl.isNotEmpty
              ? 'Скопировано: $fullTeacher · открываю сайт школы'
              : 'ФИО учителя скопировано: $fullTeacher',
        ),
      ),
    );
    if (staffUrl.isNotEmpty) {
      await launchExternalUrl(context, staffUrl);
    }
  }

  Future<void> _handleDownload(LessonAttachment att) async {
    setState(() => _downloadingId = att.id.isNotEmpty ? att.id : att.name);
    try {
      final outcome = await widget.ctrl.downloadAttachment(
        att,
        subject: _lesson.subjectName,
        teacher: _lesson.teacherName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Сохранено: ${outcome.displayPath}'),
          action: outcome.shareFallbackPath != null
              ? SnackBarAction(
                  label: 'Открыть',
                  onPressed: () => widget.ctrl.shareLocalFile(
                    outcome.shareFallbackPath!,
                    outcome.formattedName,
                  ),
                )
              : null,
        ),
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
      if (mounted) setState(() => _downloadingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final settings = widget.ctrl.settings;
    final tests = _lesson.testMaterials;
    final materials = _lesson.secondaryMaterials;

    final teacherDisplay = _lesson.teacherName.isEmpty
        ? 'Учитель не указан'
        : (settings.teacherFullFormat
            ? _lesson.teacherName
            : MeshUpFilenameFormatter.formatTeacher(_lesson.teacherName, 'short'));

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (_, scrollCtrl) {
        return ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: cs.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _lesson.subjectName,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          MeshDateUtils.formatRuDate(_lesson.date),
                          if (_lesson.startTime.isNotEmpty)
                            '${_lesson.startTime} – ${_lesson.endTime}',
                          if (_lesson.room.isNotEmpty) _lesson.room,
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_lesson.isCanceled)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: cs.error.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Отменён',
                      style: TextStyle(
                        color: cs.error,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
            if (_loadingDetails) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(minHeight: 2),
            ],
            if (_lesson.address.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.location_on_outlined, size: 15, color: cs.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _lesson.address,
                      style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            if (_lesson.teacherName.isNotEmpty)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _handleTeacherTap(_lesson.teacherName),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: _lesson.isReplacement
                        ? Colors.amber.withValues(alpha: 0.13)
                        : cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _lesson.isReplacement
                          ? Colors.amber.withValues(alpha: 0.45)
                          : cs.outline,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _lesson.isReplacement ? Icons.swap_horiz_rounded : Icons.person_outline_rounded,
                        size: 18,
                        color: _lesson.isReplacement ? Colors.amber : cs.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _lesson.isReplacement
                              ? 'Замена · $teacherDisplay'
                              : teacherDisplay,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        settings.schoolStaffUrl.trim().isNotEmpty
                            ? Icons.open_in_new_rounded
                            : Icons.copy_rounded,
                        size: 16,
                        color: cs.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            if (_lesson.lessonTopic.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'ТЕМА УРОКА',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.7,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _lesson.lessonTopic,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
            ],
            if (_lesson.marks.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'ОЦЕНКИ ЗА УРОК',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.7,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _lesson.marks
                    .map(
                      (m) => ActionChip(
                        label: Text(
                          '${m.displayText}${m.weight != 1.0 ? ' (×${m.weight})' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onPressed: () => showMarkDetailSheet(context, widget.ctrl, m),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Text(
                  'ДОМАШНЕЕ ЗАДАНИЕ',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.7,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (_lesson.homeworkEntryStudentId != null)
                  FilterChip(
                    selected: _lesson.homeworkDone,
                    label: Text(_lesson.homeworkDone ? 'Выполнено' : 'Отметить'),
                    avatar: Icon(
                      _lesson.homeworkDone
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 16,
                    ),
                    onSelected: (val) async {
                      await widget.ctrl.toggleHomeworkDone(
                        homeworkEntryStudentId: _lesson.homeworkEntryStudentId,
                        targetDone: val,
                        lessonDate: _lesson.date,
                        lessonId: _lesson.id,
                      );
                      if (mounted) {
                        setState(() {
                          _lesson = _lesson.copyWith(homeworkDone: val);
                        });
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.outline),
              ),
              child: _lesson.homeworkText.isEmpty
                  ? Text(
                      'Домашнее задание не задано',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    )
                  : ClickableHomeworkText(
                      text: _lesson.homeworkText,
                      enableLinks: settings.directHomeworkLinks,
                      style: const TextStyle(fontSize: 14.5, height: 1.4),
                    ),
            ),
            if (_lesson.attachments.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'ПРИКРЕПЛЁННЫЕ ФАЙЛЫ',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.7,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              ..._lesson.attachments.map((att) {
                final formatted = MeshUpFilenameFormatter.formatDownloadName(
                  att.name,
                  FilenameMeta(
                    subject: _lesson.subjectName,
                    teacher: _lesson.teacherName,
                  ),
                  settings.filename,
                );
                final key = att.id.isNotEmpty ? att.id : att.name;
                final busy = _downloadingId == key;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: busy ? null : () => _handleDownload(att),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: cs.outline),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.description_outlined, color: cs.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  att.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Сохранится как: $formatted',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Icon(Icons.download_rounded, color: cs.primary),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
            if (tests.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Text(
                    'ТЕСТЫ ЦДЗ',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 0.7,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () async {
                      await widget.ctrl.refreshLessonLrs(_lesson);
                      final list = widget.ctrl.lessonsForDate(_lesson.date);
                      LessonItem? updated;
                      for (final item in list) {
                        if (item.id == _lesson.id) {
                          updated = item;
                          break;
                        }
                      }
                      if (updated != null && mounted) {
                        setState(() => _lesson = updated!);
                      }
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Обновить баллы', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              ...tests.map((mat) {
                final lrs = _lesson.lrsResults[mat.lookupKey] ?? _lesson.lrsResults[mat.id];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _CdzCard(
                    material: mat,
                    lrs: lrs,
                    isTest: true,
                    onTap: () => openCdzMaterial(
                      context,
                      widget.ctrl,
                      material: mat,
                      homeworkEntryId: _lesson.homeworkEntryId,
                      lessonToRefreshLrs: _lesson,
                    ),
                  ),
                );
              }),
            ],
            if (materials.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                'УЧЕБНЫЕ МАТЕРИАЛЫ',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.7,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              ...materials.map(
                (mat) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _CdzCard(
                    material: mat,
                    isTest: false,
                    onTap: () => openCdzMaterial(
                      context,
                      widget.ctrl,
                      material: mat,
                      homeworkEntryId: _lesson.homeworkEntryId,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CdzCard extends StatelessWidget {
  final CdzMaterial material;
  final LrsResult? lrs;
  final bool isTest;
  final VoidCallback onTap;

  const _CdzCard({
    required this.material,
    this.lrs,
    required this.isTest,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = isTest ? cs.secondary : cs.primary;
    final pct = lrs?.percent;
    Color lrsColor = Colors.amber;
    if (lrs != null && lrs!.isCompleted && pct != null) {
      if (pct >= 75) {
        lrsColor = const Color(0xFF10B981);
      } else if (pct >= 50) {
        lrsColor = Colors.amber;
      } else {
        lrsColor = cs.error;
      }
    }

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tint.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(
              isTest
                  ? (lrs?.isCompleted == true ? Icons.replay_rounded : Icons.play_arrow_rounded)
                  : Icons.menu_book_rounded,
              color: tint,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    material.title,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                  if (lrs != null) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: lrsColor.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${lrs!.isCompleted ? '✓' : '⏳'} ${lrs!.badgeText}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: lrsColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: tint),
          ],
        ),
      ),
    );
  }
}

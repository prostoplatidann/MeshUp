import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import 'cdz_browser_sheet.dart';
import 'clickable_homework_text.dart';
import 'mark_badge.dart';
import 'mark_detail_sheet.dart';
import 'pinned_materials_widgets.dart';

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
    final controlLabel = _lesson.controlBadgeLabel;

    final teacherDisplay = _lesson.teacherName.isEmpty
        ? ''
        : MeshUpFilenameFormatter.formatTeacher(
            _lesson.teacherName,
            settings.teacherFormat,
          );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.74,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (_, scrollCtrl) {
        return ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
          children: [
            Center(
              child: Container(
                width: 38,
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
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          MeshDateUtils.formatRuDate(_lesson.date),
                          if (_lesson.startTime.isNotEmpty)
                            '${_lesson.startTime}–${_lesson.endTime}',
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
                  _StatusBadge(label: 'Отменён', color: cs.error)
                else if (_lesson.isMissed)
                  const _StatusBadge(label: 'Пропуск', color: MeshTheme.markThree),
              ],
            ),
            if (controlLabel != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: _StatusBadge(label: controlLabel, color: cs.error),
              ),
            ],
            if (_loadingDetails) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(minHeight: 2),
            ],
            if (_lesson.linkToJoin.isNotEmpty) ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () => launchExternalUrl(context, _lesson.linkToJoin),
                icon: const Icon(Icons.videocam_rounded, size: 18),
                label: const Text('Подключиться к онлайн-уроку'),
              ),
            ],
            if (_lesson.address.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _lesson.address,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (teacherDisplay.isNotEmpty) ...[
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _handleTeacherTap(_lesson.teacherName),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: _lesson.isReplacement
                        ? MeshTheme.markThree.withValues(alpha: 0.13)
                        : cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _lesson.isReplacement
                          ? MeshTheme.markThree.withValues(alpha: 0.45)
                          : cs.outline,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _lesson.isReplacement
                            ? Icons.swap_horiz_rounded
                            : Icons.person_outline_rounded,
                        size: 18,
                        color: _lesson.isReplacement
                            ? MeshTheme.markThree
                            : cs.primary,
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
            ],
            if (_lesson.lessonTopic.isNotEmpty) ...[
              const SizedBox(height: 16),
              const _SheetLabel('ТЕМА УРОКА'),
              const SizedBox(height: 6),
              Text(
                _lesson.lessonTopic,
                style:
                    const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
              ),
              if (_lesson.egeTasks.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Задания ГИА/ЕГЭ: ${_lesson.egeTasks.join(', ')}',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ],
            if (_lesson.marks.isNotEmpty) ...[
              const SizedBox(height: 16),
              const _SheetLabel('ОЦЕНКИ ЗА УРОК'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _lesson.marks
                    .map(
                      (m) => MarkTileBadge(
                        mark: m,
                        settings: settings,
                        size: 42,
                        onTap: () =>
                            showMarkDetailSheet(context, widget.ctrl, m),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                const _SheetLabel('ДОМАШНЕЕ ЗАДАНИЕ'),
                const Spacer(),
                if (_lesson.homeworkEntryStudentId != null)
                  FilterChip(
                    selected: _lesson.homeworkDone,
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      _lesson.homeworkDone ? 'Выполнено' : 'Отметить',
                      style: const TextStyle(fontSize: 12),
                    ),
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
              const _SheetLabel('ПРИКРЕПЛЁННЫЕ ФАЙЛЫ'),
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
                                if (formatted != att.name) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Сохранится как: $formatted',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (!_lesson.isExtraEvent)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: widget.ctrl.isAttachmentPinned(
                                subject: _lesson.subjectName,
                                attachment: att,
                              )
                                  ? 'Открепить от предмета'
                                  : 'Закрепить для предмета «${_lesson.subjectName}»',
                              icon: Icon(
                                widget.ctrl.isAttachmentPinned(
                                  subject: _lesson.subjectName,
                                  attachment: att,
                                )
                                    ? Icons.push_pin_rounded
                                    : Icons.push_pin_outlined,
                                size: 19,
                                color: widget.ctrl.isAttachmentPinned(
                                  subject: _lesson.subjectName,
                                  attachment: att,
                                )
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                              onPressed: () async {
                                await handlePinAttachmentTap(
                                  context,
                                  widget.ctrl,
                                  attachment: att,
                                  subject: _lesson.subjectName,
                                  teacher: _lesson.teacherName,
                                  sourceDateIso: _lesson.date,
                                );
                                if (mounted) setState(() {});
                              },
                            ),
                          const SizedBox(width: 4),
                          busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(Icons.download_rounded, color: cs.primary),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
            if (!_lesson.isExtraEvent &&
                widget.ctrl
                    .pinnedMaterialsForSubject(_lesson.subjectName)
                    .isNotEmpty) ...[
              const SizedBox(height: 10),
              ListenableBuilder(
                listenable: widget.ctrl,
                builder: (_, __) => PinnedMaterialsDropdown(
                  ctrl: widget.ctrl,
                  subject: _lesson.subjectName,
                ),
              ),
            ],
            if (tests.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  const _SheetLabel('ТЕСТЫ ЦДЗ (ДЛЯ ВЫПОЛНЕНИЯ)'),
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
                    icon: const Icon(Icons.refresh_rounded, size: 15),
                    label: const Text(
                      'Баллы',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              ...tests.map((mat) {
                final lrs = _lesson.lrsResults[mat.lookupKey] ??
                    _lesson.lrsResults[mat.id];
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
                      homeworkEntryId:
                          mat.homeworkEntryId ?? _lesson.homeworkEntryId,
                      lessonToRefreshLrs: _lesson,
                    ),
                  ),
                );
              }),
            ],
            if (materials.isNotEmpty) ...[
              const SizedBox(height: 14),
              const _SheetLabel('МАТЕРИАЛЫ ДЛЯ ИЗУЧЕНИЯ'),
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
                      homeworkEntryId:
                          mat.homeworkEntryId ?? _lesson.homeworkEntryId,
                      lessonToRefreshLrs: _lesson,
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

class _SheetLabel extends StatelessWidget {
  final String text;

  const _SheetLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        letterSpacing: 0.7,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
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
    final tint = isTest ? cs.primary : cs.secondary;
    final pct = lrs?.percent;
    Color lrsColor = MeshTheme.markThree;
    if (lrs != null && lrs!.isCompleted && pct != null) {
      if (pct >= 75) {
        lrsColor = MeshTheme.markFive;
      } else if (pct >= 50) {
        lrsColor = MeshTheme.markThree;
      } else {
        lrsColor = MeshTheme.markTwo;
      }
    }

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tint.withValues(alpha: 0.32)),
        ),
        child: Row(
          children: [
            Icon(
              isTest
                  ? (lrs?.isCompleted == true
                      ? Icons.replay_rounded
                      : Icons.play_arrow_rounded)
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
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  if (material.typeName.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      material.typeName,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (lrs != null) ...[
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: lrsColor.withValues(alpha: 0.16),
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

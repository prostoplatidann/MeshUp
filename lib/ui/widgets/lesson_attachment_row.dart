import 'package:flutter/material.dart';

import '../../core/models/mesh_models.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import 'pinned_materials_widgets.dart';
import '../../features/local_reader/reader.dart';
import '../../features/local_reader/reader_model.dart';

/// One download target for an attachment, whether opened from a lesson or
/// homework. Pinning changes the subject's shelf and is a separate action.
class LessonAttachmentRow extends StatefulWidget {
  final AppController ctrl;
  final LessonAttachment attachment;
  final String subject, teacher, dateIso;
  final bool canPin;

  const LessonAttachmentRow({
    super.key,
    required this.ctrl,
    required this.attachment,
    required this.subject,
    required this.teacher,
    required this.dateIso,
    this.canPin = true,
  });

  @override
  State<LessonAttachmentRow> createState() => _LessonAttachmentRowState();
}

class _LessonAttachmentRowState extends State<LessonAttachmentRow> {
  bool _busy = false;

  Future<void> _download() async {
    if (_busy) return;
    final ctrl = widget.ctrl;
    if (readerAttachmentFormat(widget.attachment.name) != null) {
      await openReaderAttachmentWithChoice(
        context,
        ctrl,
        attachment: widget.attachment,
        onLoading: (value) {
          if (mounted) setState(() => _busy = value);
        },
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await ctrl.downloadAttachment(
        widget.attachment,
        subject: widget.subject,
        teacher: widget.teacher,
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        SnackBar(content: Text('Сохранено: ${result.displayPath}')),
      );
      final path = result.shareFallbackPath;
      // A MediaStore content URI has already been saved to Downloads. It is
      // not a filesystem path suitable for XFile. Only hand off a real file.
      if (!result.opened && path != null && path.startsWith('/')) {
        await ctrl.shareLocalFile(path, result.formattedName);
      }
    } catch (e) {
      if (mounted)
        showAppSnackBar(
          context,
          SnackBar(content: Text('Не удалось открыть вложение: $e')),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final att = widget.attachment;
    final readable = readerAttachmentFormat(att.name) != null;
    final formatted = MeshUpFilenameFormatter.formatDownloadName(
      att.name,
      FilenameMeta(subject: widget.subject, teacher: widget.teacher),
      ctrl.settings.filename,
    );
    final pinned = ctrl.isAttachmentPinned(
      subject: widget.subject,
      attachment: att,
    );
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      tileColor: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: _busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              readable ? Icons.menu_book_outlined : Icons.download_rounded,
              color: cs.primary,
            ),
      title: Text(att.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: readable
          ? const Text('Выбрать способ чтения')
          : formatted == att.name
              ? null
              : Text(
                  'Сохранится как: $formatted',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
      onTap: _busy ? null : _download,
      trailing: widget.canPin
          ? IconButton(
              tooltip:
                  pinned ? 'Открепить от предмета' : 'Закрепить для предмета',
              icon: Icon(
                pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                color: pinned ? cs.primary : null,
              ),
              onPressed: () async {
                await handlePinAttachmentTap(
                  context,
                  ctrl,
                  attachment: att,
                  subject: widget.subject,
                  teacher: widget.teacher,
                  sourceDateIso: widget.dateIso,
                );
                if (mounted) setState(() {});
              },
            )
          : null,
    );
  }
}

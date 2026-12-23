import '../../features/local_reader/reader.dart';
import '../../features/local_reader/reader_model.dart';
import '../../features/local_reader/reader_store.dart';
import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/models/pinned_material.dart';
import '../../core/utils/app_snack_bar.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';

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
  final isReader=readerAttachmentFormat(attachment.name)!=null;
  final readerTicket=isReader?ctrl.readerAttachmentTicket:null;
  final readerOwner=isReader?readerOwnerForSession(ctrl.session):null;
  if(isReader && (readerTicket==null || readerOwner==null)) return;
  final existing = ctrl.findPinnedAttachment(
    subject: subject,
    attachment: attachment,
  );
  if (existing != null) {
    final removed = await ctrl.unpinMaterial(existing.id);
    if (!removed) {
      if (context.mounted) showAppMessage(context, 'Не удалось удалить закрытую копию. Повторите.');
      return;
    }
    if (context.mounted) {
      showAppSnackBarOn(messenger,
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
              'на всех уроках предмета «$subject». Офлайн-копия останется в закрытом кэше приложения, '
              'не в «Загрузках». Открепление и выход удаляют её.',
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
  if(isReader && (readerTicket!=ctrl.readerAttachmentTicket || readerOwner!=readerOwnerForSession(ctrl.session))) return;

  final pinned = await ctrl.pinAttachment(
    attachment,
    subject: subject,
    teacher: teacher,
    sourceDateIso: sourceDateIso,
    customTitle: chosenTitle.isNotEmpty ? chosenTitle : attachment.name,
  );
  if (context.mounted) {
    showAppSnackBarOn(messenger,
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
  if(pinnedReaderFormat(item)!=null){
    await openReaderAttachmentWithChoice(context,ctrl,pinned:item);
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  replaceAppSnackBarOn(messenger,
    SnackBar(
      content: Text('Открываем «${item.title}»...'),
      duration: const Duration(seconds: 2),
    ),
    dedupeKey: 'open-pinned:${item.id}',
  );
  try {
    final res = await ctrl.openPinnedMaterial(item);
    if (!context.mounted) return;
    if (!res.opened) {
      replaceAppSnackBarOn(messenger,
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
    replaceAppSnackBarOn(messenger,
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
                if (action == 'rename') {
                  await promptRenamePinnedMaterial(context, ctrl, item);
                } else if (action == 'unpin') {
                  final removed = await ctrl.unpinMaterial(item.id);
                  if (!removed) {
                    if (context.mounted) showAppMessage(context, 'Не удалось удалить закрытую копию. Повторите.');
                    return;
                  }
                  if (context.mounted) {
                    showAppSnackBar(context,
                      SnackBar(
                        content: Text('Откреплено: ${item.title}'),
                      ),
                      dedupeKey: 'unpin:${item.id}',
                    );
                  }
                }
              },
              itemBuilder: (_) => const [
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

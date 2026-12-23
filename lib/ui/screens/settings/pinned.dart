part of '../settings_v15_pages.dart';

// ============================================================================
// 3. SUBJECT PINNED FILES MANAGER PAGE (Item #1)
// ============================================================================

class PinnedMaterialsManagerPage extends StatelessWidget {
  final AppController ctrl;

  const PinnedMaterialsManagerPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final all = ctrl.pinnedMaterials;
        final grouped = <String, List<PinnedMaterial>>{};
        for (final item in all) {
          grouped.putIfAbsent(item.subjectName, () => []).add(item);
        }
        final subjectNames = grouped.keys.toList()..sort();

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Закреплённые файлы',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile(
                  title: const Text(
                    'Показывать «Закреплённые файлы» в карточках',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: const Text(
                    'Выпадающий список методических файлов только для текущего предмета '
                    '(в шторке деталей урока доступен всегда)',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: s.showPinnedFilesOnCard,
                  onChanged: (v) => ctrl.updateSettings(
                    s.copyWith(showPinnedFilesOnCard: v),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Копии из старых версий могут остаться в «Загрузки → МЭШап → Закрепленные». '
                    'Если они больше не нужны, удалите их в файловом менеджере.'),
              ),
              if (all.isEmpty) ...[
                const SizedBox(height: 40),
                Icon(
                  Icons.push_pin_outlined,
                  size: 48,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Пока нет закреплённых файлов',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Нажмите на иконку булавки рядом с любым файлом урока или ДЗ '
                    '(например, PDF-учебником по Алгебре) — он появится на всех '
                    'будущих уроках именно этого предмета.',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ),
              ] else ...[
                for (final subj in subjectNames) ...[
                  _SectionCap(subj.toUpperCase()),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: List.generate(grouped[subj]!.length, (i) {
                        final m = grouped[subj]![i];
                        final dateStr = m.sourceDateIso.isNotEmpty
                            ? MeshDateUtils.formatDayMonthShort(m.sourceDateIso)
                            : '';
                        return Column(
                          children: [
                            if (i > 0)
                              Divider(height: 1, color: cs.outlineVariant),
                            ListTile(
                              onTap: () => openPinnedMaterialWithFeedback(
                                context,
                                ctrl,
                                m,
                              ),
                              leading: Container(
                                width: 38,
                                height: 38,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  m.extensionBadge,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                              title: Text(
                                m.title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  if (dateStr.isNotEmpty) 'Урок от $dateStr',
                                  if (m.hasOfflineCopy) 'Офлайн-копия сохранена',
                                ].join(' · '),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Переименовать',
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => promptRenamePinnedMaterial(
                                      context,
                                      ctrl,
                                      m,
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Открепить',
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 19,
                                      color: cs.error,
                                    ),
                                    onPressed: () async {
                                      if (!await ctrl.unpinMaterial(m.id) && context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                          content: Text('Не удалось удалить закрытую копию. Повторите.')));
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

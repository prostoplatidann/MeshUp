part of '../settings_v15_pages.dart';

// ============================================================================
// 4. OPTIONAL MESH SUBSYSTEMS HUB — ALL DISABLED BY DEFAULT (Item #7)
// ============================================================================

class OptionalMeshExtrasPage extends StatelessWidget {
  final AppController ctrl;

  const OptionalMeshExtrasPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final activeCount = s.enabledOptionalMeshCount;
        final extras = SchoolTileId.values
            .where((t) => t.isOptionalMeshExtra)
            .toList(growable: false);

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Доп. разделы МЭШ',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            actions: [
              if (activeCount > 0)
                TextButton(
                  onPressed: ctrl.disableAllOptionalMeshFeatures,
                  child: const Text('Скрыть все'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  'Открой раздел прямо здесь. Чтобы закрепить ярлык, выбери вкладку рядом с названием.',
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
              Card(
                clipBehavior: Clip.antiAlias,
                child: WebFallbackSwitch(ctrl: ctrl),
              ),
              const _SectionCap('РАЗДЕЛЫ И ЯРЛЫКИ'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < extras.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 62,
                          endIndent: 14,
                          color: cs.outlineVariant,
                        ),
                      _ExtraShortcutRow(
                        tile: extras[i],
                        location: shortcutLocation(s, extras[i]),
                        onOpen: () =>
                            openNativeSection(context, ctrl, extras[i]),
                        onEdit: () =>
                            chooseShortcutPlacement(context, ctrl, extras[i]),
                      ),
                    ],
                  ],
                ),
              ),
              const _SectionCap('ПЛИТКИ ВО ВКЛАДКЕ «ШКОЛА»'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => showSchoolTilesCustomizerSheet(context, ctrl),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: cs.secondary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            Icons.dashboard_customize_outlined,
                            size: 19,
                            color: cs.secondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Настроить плитки «Школы»',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Добавить, убрать или изменить порядок в одном списке',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: cs.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ExtraShortcutRow extends StatelessWidget {
  final SchoolTileId tile;
  final String location;
  final VoidCallback onOpen, onEdit;

  const _ExtraShortcutRow({
    required this.tile,
    required this.location,
    required this.onOpen,
    required this.onEdit,
  });

  IconData get _icon => switch (tile) {
    SchoolTileId.classRating => Icons.leaderboard_outlined,
    SchoolTileId.finalMarks => Icons.verified_outlined,
    SchoolTileId.testAndExams => Icons.assignment_outlined,
    SchoolTileId.projectWorks => Icons.science_outlined,
    SchoolTileId.academicDebts => Icons.assignment_late_outlined,
    SchoolTileId.subjectPrograms => Icons.menu_book_outlined,
    SchoolTileId.bookFund => Icons.library_books_outlined,
    SchoolTileId.studentPortfolio => Icons.folder_shared_outlined,
    SchoolTileId.gamification => Icons.emoji_events_outlined,
    SchoolTileId.schoolNews => Icons.campaign_outlined,
    SchoolTileId.schoolEvents => Icons.event_outlined,
    SchoolTileId.yearCalendar => Icons.calendar_month_outlined,
    SchoolTileId.meshHelp => Icons.help_outline_rounded,
    _ => Icons.extension_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hidden = location == 'Скрыто';
    final placement = hidden ? 'Ярлык скрыт' : 'Ярлык: $location';
    return ListTile(
      leading: Icon(_icon, color: hidden ? cs.onSurfaceVariant : cs.primary),
      title: Text(tile.title),
      subtitle: Text('${tile.subtitle}\n$placement'),
      onTap: onOpen,
      trailing: IconButton(
        tooltip: 'Размещение ярлыка «${tile.title}»',
        onPressed: onEdit,
        icon: const Icon(Icons.edit_location_alt_outlined),
      ),
    );
  }
}

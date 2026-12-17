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
                  child: const Text('Выкл. всё'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: cs.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          color: cs.primary,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Все второстепенные функции МЭШ (рейтинг, портфолио, геймификация, книжный фонд, '
                          'новости и др.) по умолчанию выключены, чтобы не захламлять дневник. '
                          'Включайте только то, что нужно лично вам.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                clipBehavior: Clip.antiAlias,
                child: WebFallbackSwitch(ctrl: ctrl),
              ),
              const _SectionCap('ГДЕ ПОКАЗЫВАТЬ ЯРЛЫКИ'),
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
                        onTap: () => chooseShortcutPlacement(
                            context, ctrl, extras[i]),
                      ),
                    ],
                  ],
                ),
              ),
              const _SectionCap('ПЛИТКИ ВО ВКЛАДКЕ «ШКОЛА»'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () =>
                      showSchoolTilesCustomizerSheet(context, ctrl),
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
  final VoidCallback onTap;

  const _ExtraShortcutRow({
    required this.tile,
    required this.location,
    required this.onTap,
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
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: hidden
                    ? cs.surfaceContainerHigh
                    : cs.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                _icon,
                size: 19,
                color: hidden ? cs.onSurfaceVariant : cs.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tile.title,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    location,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: hidden ? FontWeight.w500 : FontWeight.w600,
                      color: cs.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.edit_location_alt_outlined,
              size: 19,
              color: cs.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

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
                      Icon(
                        Icons.tune_rounded,
                        color: cs.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Все второстепенные функции МЭШ (рейтинг, портфолио, геймификация, книжный фонд, '
                          'новости и др.) по умолчанию выключены, чтобы не захламлять дневник. '
                          'Включайте только то, что нужно лично вам.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.38,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              WebFallbackSwitch(ctrl: ctrl),
              const _SectionCap('ГДЕ ПОКАЗЫВАТЬ ЯРЛЫКИ'),
              Card(child:Column(children:[for(final t in SchoolTileId.values.where((t)=>t.isOptionalMeshExtra)) ListTile(title:Text(t.title),subtitle:Text(shortcutLocation(s,t)),trailing:const Icon(Icons.edit_location_alt_outlined),onTap:()=>chooseShortcutPlacement(context,ctrl,t))])),
              const _SectionCap('ПЛИТКИ ВО ВКЛАДКЕ «ШКОЛА»'),
              Card(
                  child: ListTile(
                      leading: const Icon(Icons.dashboard_customize_outlined),
                      title: const Text('Настроить плитки «Школы»'),
                      subtitle: const Text(
                          'Добавить, убрать или изменить порядок в одном списке'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () =>
                          showSchoolTilesCustomizerSheet(context, ctrl))),
            ],
          ),
        );
      },
    );
  }
}

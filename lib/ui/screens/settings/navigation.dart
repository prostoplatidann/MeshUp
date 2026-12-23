part of '../settings_screen.dart';

// ============================================================================
// NAVIGATION BAR & AFTER-SCHOOL CUSTOMIZATION PAGE
// ============================================================================

class NavigationCustomizationPage extends StatelessWidget {
  final AppController ctrl;

  const NavigationCustomizationPage({super.key, required this.ctrl});

  bool _sameList(List<NavTabId> a, List<NavTabId> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final activeTabs = s.navTabs;
        final inactiveTabs =
            NavTabId.values.where((t) => !activeTabs.contains(t)).toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Нижняя панель и разделы',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Live preview of bottom NavigationBar
              const _GroupCaption('ПРЕДПРОСМОТР НИЖНЕЙ ПАНЕЛИ'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: Row(
                    children: List.generate(activeTabs.length, (i) {
                      final tab = activeTabs[i];
                      final meta = navTabMeta(tab);
                      final selected = i == 0;
                      return Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: activeTabs.length > 5 ? 5 : 12,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? cs.primaryContainer
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                selected ? meta.selectedIcon : meta.icon,
                                size: 20,
                                color:
                                    selected ? cs.primary : cs.onSurfaceVariant,
                              ),
                            ),
                            if (s.showNavLabels || selected) ...[
                              const SizedBox(height: 4),
                              Text(
                                meta.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected
                                      ? cs.primary
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                  ),
                ),
              ),

              // Quick layout presets
              const _GroupCaption('ГОТОВЫЕ НАБОРЫ'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _SelectChip(
                        label: 'Как в МЭШ (5)',
                        selected:
                            _sameList(activeTabs, AppSettings.defaultNavTabs),
                        onTap: () =>
                            ctrl.applyNavPreset(AppSettings.defaultNavTabs),
                      ),
                      _SelectChip(
                        label: 'С событиями (5)',
                        selected: _sameList(
                          activeTabs,
                          AppSettings.eventsPresetNavTabs,
                        ),
                        onTap: () => ctrl.applyNavPreset(
                          AppSettings.eventsPresetNavTabs,
                        ),
                      ),
                      _SelectChip(
                        label: 'Все ${NavTabId.values.length} вкладок',
                        selected: _sameList(activeTabs, NavTabId.values),
                        onTap: () => ctrl.applyNavPreset(NavTabId.values),
                      ),
                      _SelectChip(
                        label: 'Минимализм (3)',
                        selected: _sameList(
                          activeTabs,
                          AppSettings.compactPresetNavTabs,
                        ),
                        onTap: () => ctrl.applyNavPreset(
                          AppSettings.compactPresetNavTabs,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Active tabs with reorder & remove buttons
              _GroupCaption('НА НИЖНЕЙ ПАНЕЛИ (${activeTabs.length})'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: List.generate(activeTabs.length, (i) {
                    final tab = activeTabs[i];
                    final meta = navTabMeta(tab);
                    final isLocked =
                        tab == NavTabId.profile || activeTabs.length <= 2;

                    return Column(
                      children: [
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 54,
                            color: cs.outlineVariant,
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  meta.selectedIcon,
                                  size: 18,
                                  color: cs.primary,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      meta.label,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      tab == NavTabId.profile
                                          ? 'Всегда включён для доступа к настройкам'
                                          : meta.description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Сдвинуть левее',
                                icon: const Icon(
                                  Icons.keyboard_arrow_up_rounded,
                                  size: 21,
                                ),
                                onPressed:
                                    i > 0 ? () => ctrl.moveNavTab(i, -1) : null,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Сдвинуть правее',
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 21,
                                ),
                                onPressed: i < activeTabs.length - 1
                                    ? () => ctrl.moveNavTab(i, 1)
                                    : null,
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: tab == NavTabId.profile
                                    ? 'Профиль нельзя скрыть'
                                    : 'Убрать с панели',
                                icon: Icon(
                                  tab == NavTabId.profile
                                      ? Icons.lock_outline_rounded
                                      : Icons.remove_circle_outline_rounded,
                                  size: 20,
                                  color: isLocked
                                      ? cs.onSurfaceVariant
                                          .withValues(alpha: 0.4)
                                      : cs.error,
                                ),
                                onPressed: isLocked
                                    ? null
                                    : () => ctrl.setNavTabEnabled(tab, false),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),

              // Inactive tabs available to add
              if (inactiveTabs.isNotEmpty) ...[
                const _GroupCaption('ДОСТУПНО ДЛЯ ДОБАВЛЕНИЯ'),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: List.generate(inactiveTabs.length, (i) {
                      final tab = inactiveTabs[i];
                      final meta = navTabMeta(tab);
                      return Column(
                        children: [
                          if (i > 0)
                            Divider(
                              height: 1,
                              indent: 54,
                              color: cs.outlineVariant,
                            ),
                          ListTile(
                            leading: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                meta.icon,
                                size: 18,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            title: Text(
                              meta.label,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              meta.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              onPressed: () => ctrl.setNavTabEnabled(tab, true),
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: const Text(
                                'Добавить',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ],

              const _GroupCaption('ПОДПИСИ ВКЛАДОК'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Подписи всех вкладок снизу'),
                      subtitle: const Text(
                        'Если выключить — подписана только выбранная вкладка',
                      ),
                      value: s.showNavLabels,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showNavLabels: v)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

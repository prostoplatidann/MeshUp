part of '../settings_screen.dart';

// ============================================================================
// 7. OFFLINE CACHE & SYNC PAGE
// ============================================================================

class OfflineCachePage extends StatelessWidget {
  final AppController ctrl;

  const OfflineCachePage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final synced = ctrl.lastSyncedAt;
        final offline = ctrl.isOfflineBanner;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Офлайн-кэш и данные',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Status card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: (offline
                                  ? MeshTheme.markThree
                                  : MeshTheme.markFive)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          offline
                              ? Icons.cloud_off_rounded
                              : Icons.cloud_done_rounded,
                          color: offline
                              ? MeshTheme.markThree
                              : MeshTheme.markFive,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ctrl.isDemo
                                  ? 'Демонстрационный режим'
                                  : (offline
                                      ? 'Сейчас нет интернета (офлайн)'
                                      : 'Офлайн-кэш готов к работе'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ctrl.isDemo
                                  ? 'После входа через mos.ru дневник автоматически сохраняется для работы без сети.'
                                  : (synced != null
                                      ? 'Данные актуальны на ${MeshDateUtils.formatActualAsOf(synced)}'
                                      : 'Выполните синхронизацию, чтобы сохранить дневник на устройстве'),
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const _GroupCaption('СОХРАНЕНО НА УСТРОЙСТВЕ'),
              Card(
                child: Column(
                  children: [
                    _InfoRow(
                      label: 'Расписание',
                      value:
                          '${MeshDateUtils.pluralDays(ctrl.cachedDaysCount)} (${MeshDateUtils.pluralLessons(ctrl.cachedLessonsCount)})',
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Домашние задания',
                      value: MeshDateUtils.pluralTasks(ctrl.homeworks.length),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Оценки',
                      value: MeshDateUtils.pluralSubjects(ctrl.subjects.length),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Меню столовой',
                      value: MeshDateUtils.pluralDays(ctrl.cachedMealDaysCount),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Размер кэша',
                      value: MeshDateUtils.formatBytesRu(ctrl.cacheSizeBytes),
                    ),
                  ],
                ),
              ),

              const _GroupCaption('УПРАВЛЕНИЕ КЭШЕМ'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Автоматический офлайн-кэш'),
                      subtitle: const Text(
                        'Зашифрованный снимок дневника на устройстве. При отключении он удаляется. После 30 дней без сохранения понадобится обновление.',
                      ),
                      value: s.offlineCacheEnabled,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(offlineCacheEnabled: v),
                      ),
                    ),
                    if (!ctrl.isDemo) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        enabled: !ctrl.isPreloadingCache && !ctrl.isLoading,
                        leading: ctrl.isPreloadingCache
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2.2),
                              )
                            : Icon(
                                Icons.download_for_offline_outlined,
                                color: cs.primary,
                              ),
                        title: Text(
                          ctrl.isPreloadingCache
                              ? 'Загружаем данные для офлайна…'
                              : 'Обновить и скачать на 2 недели',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Сохранит текущую и следующую неделю, учителей, ДЗ, оценки и меню',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final ok = await ctrl.preloadOfflineTwoWeeks();
                          showAppSnackBarOn(messenger,
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Офлайн-кэш обновлён на 2 недели вперёд'
                                    : 'Не удалось обновить кэш — проверьте интернет',
                              ),
                            ),
                          );
                        },
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.delete_outline_rounded,
                          color: cs.error,
                        ),
                        title: Text(
                          'Очистить офлайн-кэш',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: cs.error,
                          ),
                        ),
                        subtitle: const Text(
                          'Удалит сохранённую копию с диска, не выходя из аккаунта',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await ctrl.clearOfflineCache();
                          showAppSnackBarOn(messenger,
                            const SnackBar(
                              content: Text('Офлайн-кэш очищен'),
                            ),
                          );
                        },
                      ),
                    ],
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

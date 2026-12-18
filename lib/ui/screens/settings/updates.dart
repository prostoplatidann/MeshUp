part of '../settings_screen.dart';

// ============================================================================
// GITHUB RELEASES AUTO-UPDATER STUB PAGE
// ============================================================================

class AppUpdatesPage extends StatefulWidget {
  final AppController ctrl;

  const AppUpdatesPage({super.key, required this.ctrl});

  @override
  State<AppUpdatesPage> createState() => _AppUpdatesPageState();
}

class _AppUpdatesPageState extends State<AppUpdatesPage> {
  bool _checking = false;

  String _statusPillLabel(UpdateCheckResult? last) {
    if (last == null) return 'Не проверялось';
    switch (last.status) {
      case UpdateCheckStatus.upToDate:
        return 'Актуально';
      case UpdateCheckStatus.updateAvailable:
        return 'Есть обновление';
      case UpdateCheckStatus.error:
        return 'Ошибка';
      case UpdateCheckStatus.notConfigured:
        return 'Заглушка';
    }
  }

  Color _statusPillColor(BuildContext context, UpdateCheckResult? last) {
    if (last == null) return MeshTheme.markThree;
    switch (last.status) {
      case UpdateCheckStatus.upToDate:
        return MeshTheme.markFive;
      case UpdateCheckStatus.updateAvailable:
        return Theme.of(context).colorScheme.primary;
      case UpdateCheckStatus.error:
        return MeshTheme.markTwo;
      case UpdateCheckStatus.notConfigured:
        return MeshTheme.markThree;
    }
  }

  // Only ever opens https:// links pinned to the GitHub release page or to
  // the APK asset on GitHub — nothing user-controlled, no other host.
  Future<void> _launchExternal(BuildContext context, String? url) async {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.path.isEmpty) {
      _showSnack(context, 'Ссылка недоступна — попробуйте позже.');
      return;
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!context.mounted) return;
      if (!ok) _showSnack(context, 'Не удалось открыть ссылку.');
    } catch (_) {
      if (!context.mounted) return;
      _showSnack(context, 'Не удалось открыть ссылку.');
    }
  }

  void _showSnack(BuildContext context, String message) {
    if (!mounted) return;
    replaceAppSnackBar(context, SnackBar(content: Text(message)));
  }

  Widget _buildUpdateAvailableCard(
    ColorScheme cs,
    GitHubReleaseInfo release,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.system_update_alt_rounded,
                      color: cs.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Доступна новая версия',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'МЭШап ${release.version} · ${release.tagName}',
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (release.releaseNotes.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Что нового',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 170),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceVariant,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      release.releaseNotes,
                      style: TextStyle(fontSize: 12.5, height: 1.45),
                    ),
                  ),
                ),
              ],
              if (release.sha256Checksum != null) ...[
                const SizedBox(height: 12),
                _InfoRow(
                  label: 'Контрольная сумма SHA-256',
                  value: release.sha256Checksum!,
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _launchExternal(
                    context,
                    release.apkDownloadUrl,
                  ),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text('Скачать APK (${release.version})'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () =>
                      _launchExternal(context, release.htmlUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('Открыть страницу релиза'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runCheck() async {
    setState(() => _checking = true);
    await widget.ctrl.checkForAppUpdates();
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = widget.ctrl.settings;
        final last = widget.ctrl.lastUpdateCheck;
        final configured = AppUpdaterService.isRepositoryConfigured;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Обновления приложения',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              Icons.system_update_rounded,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'МЭШап ${AppUpdaterService.currentVersion}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Сборка ${AppUpdaterService.currentBuildNumber} · Android APK',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _StatusPill(
                            label: _statusPillLabel(last),
                            color: _statusPillColor(context, last),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        last?.message ??
                            'Приложение проверяет GitHub Releases и предложит загрузить новую версию, когда она выйдет.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                          height: 1.38,
                        ),
                      ),
                      if (last != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Проверено: ${MeshDateUtils.formatActualAsOf(last.checkedAt)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: cs.primary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: _checking ? null : _runCheck,
                          icon: _checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Проверить обновления'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (last?.status == UpdateCheckStatus.updateAvailable &&
                  last?.release != null)
                _buildUpdateAvailableCard(cs, last!.release!),

              const _GroupCaption('ПАРАМЕТРЫ АВТООБНОВЛЕНИЯ'),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      title: const Text('Проверять обновления автоматически'),
                      subtitle: const Text(
                        'Уведомлять о выходе новой версии в GitHub Releases',
                      ),
                      value: s.autoCheckUpdates,
                      onChanged: (v) => widget.ctrl.updateSettings(
                        s.copyWith(autoCheckUpdates: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Канал обновлений',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              _SelectChip(
                                label: 'Стабильный',
                                selected: s.updateChannel == 'stable',
                                onTap: () => widget.ctrl.updateSettings(
                                  s.copyWith(updateChannel: 'stable'),
                                ),
                              ),
                              _SelectChip(
                                label: 'Бета (тестовые сборки)',
                                selected: s.updateChannel == 'beta',
                                onTap: () => widget.ctrl.updateSettings(
                                  s.copyWith(updateChannel: 'beta'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    _InfoRow(
                      label: 'Источник релизов',
                      value: configured
                          ? 'github.com/${AppUpdaterService.publicGitHubRepo}'
                          : 'Публичный GitHub (не задан)',
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    const _InfoRow(
                      label: 'Проверка целостности',
                      value: 'HTTPS + SHA-256 + подпись APK',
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

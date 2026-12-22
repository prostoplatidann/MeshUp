part of '../settings_screen.dart';

// ============================================================================
// GITHUB RELEASES AUTO-UPDATER PAGE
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
              if (release.displayNotes.isNotEmpty) ...[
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
                      release.displayNotes,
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
              ApkUpdateButton(
                  key: ValueKey((release.apkDownloadUrl, release.sha256Checksum)),
                  release: release),
            ],
          ),
        ),
      ),
    );
  }

  Timer? _cooldownTimer;

  int get _cooldownSeconds =>
      (widget.ctrl.manualUpdateCheckCooldown.inMilliseconds / 1000).ceil();

  @override
  void initState() {
    super.initState();
    _trackCooldown();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _trackCooldown() {
    _cooldownTimer?.cancel();
    if (_cooldownSeconds == 0) return;
    _cooldownTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      final seconds = _cooldownSeconds;
      if (seconds == 0) timer.cancel();
      if (seconds != _displayedSeconds) {
        setState(() => _displayedSeconds = seconds);
      }
    });
    _displayedSeconds = _cooldownSeconds;
  }

  int _displayedSeconds = 0;

  Future<void> _runCheck() async {
    final request = widget.ctrl.checkForAppUpdatesManually();
    setState(_trackCooldown);
    if (request == null) return;

    setState(() => _checking = true);
    try {
      await request;
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = widget.ctrl.settings;
        final last = widget.ctrl.lastUpdateCheck;
        final seconds = _cooldownSeconds;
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
                          onPressed:
                              _checking || seconds > 0 ? null : _runCheck,
                          icon: _checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.refresh_rounded, size: 18),
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Flexible(
                                  child: Text('Проверить обновления')),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 36,
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 180),
                                  child: Text(
                                    seconds > 0 ? '$seconds с' : '',
                                    key: ValueKey(seconds),
                                    semanticsLabel: seconds > 0
                                        ? 'Повторная проверка через $seconds секунд'
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (widget.ctrl.showUpdateRateLimitWarning) ...[
                        const SizedBox(height: 8),
                        Text(
                          'За последний час уже было 30 или больше проверок. '
                          'GitHub разрешает до 60 запросов в час на общий IP. '
                          'Ошибка 403 может появиться раньше 60 проверок в приложении.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (last?.status == UpdateCheckStatus.updateAvailable &&
                  last?.release != null)
                _buildUpdateAvailableCard(cs, last!.release!),
              ReleasePickerCard(
                includeBeta: s.updateChannel == 'beta',
                onBackup: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => SettingsBackupPage(ctrl: widget.ctrl),
                )),
              ),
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

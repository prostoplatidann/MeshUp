part of '../settings_screen.dart';

// ============================================================================
// 8. SESSION SECURITY PAGE
// ============================================================================

class SecuritySettingsPage extends StatelessWidget {
  final AppController ctrl;

  const SecuritySettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final sess = ctrl.session;
        final loginAt = sess?.savedAtDateTime;
        final expiresAt = sess?.jwtExpiry;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Безопасность сессии',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Security banner card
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
                          color: MeshTheme.markFive.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.shield_rounded,
                          color: MeshTheme.markFive,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Сессия защищена на уровне ОС Android',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Приложение работает напрямую с официальными серверами МЭШ '
                              'без промежуточных серверов, аналитики и рекламы.',
                              style: TextStyle(
                                fontSize: 12.5,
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

              const _GroupCaption('КАК ЗАЩИЩЁН ВАШ АККАУНТ'),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(15),
                  child: Column(
                    children: [
                      _SecurityItem(
                        icon: Icons.vpn_key_rounded,
                        title: 'Шифрование Android Keystore (AES-256-GCM)',
                        subtitle:
                            'Токен хранится в зашифрованном виде; ключ создаётся внутри защищённого хранилища Android и не экспортируется.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.https_rounded,
                        title: 'Авторизация только для дневника и API библиотеки',
                        subtitle:
                            'Дневник — school.mos.ru. Выбранные запросы к API uchebnik.mos.ru получают токен, но не cookies дневника. Публичные вложения загружаются без сессии.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.backup_outlined,
                        title: 'Запрет облачных и ADB-копий сессии',
                        subtitle:
                            'Хранилище сессии и cookies исключены из автобэкапа Google и переноса данных между устройствами.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.security_rounded,
                        title: 'Защита от перехвата трафика (MITM)',
                        subtitle:
                            'Незащищённый HTTP полностью отключён, доверяются только системные корневые сертификаты ОС.',
                      ),
                    ],
                  ),
                ),
              ),

              if (sess != null && !ctrl.isDemo) ...[
                const _GroupCaption('ТЕКУЩАЯ СЕССИЯ'),
                Card(
                  child: Column(
                    children: [
                      _InfoRow(
                        label: 'Хранилище ключа',
                        value: ctrl.isSessionStoredInKeystore
                            ? 'Android Keystore (AES-256)'
                            : 'Сохранение не подтверждено',
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      const _InfoRow(
                        label: 'Сервер авторизации',
                        value: 'school.mos.ru (HTTPS)',
                      ),
                      if (loginAt != null) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _InfoRow(
                          label: 'Вход выполнен',
                          value: MeshDateUtils.formatActualAsOf(loginAt),
                        ),
                      ],
                      if (expiresAt != null) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _InfoRow(
                          label: 'Срок действия токена',
                          value: MeshDateUtils.formatActualAsOf(expiresAt),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              const _GroupCaption('ДОПОЛНИТЕЛЬНАЯ ЗАЩИТА'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Защита от скриншотов'),
                      subtitle: const Text(
                        'Блокирует снимки и запись экрана. Экран ввода ПИН защищён всегда.',
                      ),
                      value: ctrl.screenshotProtectionEnabled,
                      onChanged: (v) => ctrl.updateSettings(s.copyWith(
                        hideInRecents: v,
                        allowScreenshotsWithPin: !v,
                      )),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Текст уведомлений на экране блокировки'),
                      subtitle: const Text(
                        'Зависит от настроек уведомлений Android',
                      ),
                      value: s.showLockScreenNotificationText,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showLockScreenNotificationText: v),
                      ),
                    ),
                    if (!ctrl.isDemo) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      SwitchListTile(
                        title: const Text('Сохранять cookies встроенного браузера'),
                        subtitle: const Text(
                          'Сохраняет вход на сайтах МЭШ между открытиями браузера. Выход из МЭШапа удаляет cookies.',
                        ),
                        value: s.keepWebViewCookies,
                        onChanged: (keep) async {
                          try {
                            await ctrl.updateSettings(s.copyWith(keepWebViewCookies: keep));
                          } catch (_) {
                            if (!context.mounted) return;
                            showAppSnackBar(context, const SnackBar(
                              content: Text('Не удалось очистить cookies. Повтори очистку в настройках.'),
                            ));
                          }
                        },
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.cookie_outlined,
                          color: cs.primary,
                        ),
                        title: const Text(
                          'Очистить cookies встроенного браузера',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Удалит временные данные WebView, сохранив вход в дневник',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await ctrl.clearWebCookiesOnly();
                          showAppSnackBarOn(messenger,
                            const SnackBar(
                              content: Text(
                                'Cookies и кэш встроенного браузера очищены',
                              ),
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

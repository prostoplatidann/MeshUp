part of '../settings_screen.dart';

// ============================================================================
// APP PIN & ANDROID FINGERPRINT LOCK SETTINGS PAGE
// ============================================================================

class AppLockSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const AppLockSettingsPage({super.key, required this.ctrl});

  static const List<({int sec, String label})> _timeoutOptions = [
    (sec: 0, label: 'Сразу'),
    (sec: 30, label: '30 сек'),
    (sec: 60, label: '1 мин'),
    (sec: 300, label: '5 мин'),
  ];

  Future<void> _togglePin(BuildContext context, bool enable) async {
    if (enable) {
      final created = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => PinFlowPage(ctrl: ctrl, mode: PinFlowMode.create),
        ),
      );
      if (created == true && context.mounted) {
        showAppSnackBar(context,
          const SnackBar(content: Text('Код-пароль на вход включён')),
        );
      }
      return;
    }

    // Require verifying current PIN before disabling lock
    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PinFlowPage(ctrl: ctrl, mode: PinFlowMode.verifyOnly),
      ),
    );
    if (verified == true) {
      final removed = await ctrl.disablePin();
      if (context.mounted) {
        showAppSnackBar(context,
          SnackBar(content: Text(removed ? 'Код-пароль отключён' : 'Android не подтвердил удаление кода-пароля')),
        );
      }
    }
  }

  Future<void> _changePin(BuildContext context) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PinFlowPage(ctrl: ctrl, mode: PinFlowMode.change),
      ),
    );
    if (changed == true && context.mounted) {
      showAppSnackBar(context,
        const SnackBar(content: Text('Код-пароль успешно обновлён')),
      );
    }
  }

  Future<void> _toggleBiometric(BuildContext context, bool enable) async {
    final ok = await ctrl.toggleBiometricUnlock(enable);
    if (!context.mounted) return;
    if (enable && !ok) {
      showAppSnackBar(context,
        SnackBar(
          content: Text(
            ctrl.isBiometricSupported
                ? 'Подтверждение отпечатка отменено'
                : 'На устройстве не настроен сканер отпечатка пальца',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final enabled = ctrl.isPinEnabled;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Код-пароль и биометрия',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      secondary: Icon(
                        enabled
                            ? Icons.lock_rounded
                            : Icons.lock_open_rounded,
                        color: enabled ? MeshTheme.markFive : cs.primary,
                      ),
                      title: const Text(
                        'Защищать вход кодом-паролем',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        enabled
                            ? 'При входе в приложение запрашивается ПИН'
                            : 'Дополнительная защита дневника как в официальном МЭШ',
                      ),
                      value: enabled,
                      onChanged: (v) => _togglePin(context, v),
                    ),
                    if (enabled) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      SwitchListTile(
                        secondary: Icon(
                          Icons.fingerprint_rounded,
                          color: ctrl.isBiometricSupported
                              ? cs.primary
                              : cs.onSurfaceVariant,
                        ),
                        title: const Text('Вход по отпечатку пальца'),
                        subtitle: Text(
                          ctrl.isBiometricSupported
                              ? 'Быстрая разблокировка через системный сканер Android'
                              : 'Нужна сильная биометрия Android. Иначе используйте ПИН.',
                        ),
                        value: s.biometricUnlockEnabled &&
                            ctrl.isBiometricSupported,
                        onChanged: ctrl.isBiometricSupported
                            ? (v) => _toggleBiometric(context, v)
                            : null,
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading:
                            Icon(Icons.pin_outlined, color: cs.primary),
                        title: const Text(
                          'Изменить код-пароль',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing:
                            const Icon(Icons.chevron_right_rounded, size: 20),
                        onTap: () => _changePin(context),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Запрашивать код после сворачивания',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: _timeoutOptions.map((opt) {
                                return _SelectChip(
                                  label: opt.label,
                                  selected: s.autoLockSeconds == opt.sec,
                                  onTap: () => ctrl.updateSettings(
                                    s.copyWith(autoLockSeconds: opt.sec),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.phonelink_lock_rounded,
                          color: cs.onSurfaceVariant,
                        ),
                        title: const Text(
                          'Заблокировать приложение сейчас',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: () => ctrl.lockAppNow(),
                      ),
                    ],
                  ],
                ),
              ),

              const _GroupCaption('КАК ХРАНИТСЯ КОД-ПАРОЛЬ'),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(15),
                  child: Column(
                    children: [
                      _SecurityItem(
                        icon: Icons.enhanced_encryption_rounded,
                        title: 'Необратимый хэш PBKDF2-HMAC-SHA256',
                        subtitle:
                            'Сам ПИН-код нигде не сохраняется: вычисляется 256-битный ключ (210 000 итераций + случайная 256-битная соль), а буферы памяти сразу очищаются.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.memory_rounded,
                        title: 'Android Keystore (AES-256-GCM)',
                        subtitle:
                            'Даже хэш и соль дополнительно зашифрованы отдельным неэкспортируемым ключом Android Keystore и исключены из резервных копий. Аппаратная защита ключа зависит от устройства.',
                      ),
                      SizedBox(height: 12),
                      _SecurityItem(
                        icon: Icons.timer_outlined,
                        title: 'Защита от перебора и скрытие в недавних',
                        subtitle:
                            'Сравнение выполняется за константное время, после 5 ошибок включается нарастающая блокировка, а превью экрана скрывается (FLAG_SECURE).',
                      ),
                    ],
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

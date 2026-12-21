part of '../settings_screen.dart';

// ============================================================================
// 9. ABOUT APP PAGE
// ============================================================================

class AboutMeshUpPage extends StatelessWidget {
  final AppController ctrl;

  const AboutMeshUpPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'О приложении',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/icons/icon128.png',
                      width: 68,
                      height: 68,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'МЭШап для Android',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Версия ${AppUpdaterService.currentVersion} (сборка ${AppUpdaterService.currentBuildNumber})',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Удобный и быстрый клиент «Дневника МЭШ» с разделом «Олимпиады» '
                    '(ВсОШ, МОШ, баллы по турам, дипломы и свои напоминания), полной '
                    'кастомизацией интерфейса и нижней панели, защитой ПИН-кодом и '
                    'отпечатком пальца, офлайн-кэшем, ЦДЗ и калькулятором оценок.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (!isIosDemoOnly) ...[
            const _GroupCaption('ОБНОВЛЕНИЯ'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.cloud_download_outlined,
                      color: cs.primary,
                    ),
                    title: const Text(
                      'Проверить обновления',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Посмотреть версию на GitHub Releases и скачать APK для установки вручную',
                      style: TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded, size: 20),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => AppUpdatesPage(ctrl: ctrl),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          Center(
            child: TextButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Сбросить все настройки?'),
                    content: const Text(
                      'Все параметры оформления, расписания, оценок, питания и имён файлов вернутся к значениям по умолчанию. Вход в аккаунт сохранится.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Отмена'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Сбросить'),
                      ),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  await ctrl.resetAllSettings();
                  if (context.mounted) {
                    showAppSnackBar(context,
                      const SnackBar(
                        content:
                            Text('Все настройки сброшены по умолчанию'),
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Сбросить все настройки по умолчанию'),
            ),
          ),
        ],
      ),
    );
  }
}

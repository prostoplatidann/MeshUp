part of '../settings_v15_pages.dart';

// ============================================================================
// 5. EXPORT & IMPORT SETTINGS TO/FROM JSON FILE (Item #5)
// ============================================================================

class SettingsBackupPage extends StatefulWidget {
  final AppController ctrl;

  const SettingsBackupPage({super.key, required this.ctrl});

  @override
  State<SettingsBackupPage> createState() => _SettingsBackupPageState();
}

class _SettingsBackupPageState extends State<SettingsBackupPage> {
  bool _includeEvents = !isIosDemoOnly;
  bool _includeOlympiads = !isIosDemoOnly;
  bool _includePinned = !isIosDemoOnly;
  bool _busy = false;
  String? _lastStatus;

  Future<void> _exportIos(BuildContext buttonContext) async {
    if (_busy) return;
    final box = buttonContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    setState(() {
      _busy = true;
      _lastStatus = null;
    });
    try {
      final status = await IosSettingsFiles.export(
        widget.ctrl.buildSettingsBackup(
          includeEvents: _includeEvents,
          includeOlympiads: _includeOlympiads,
          includePinned: _includePinned,
        ),
        origin: origin,
      );
      if (!mounted) return;
      final message = switch (status) {
        ShareResultStatus.success => 'Файл передан выбранному приложению.',
        ShareResultStatus.dismissed => 'Экспорт отменён.',
        ShareResultStatus.unavailable => 'Система не подтвердила результат экспорта.',
      };
      // A share sheet cannot tell us whether the user chose Save to Files.
      if (status == ShareResultStatus.success) setState(() => _lastStatus = message);
      showAppSnackBar(context, SnackBar(content: Text(message)));
    } catch (e) {
      if (mounted) showAppSnackBar(context, SnackBar(content: Text('Ошибка экспорта: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export({required bool shareAfter}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _lastStatus = null;
    });
    try {
      final res = await widget.ctrl.exportSettingsToFile(
        includeEvents: _includeEvents,
        includeOlympiads: _includeOlympiads,
        includePinned: _includePinned,
        shareAfter: shareAfter,
      );
      if (!mounted) return;
      final msg = 'Сохранено в ${res.displayPath}';
      setState(() => _lastStatus = msg);
      showAppSnackBar(context, SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context,
        SnackBar(content: Text('Ошибка экспорта: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFromFile() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = isIosDemoOnly
          ? await IosSettingsFiles.pick()
          : await NativeBridge.pickTextFile();
      if (picked == null || !mounted) return;

      final bundle = SettingsBackupBundle.parse(picked.content);
      if (!mounted) return;

      var mergeLists = true;
      final hasAnyList = (bundle.customEvents?.isNotEmpty ?? false) ||
          (bundle.trackedOlympiads?.isNotEmpty ?? false) ||
          (bundle.pinnedMaterials?.isNotEmpty ?? false);

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) {
            final cs = Theme.of(ctx).colorScheme;
            final paletteLabel =
                MeshTheme.paletteFor(bundle.settings).label;
            return AlertDialog(
              title: const Text('Импортировать настройки?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Файл: ${picked.name}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      'Тема: $paletteLabel',
                      'Вкладок: ${bundle.settings.navTabs.length}',
                      'Плиток «Школы»: ${bundle.settings.schoolTiles.length}',
                      if (bundle.customEvents != null)
                        'Событий: ${bundle.customEvents!.length}',
                      if (bundle.trackedOlympiads != null)
                        'Олимпиад: ${bundle.trackedOlympiads!.length}',
                      if (bundle.pinnedMaterials != null)
                        'Закреплённых файлов: ${bundle.pinnedMaterials!.length}',
                    ].join('\n'),
                    style:
                        TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                  if (hasAnyList) ...[
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Объединить с текущими списками',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        mergeLists
                            ? 'Сохранит уже добавленные события и файлы'
                            : 'Полностью заменит списки данными из файла',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      value: mergeLists,
                      onChanged: (v) => setDlg(() => mergeLists = v),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Применить'),
                ),
              ],
            );
          },
        ),
      );

      if (confirmed != true || !mounted) return;
      await widget.ctrl.applySettingsBackup(bundle, mergeLists: mergeLists);
      if (!mounted) return;
      final msg = 'Настройки успешно восстановлены из «${picked.name}»';
      setState(() => _lastStatus = msg);
      showAppSnackBar(context, SnackBar(content: Text(msg)));
    } on FormatException catch (e) {
      if (!mounted) return;
      showAppSnackBar(context,
        SnackBar(content: Text('Неверный файл: ${e.message}')),
      );
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context,
        SnackBar(content: Text('Ошибка импорта: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Экспорт и импорт',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
        children: [
          const _SectionCap('ЭКСПОРТ НАСТРОЕК В ФАЙЛ'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                  child: Text(
                    'Сохраняет тему, цвета и обводку блоков, нижнюю панель, '
                    'плитки «Школы», нормы аттестации, правила имён файлов и '
                    'выбранные списки в JSON-файл.',
                    style: TextStyle(
                      fontSize: 12.8,
                      height: 1.38,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                CheckboxListTile(
                  dense: true,
                  title: Text(
                    'Личные события (${ctrl.customEvents.length})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  value: _includeEvents,
                  onChanged: (v) => setState(() => _includeEvents = v ?? true),
                ),
                CheckboxListTile(
                  dense: true,
                  title: Text(
                    'Отслеживаемые олимпиады (${ctrl.trackedOlympiads.length})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  value: _includeOlympiads,
                  onChanged: (v) =>
                      setState(() => _includeOlympiads = v ?? true),
                ),
                CheckboxListTile(
                  dense: true,
                  title: Text(
                    'Список закреплённых файлов (${ctrl.pinnedMaterials.length})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  value: _includePinned,
                  onChanged: (v) => setState(() => _includePinned = v ?? true),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isIosDemoOnly)
                        Builder(builder: (buttonContext) => FilledButton.icon(
                          onPressed: _busy ? null : () => _exportIos(buttonContext),
                          icon: const Icon(Icons.ios_share_rounded, size: 19),
                          label: const Text('Сохранить в Файлы или поделиться'),
                        ))
                      else ...[
                      FilledButton.icon(
                        onPressed:
                            _busy ? null : () => _export(shareAfter: false),
                        icon: const Icon(Icons.save_alt_rounded, size: 19),
                        label: const Text('Сохранить в Загрузки/МЭШап'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed:
                            _busy ? null : () => _export(shareAfter: true),
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: const Text('Экспортировать и поделиться'),
                      ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          const _SectionCap('ИМПОРТ НАСТРОЕК ИЗ ФАЙЛА'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Выберите ранее сохранённый файл MEShUp-settings-*.json. '
                    'Перед применением приложение покажет его содержимое.',
                    style: TextStyle(
                      fontSize: 12.8,
                      height: 1.38,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _importFromFile,
                    icon: const Icon(Icons.file_open_outlined, size: 19),
                    label: const Text('Выбрать файл настроек (.json)'),
                  ),
                ],
              ),
            ),
          ),

          if (_lastStatus != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MeshTheme.markFive.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: MeshTheme.markFive.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: MeshTheme.markFive,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lastStatus!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Безопасность: токен входа mos.ru, cookies, ПИН-код и личные '
                  'оценки не входят в экспорт. Выбранные события, названия файлов и ссылки '
                  'могут содержать личные сведения. Проверьте получателя.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

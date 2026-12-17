part of '../settings_screen.dart';

// ============================================================================
// 6. FILENAME BUILDER SETTINGS PAGE
// ============================================================================

class FilenameSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const FilenameSettingsPage({super.key, required this.ctrl});

  static const Map<String, String> _tokenLabels = {
    'filename': 'Исходное имя файла',
    'subject': 'Предмет',
    'teacher': 'Учитель',
    'date': 'Дата',
    'day': 'День месяца',
  };

  void _moveToken(FilenameConfig cfg, int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= cfg.tokens.length) return;
    final nextTokens = List<String>.from(cfg.tokens);
    final item = nextTokens.removeAt(index);
    nextTokens.insert(target, item);
    ctrl.updateSettings(
      ctrl.settings.copyWith(filename: cfg.copyWith(tokens: nextTokens)),
    );
  }

  void _toggleToken(FilenameConfig cfg, String token, bool enabled) {
    final nextMap = Map<String, bool>.from(cfg.enabled)..[token] = enabled;
    if (!nextMap.values.any((v) => v)) {
      nextMap['filename'] = true;
    }
    ctrl.updateSettings(
      ctrl.settings.copyWith(filename: cfg.copyWith(enabled: nextMap)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final cfg = s.filename;

        final preview = MeshUpFilenameFormatter.formatDownloadName(
          '10_лаб_упругость.pdf',
          const FilenameMeta(
            subject: 'Физика',
            teacher: 'Гуляева Татьяна Владимировна',
          ),
          cfg,
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Скачивание файлов',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.folder_outlined,
                            size: 17,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'Папка: Загрузки/МЭШап/',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        preview,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const _GroupCaption('ЧАСТИ ИМЕНИ И ПОРЯДОК'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Column(
                    children: List.generate(cfg.tokens.length, (i) {
                      final tok = cfg.tokens[i];
                      final on = cfg.enabled[tok] == true;
                      return Row(
                        children: [
                          Checkbox(
                            visualDensity: VisualDensity.compact,
                            value: on,
                            onChanged: (v) => _toggleToken(cfg, tok, v ?? false),
                          ),
                          Expanded(
                            child: Text(
                              _tokenLabels[tok] ?? tok,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.arrow_upward_rounded,
                              size: 18,
                            ),
                            onPressed:
                                i > 0 ? () => _moveToken(cfg, i, -1) : null,
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.arrow_downward_rounded,
                              size: 18,
                            ),
                            onPressed: i < cfg.tokens.length - 1
                                ? () => _moveToken(cfg, i, 1)
                                : null,
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),

              const _GroupCaption('ФОРМАТИРОВАНИЕ'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Разделитель',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final sep in const [' — ', ' - ', '_', ' '])
                            _SelectChip(
                              label: sep == ' ' ? 'Пробел' : '«$sep»',
                              selected: cfg.separator == sep,
                              onTap: () => ctrl.updateSettings(
                                s.copyWith(
                                  filename: cfg.copyWith(separator: sep),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Формат учителя в имени файла',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _SelectChip(
                            label: 'Гуляева Т.В.',
                            selected: cfg.teacherFormat == 'short',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(teacherFormat: 'short'),
                              ),
                            ),
                          ),
                          _SelectChip(
                            label: 'Гуляева',
                            selected: cfg.teacherFormat == 'last',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(teacherFormat: 'last'),
                              ),
                            ),
                          ),
                          _SelectChip(
                            label: 'Полностью',
                            selected: cfg.teacherFormat == 'full',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(teacherFormat: 'full'),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Формат даты',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _SelectChip(
                            label: '17.11.2026',
                            selected: cfg.dateFormat == 'ru',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(dateFormat: 'ru'),
                              ),
                            ),
                          ),
                          _SelectChip(
                            label: '17.11',
                            selected: cfg.dateFormat == 'short',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(dateFormat: 'short'),
                              ),
                            ),
                          ),
                          _SelectChip(
                            label: '2026-11-17',
                            selected: cfg.dateFormat == 'iso',
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(
                                filename: cfg.copyWith(dateFormat: 'iso'),
                              ),
                            ),
                          ),
                        ],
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

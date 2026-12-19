import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/app_diagnostics.dart';
import '../../core/utils/app_snack_bar.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  final _diagnostics = AppDiagnostics.instance;
  bool _busy = false;

  Future<void> _run(
    Future<void> Function() action, {
    String? success,
    required String failure,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted && success != null) showAppMessage(context, success);
    } catch (_) {
      if (mounted) showAppMessage(context, failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Диагностика')),
        body: ListenableBuilder(
          listenable: _diagnostics,
          builder: (context, _) {
            final entries = _diagnostics.entries;
            final canUseJournal = !_busy && entries.isNotEmpty;
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
              itemCount: entries.isEmpty ? 2 : entries.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: SwitchListTile(
                          title: const Text('Записывать технические события'),
                          subtitle: const Text(
                            'Журнал хранится на этом устройстве. '
                            'Приложение не отправляет его автоматически.',
                          ),
                          value: _diagnostics.enabled,
                          onChanged: _busy
                              ? null
                              : (enabled) => _run(
                                    () => _diagnostics.setEnabled(enabled),
                                    failure:
                                        'Не удалось изменить запись журнала.',
                                  ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: canUseJournal
                                  ? () => _run(
                                        () => Clipboard.setData(
                                          ClipboardData(
                                              text: entries.join('\n')),
                                        ),
                                        success: 'Журнал скопирован.',
                                        failure:
                                            'Не удалось скопировать журнал.',
                                      )
                                  : null,
                              icon: const Icon(Icons.copy_outlined),
                              label: const Text('Копировать'),
                            ),
                            OutlinedButton.icon(
                              onPressed: canUseJournal
                                  ? () => _run(
                                        _diagnostics.clear,
                                        success: 'Журнал очищен.',
                                        failure: 'Не удалось очистить журнал.',
                                      )
                                  : null,
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Очистить'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }
                if (entries.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('В журнале пока нет записей.'),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    entries[index - 1],
                    style:
                        const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                );
              },
            );
          },
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class WatchAutoSettings extends StatefulWidget {
  const WatchAutoSettings({super.key});

  @override
  State<WatchAutoSettings> createState() => _WatchAutoSettingsState();
}

class _WatchAutoSettingsState extends State<WatchAutoSettings>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('meshup/watch-auto');
  static const _intervals = {
    15: '15 минут',
    30: '30 минут',
    60: '1 час',
    120: '2 часа',
    240: '4 часа',
    480: '8 часов',
    720: '12 часов',
    1440: '1 день',
  };
  bool _enabled = false;
  bool _busy = false;
  bool _ready = false;
  bool _loaded = false;
  int _interval = 60;
  String? _error;
  String _result = '';
  int _lastAt = 0;
  DateTime? _checkedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
  }

  Future<void> _sync([int? minutes, bool manual = false]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final status = await _channel
          .invokeMapMethod<String, dynamic>(
            minutes == null ? 'status' : 'configure',
            minutes == null ? null : {'minutes': minutes},
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      final actual = status!['minutes'] as int;
      _enabled = actual > 0;
      if (_intervals.containsKey(actual)) _interval = actual;
      _ready = status['ready'] == true;
      _loaded = true;
      _result = status['lastResult'] as String? ?? '';
      _lastAt = status['lastAt'] as int? ?? 0;
      if (manual) _checkedAt = DateTime.now();
      _error = (minutes ?? 0) > 0 && !_enabled
          ? 'Не удалось включить обновление. Проверь Bluetooth и сохрани ключ по инструкции ниже.'
          : null;
    } catch (_) {
      if (manual) _checkedAt = null;
      _error = 'Не удалось проверить настройки. Попробуй ещё раз.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _settings() async {
    try {
      await _channel.invokeMethod<void>('settings');
    } catch (_) {
      if (mounted)
        setState(() =>
            _error = 'Открой настройки приложения МЭШап в Android вручную.');
    }
  }

  String _lastStatus(BuildContext context) {
    final text = switch (_result) {
      'ack' => 'Браслет подтвердил получение',
      'unconfirmed' => 'Подтверждения нет. Проверь расписание на браслете',
      'error' => 'Не удалось передать расписание',
      'data_error' => 'Не удалось подготовить расписание',
      'running' => 'Идёт обновление…',
      _ => '',
    };
    if (_result == 'running' || _lastAt <= 0 || text.isEmpty) return text;
    final date = DateTime.fromMillisecondsSinceEpoch(_lastAt);
    final locale = MaterialLocalizations.of(context);
    return '${locale.formatShortDate(date)}, ${TimeOfDay.fromDateTime(date).format(context)} · $text';
  }

  @override
  Widget build(BuildContext context) {
    final last = _lastStatus(context);
    final checkedAt = _checkedAt;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Фоновое обновление по Bluetooth'),
                  value: _enabled,
                  onChanged: _busy || !_loaded
                      ? null
                      : (value) => _sync(value ? _interval : 0),
                ),
                Row(children: [
                  const Text('Интервал'),
                  const SizedBox(width: 12),
                  Expanded(
                      child: DropdownButton<int>(
                    isExpanded: true,
                    value: _interval,
                    items: [
                      for (final option in _intervals.entries)
                        DropdownMenuItem(
                            value: option.key, child: Text(option.value))
                    ],
                    onChanged: _busy || !_loaded
                        ? null
                        : (value) {
                            if (value == null) return;
                            if (_enabled) {
                              _sync(value);
                            } else {
                              setState(() => _interval = value);
                            }
                          },
                  )),
                ]),
                if (_error != null)
                  Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                const SizedBox(height: 8),
                if (_loaded)
                  Text(_enabled
                      ? 'Автообновление включено'
                      : 'Автообновление выключено'),
                if (_loaded && !_ready)
                  const Text(
                      'Нужен сохранённый ключ ровно одного сопряжённого Smart Band 10. Нажми «Отправить напрямую по Bluetooth», выбери браслет, введи ключ и отметь «Запомнить».'),
                if (_loaded)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                        last.isEmpty ? 'Фоновых отправок пока не было' : last),
                  ),
                const SizedBox(height: 8),
                const Text(
                    'Если МЭШап закрыт и работа в фоне запрещена, обновление может не сработать. Открой настройки Android → Батарея и разреши работу в фоне без ограничений. Android может задержать запуск. При передаче на браслете может открыться МЭШап.'),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  TextButton(
                      onPressed: _settings,
                      child: const Text('Настройки Android')),
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _sync(null, true),
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(_busy ? 'Проверяем…' : 'Проверить статус')),
                ]),
                if (checkedAt != null && _error == null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'Проверено в ${TimeOfDay.fromDateTime(checkedAt).format(context)}. '
                      '${_ready ? 'Данные сопряжения готовы.' : 'Требуется настройка сопряжения.'}',
                    ),
                  ),
              ],
            )));
  }
}

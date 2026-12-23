import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../state/app_controller.dart';
import '../../core/services/native_bridge.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/app_snack_bar.dart';
import 'watch_auto_settings.dart';
import 'watch_sync_status.dart';
import 'watch_update_card.dart';

/// «Браслет МЭШап»: передача расписания на Xiaomi Smart Band 10 (Vela quick-app)
/// через Xiaomi Wearable interconnect (xms-wearable-lib).
class WatchSyncPage extends StatefulWidget {
  final AppController ctrl;

  const WatchSyncPage({super.key, required this.ctrl});

  @override
  State<WatchSyncPage> createState() => _WatchSyncPageState();
}

class _WatchSyncPageState extends State<WatchSyncPage> {
  bool _busy = false;
  bool _refreshing = false;
  bool _loaded = false;
  WatchSyncStatus _status = const WatchSyncStatus();
  String? _feedback;
  bool _feedbackOk = true;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshStatus());
  }

  Future<void> _refreshStatus() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final res = await widget.ctrl.watchSyncStatus().timeout(
            const Duration(seconds: 20),
          );
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _status = WatchSyncStatus.fromMap(res);
      });
    } catch (_) {
      // Мост обязан возвращать map, но на всякий случай не роняем экран.
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _status = const WatchSyncStatus(
          ok: false,
          available: false,
          okMessage: 'Не удалось получить статус синхронизации',
        );
      });
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final owner = widget.ctrl.watchShareOwner;
    final consentEpoch = widget.ctrl.watchConsentEpoch;
    final target = WatchSyncStatus.fromMap(await widget.ctrl.watchSyncStatus());
    if (!mounted) return;
    if (owner == null || !target.connected || target.nodeId.isEmpty || target.device.isEmpty) {
      setState(() => _busy = false);
      showAppMessage(context, owner == null
          ? 'Для передачи нужен открытый профиль. Данные демо не отправляются.'
          : 'Подключите один браслет с именем в Mi Fitness и повторите.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Передать расписание?'),
        content: Text('Браслет: ${target.device}. На него будут переданы расписание на 7 дней, '
          'учителя, кабинеты, задания и оценки, если они есть. До выхода, смены ученика, '
          'блокировки приложения или его перезапуска этот браслет сможет получать обновления. '
          'Уже полученные копии на часах отозвать нельзя.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Передать')),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed != true) { setState(() => _busy = false); return; }
    final res = await widget.ctrl.sendWatchSchedule(owner, target.nodeId, consentEpoch);
    final ok = res['ok'] == true;
    final message = (res['message'] ?? '').toString().trim();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _feedbackOk = ok;
      _feedback = message.isNotEmpty
          ? message
          : (ok
              ? 'Расписание отправлено на браслет'
              : 'Не удалось отправить расписание на браслет');
    });
    await _refreshStatus();
    if (!mounted) return;
    showAppSnackBar(
      context,
      SnackBar(
        content: Text(
          _feedback ?? (ok ? 'Готово' : 'Ошибка отправки'),
        ),
      ),
    );
  }

  String _formatTs(Object? raw) {
    final ms = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}') ?? 0;
    if (ms <= 0) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  String _formatBytes(Object? raw) {
    final bytes = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}') ?? 0;
    if (bytes <= 0) return '0 Б';
    if (bytes < 1024) return '$bytes Б';
    final kb = bytes / 1024.0;
    return '${kb.toStringAsFixed(kb < 10 ? 1 : 0).replaceAll('.', ',')} КБ';
  }

  Widget _statusRow(BuildContext context, String label, String value,
      {Color? valueColor}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
          ),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Браслет МЭШап',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Проверить связь через Mi Fitness',
            onPressed: _busy || _refreshing
                ? null
                : () async {
                    await _refreshStatus();
                    if (context.mounted) showAppMessage(context, _status.title);
                  },
            icon: _refreshing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.ctrl,
        builder: (context, _) {
          final payload = widget.ctrl.buildWatchSchedulePayload();
          final days = (payload['days'] as List?) ?? const [];
          var lessonCount = 0;
          for (final d in days) {
            if (d is Map && d['lessons'] is List) {
              lessonCount += (d['lessons'] as List).length;
            }
          }
          final available = _status.available;
          final connected = _status.connected;
          final listener = _status.listenerRegistered;
          final permission = _status.permissionGranted;
          final hasPayload = _status.hasPayload;
          final lastError = _status.lastError;
          final overall = _status.overall;
          final overallColor = switch (overall) {
            WatchSyncOverall.ready => cs.primary,
            WatchSyncOverall.serviceUnavailable => cs.error,
            _ => MeshTheme.markThree,
          };
          final lastResultLabel = _status.lastResultLabel;
          final showResult = lastResultLabel.isNotEmpty;

          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
            children: [
              ExpansionTile(
                key: const PageStorageKey('watch-installation'),
                initiallyExpanded: true,
                leading: const Icon(Icons.watch_rounded),
                title: const Text('Установка на браслет'),
                children: [
                  WatchUpdateCard(
                    initialBeta: widget.ctrl.settings.updateChannel == 'beta',
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        if (await launchUrl(
                          Uri.https('github.com', '/ptrinh/miband-hack'),
                          mode: LaunchMode.externalApplication,
                        )) return;
                      } catch (_) {
                        // Allow the user to open the address manually.
                      }
                      if (context.mounted) {
                        showAppMessage(
                            context, 'github.com/ptrinh/miband-hack');
                      }
                    },
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Исходный проект ptrinh/miband-hack'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                key: const PageStorageKey('watch-schedule'),
                leading: const Icon(Icons.calendar_month_rounded),
                title: const Text('Обновление расписания'),
                childrenPadding: const EdgeInsets.only(top: 8),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const WatchAutoSettings(),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.bluetooth),
                    label: Text(_busy
                        ? 'Готовим расписание…'
                        : 'Отправить напрямую по Bluetooth'),
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            try {
                              final schedule =
                                  await widget.ctrl.prepareWatchSchedule();
                              if (!mounted || !context.mounted) return;
                              if (schedule == null) {
                                showAppMessage(context,
                                    'Нет занятий за 7 дней или МЭШ недоступна. Данные браслета сохранены.');
                                return;
                              }
                              final payload = jsonEncode(schedule);
                              if (utf8.encode(payload).length > 64000) {
                                showAppMessage(context,
                                    'Расписание слишком большое для Bluetooth. Попробуй через Mi Fitness.');
                                return;
                              }
                              await const MethodChannel('meshup/watch-install')
                                  .invokeMethod<void>(
                                      'manage', {'schedule': payload});
                            } catch (_) {
                              if (context.mounted)
                                showAppMessage(context,
                                    'Не удалось открыть Bluetooth на Android.');
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.watch_rounded, color: cs.primary),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Расписание на Xiaomi Smart Band 10',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'МЭШап передаёт ближайшие 7 дней расписания, оценки и '
                            'домашние задания в приложение «МЭШап Браслет» (rpk 0.5.0+). '
                            'Перед отправкой телефон загрузит все семь дней из МЭШ. Для прямой передачи Mi Fitness не требуется.',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'В кэше дневника за 7 дней: $lessonCount '
                              '${_lessonsWord(lessonCount)}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy || _refreshing ? null : _send,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(
                      _busy
                          ? 'Отправляем на браслет…'
                          : 'Отправить через Mi Fitness',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  if (_feedback != null) ...[
                    const SizedBox(height: 10),
                    Card(
                      color: _feedbackOk
                          ? cs.primaryContainer.withValues(alpha: 0.55)
                          : cs.errorContainer.withValues(alpha: 0.55),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              _feedbackOk
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.error_outline_rounded,
                              size: 20,
                              color: _feedbackOk ? cs.primary : cs.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _feedback!,
                                style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (_status.hasPayload)
                    TextButton(onPressed: _busy ? null : () async {
                      await NativeBridge.stopWatchSharing();
                      if (mounted) await _refreshStatus();
                    }, child: const Text('Остановить передачу через Mi Fitness')),
                  if (_loaded && _status.hasBridgeError) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: cs.errorContainer.withValues(alpha: 0.55),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded,
                                size: 20, color: cs.error),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _status.title,
                                style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (!_loaded)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                  if (_loaded) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                      child: Text(
                        'ПОДКЛЮЧЕНИЕ ЧЕРЕЗ MI FITNESS',
                        style: TextStyle(
                          fontSize: 11.5,
                          letterSpacing: 0.7,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Column(
                          children: [
                            _statusRow(
                              context,
                              'Итог',
                              _status.title,
                              valueColor: overallColor,
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Служба Xiaomi Wearable',
                              available ? 'доступна' : 'недоступна',
                              valueColor: available ? cs.primary : cs.error,
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Браслет',
                              connected
                                  ? (_status.device.isNotEmpty
                                      ? _status.device
                                      : 'найден')
                                  : 'не найден',
                              valueColor:
                                  connected ? cs.primary : cs.onSurfaceVariant,
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Доступ к устройству',
                              permission ? 'разрешён' : 'не подтверждён',
                              valueColor:
                                  permission ? cs.primary : cs.onSurfaceVariant,
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Канал связи',
                              listener
                                  ? 'подключён'
                                  : (available && connected ? 'ожидает' : '—'),
                              valueColor:
                                  listener ? cs.primary : cs.onSurfaceVariant,
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Данные для браслета',
                              hasPayload
                                  ? 'сохранены (${_formatBytes(_status.payloadBytes)})'
                                  : 'ещё не сохранены',
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Обновлены на телефоне',
                              _formatTs(_status.payloadUpdatedAtMs),
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Последняя отправка',
                              _formatTs(_status.lastSentAtMs),
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Последнее действие',
                              showResult ? lastResultLabel : '—',
                            ),
                            Divider(height: 1, color: cs.outlineVariant),
                            _statusRow(
                              context,
                              'Последнее подтверждение браслета',
                              _formatTs(_status.lastAckAtMs),
                            ),
                            if (lastError.isNotEmpty) ...[
                              Divider(height: 1, color: cs.outlineVariant),
                              _statusRow(
                                context,
                                'Последняя ошибка',
                                lastError,
                                valueColor: cs.error,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Card(
                      color: cs.surfaceContainerHigh.withValues(alpha: 0.6),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.help_outline_rounded,
                                size: 18, color: cs.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _status.detail,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Если не отправляется',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '1. Проверь, что браслет подключён в Mi Fitness. Если '
                            'он отключён, открой Mi Fitness и на вкладке '
                            '«Устройство» нажми «Подключить».\n'
                            '2. Разреши МЭШапу доступ к устройству, если Mi Fitness '
                            'покажет запрос. Затем повтори отправку.\n'
                            '3. Для обмена расписанием нужны релизный APK МЭШапа и '
                            'RPK «МЭШап Браслет» 0.5.0+ с одним сертификатом. '
                            'Если Xiaomi Wearable сообщает об ошибке подписи, '
                            'проверь, какие сборки установлены на телефоне и браслете.',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static String _lessonsWord(int n) {
    final abs = n.abs() % 100;
    final last = abs % 10;
    if (abs > 10 && abs < 20) return 'уроков';
    if (last > 1 && last < 5) return 'урока';
    if (last == 1) return 'урок';
    return 'уроков';
  }
}

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/watch_release.dart';

class WatchUpdateCard extends StatefulWidget {
  final bool initialBeta;
  const WatchUpdateCard({required this.initialBeta, super.key});
  @override
  State<WatchUpdateCard> createState() => _WatchUpdateCardState();
}

class _WatchUpdateCardState extends State<WatchUpdateCard> {
  static const bridge = MethodChannel('meshup/watch-install');
  late bool beta = widget.initialBeta;
  WatchRelease? release;
  Uint8List? bytes;
  bool busy = false;
  bool needsInstaller = false;
  double? progress;
  String status = '';
  http.Client? client;

  @override
  void initState() {
    super.initState();
    unawaited(check());
  }

  @override
  void dispose() {
    client?.close();
    super.dispose();
  }

  Future<void> check() async {
    if (busy) return;
    setState(() {
      busy = true;
      progress = null;
      release = null;
      bytes = null;
      needsInstaller = false;
      status = 'Проверяем обновления…';
    });
    final request = client = http.Client();
    try {
      final item = await WatchRelease.latest(request, beta);
      if (!mounted) return;
      if (item == null) {
        status = beta
            ? 'Для этой модели пока нет бета-версии.'
            : 'Стабильной версии пока нет. Можно выбрать бета-канал.';
        return;
      }
      release = item;
      setState(() {
        progress = 0;
        status = 'Скачиваем RPK…';
      });
      bytes = await item.download(request, (value) {
        if (mounted) setState(() => progress = value);
      });
      status =
          'Файл проверен. Для прямой установки нужны сопряжение в Android и ключ браслета. Если соединение занято, закрой Mi Fitness.';
    } on FormatException {
      status = 'Ошибка проверки пакета. Установка отменена.';
    } catch (_) {
      status =
          'Не удалось скачать обновление с GitHub. Проверь подключение и повтори.';
    } finally {
      request.close();
      client = null;
      if (mounted)
        setState(() {
          busy = false;
          progress = null;
        });
    }
  }

  Future<void> install({bool direct = true}) async {
    final item = release;
    if (item == null || bytes == null || busy) return;
    setState(() {
      busy = true;
      needsInstaller = false;
      status = 'Открываем установщик…';
    });
    try {
      await bridge.invokeMethod<void>('install', {
        'direct': direct,
        'bytes': bytes,
        'hash': item.hash,
        'code': item.code,
        'version': item.version
      });
      status = direct
          ? 'После установки подключи браслет к Mi Fitness и отправь расписание.'
          : 'Файл передан Gadgetbridge. Проверь результат на браслете. Для отправки расписания подключи его обратно к Mi Fitness.';
    } on PlatformException catch (e) {
      needsInstaller = e.code == 'missing';
      status = needsInstaller
          ? 'Не найден Gadgetbridge. Установи его и подключи Smart Band 10.'
          : 'Не удалось открыть пакет. Проверь версию и повтори загрузку.';
    } catch (_) {
      status = 'Установка доступна на Android.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = release;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('МЭШап для Smart Band 10',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Релиз')),
                      ButtonSegment(value: true, label: Text('Бета'))
                    ],
                    selected: {beta},
                    onSelectionChanged: busy
                        ? null
                        : (s) {
                            beta = s.single;
                            unawaited(check());
                          },
                  ),
                  const SizedBox(height: 12),
                  if (item != null)
                    Text(
                        'Версия ${item.version}  ·  ${(item.size / 1024).ceil()} КБ'),
                  if (busy)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 7,
                            borderRadius: BorderRadius.circular(9))),
                  Text(
                      '$status${progress == null ? "" : " ${(progress! * 100).floor()}%"}'),
                  const SizedBox(height: 8),
                  if (bytes != null)
                    FilledButton.icon(
                        onPressed: busy ? null : install,
                        icon: const Icon(Icons.install_mobile),
                        label: const Text('Установить или обновить')),
                  if (bytes != null)
                    TextButton(
                        onPressed: busy ? null : () => install(direct: false),
                        child: const Text('Через Gadgetbridge')),
                  if (needsInstaller)
                    TextButton(
                        onPressed: () async {
                          try {
                            if (await launchUrl(
                                Uri.parse(
                                    'https://f-droid.org/packages/nodomain.freeyourgadget.gadgetbridge/'),
                                mode: LaunchMode.externalApplication)) return;
                          } catch (_) {}
                          if (mounted)
                            setState(() => status =
                                'Сайт Gadgetbridge недоступен. Попробуй позже.');
                        },
                        child: const Text('Где взять Gadgetbridge')),
                  TextButton.icon(
                      onPressed: busy ? null : check,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Проверить заново')),
                ])));
  }
}

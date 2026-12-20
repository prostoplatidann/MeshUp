import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/watch_release.dart';
import '../../core/utils/app_snack_bar.dart';

class WatchUpdateCard extends StatefulWidget {
  final bool initialBeta;
  const WatchUpdateCard({required this.initialBeta, super.key});
  @override
  State<WatchUpdateCard> createState() => _WatchUpdateCardState();
}

class _WatchUpdateCardState extends State<WatchUpdateCard> {
  static const bridge = MethodChannel('meshup/watch-install');
  // This catalog artifact's certificate was checked against the public APK.
  static const _rpkWithVerifiedReleaseCertificate =
      '24862753f02a3d28cd9b2fcebfed847dff52ea5363dd74d3017fc4eec390a8d6';
  late bool beta =
      widget.initialBeta || const bool.fromEnvironment('MESHUP_DEV_WATCH');
  WatchRelease? release;
  Uint8List? bytes;
  bool busy = false;
  bool openingNativeScreen = false;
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
      final item = beta
          ? await WatchRelease.latest(request, true)
              .timeout(const Duration(seconds: 5))
              .catchError((_) => null)
          : await WatchRelease.latest(request, false);
      if (!mounted) return;
      if (beta && (item == null || item.code <= 10)) {
        const hash =
            '2d1035906d84beb844e7794beb5e5c10385344ba332f106fe309e5f586c3fe78';
        final data = await rootBundle.load('assets/watch/band10.rpk');
        final file = Uint8List.sublistView(data);
        if (sha256.convert(file).toString() != hash)
          throw const FormatException();
        if (!mounted) return;
        release = WatchRelease('0.6.2', 10, hash, file.length, true);
        bytes = file;
        status =
            'Тестовая версия для браслета. Время окончания, отметки ДЗ и карточка задания без повторов в списке.';
        return;
      }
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
      status = 'Размер файла и SHA-256 совпали с каталогом.';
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
    if (item == null || bytes == null || busy || openingNativeScreen) return;
    setState(() {
      busy = true;
      openingNativeScreen = true;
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
          ? 'После установки вернись и нажми «Отправить напрямую по Bluetooth».'
          : 'Файл передан Gadgetbridge. Проверь результат на браслете. Для отправки расписания подключи его обратно к Mi Fitness.';
    } on PlatformException catch (e) {
      needsInstaller = e.code == 'missing';
      status = needsInstaller
          ? 'Gadgetbridge не найден. Этот вариант подходит, если Smart Band 10 '
              'уже настроен в Gadgetbridge.'
          : 'Не удалось открыть пакет. Проверь версию и повтори загрузку.';
    } catch (_) {
      status = 'Установка доступна на Android.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          openingNativeScreen = false;
        });
      }
    }
  }

  Future<void> _openHelp(String url) async {
    try {
      if (await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {}
    if (mounted) showAppMessage(context, 'Не удалось открыть справку.');
  }

  Future<void> _openManager() async {
    if (openingNativeScreen) return;
    setState(() => openingNativeScreen = true);
    try {
      await bridge.invokeMethod<void>('manage');
    } on MissingPluginException {
      if (mounted) {
        showAppMessage(context, 'Управление браслетом доступно на Android.');
      }
    } catch (_) {
      if (mounted) {
        showAppMessage(context, 'Не удалось открыть управление браслетом.');
      }
    } finally {
      if (mounted) setState(() => openingNativeScreen = false);
    }
  }

  Widget _installationHelp() => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: const Text('Справка по установке'),
        children: [
          const Text(
            'Если используешь Shizuku, установи его на телефон и запусти. '
            'На Android 11 и новее включи беспроводную отладку в параметрах '
            'разработчика, выполни сопряжение по коду в Shizuku и нажми «Запустить». '
            'После перезагрузки телефона запусти Shizuku снова. '
            'Затем открой установщик и подтверди запрос Shizuku после нажатия '
            '«Прочитать Mi Fitness на телефоне».',
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () =>
                    _openHelp('https://shizuku.rikka.app/download/'),
                icon: const Icon(Icons.download_outlined),
                label: const Text('Скачать Shizuku'),
              ),
              TextButton(
                onPressed: () =>
                    _openHelp('https://shizuku.rikka.app/guide/setup/'),
                child: const Text('Инструкция Shizuku'),
              ),
            ],
          ),
          const Text(
            'Для проверки связи и наличия приложения открой '
            '«Проверить или удалить МЭШап на браслете». '
            'Проверка и удаление требуют подключения по Bluetooth Classic. '
            'Если Bluetooth Classic не открывается, проверь Bluetooth и '
            'разрешение «Устройства поблизости» для МЭШапа в Android. '
            'Проверь, что браслет есть среди сопряжённых устройств и '
            'подключается в Mi Fitness. Если Mi Fitness занимает соединение, '
            'временно закрой его на время попытки. Снимать сопряжение или '
            'сбрасывать браслет из-за этой ошибки не нужно.',
          ),
          const SizedBox(height: 8),
          const Text(
            'В установщике сначала нажми «Проверить Bluetooth без ключа». '
            'Если проверка прошла, используй сохранённые данные или введи известный тебе ключ сопряжения. '
            'Device ID можно оставить пустым, если он не требуется. '
            'Галочка «Запомнить» сохраняет данные для выбранного браслета '
            'в защищённом хранилище Android.',
          ),
          const SizedBox(height: 8),
          const Text(
            'SHA-256 сверяет скачанный файл с каталогом. Совместимость '
            'подписи с установленной версией проверяется отдельно. '
            'Удаляй старое приложение только при подтверждённом конфликте '
            'подписей или если точно известно, что меняется сертификат. '
            'После подключения в установщике можно удалить только МЭШап '
            '(${WatchRelease.package}) с отдельным подтверждением.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Если браслет уже настроен в Gadgetbridge, передай RPK кнопкой '
            '«Через Gadgetbridge». Для специальной версии Mi Fitness '
            'документация Xiaomi Vela описывает Debug → Third-Party Apps. '
            'В обычной версии Mi Fitness этого меню может не быть.',
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => _openHelp(
                  'https://www.mi.com/global/support/faq/details/KA-579104/',
                ),
                child: const Text('Подключение по инструкции Xiaomi'),
              ),
              TextButton(
                onPressed: () => _openHelp(
                  'https://iot.mi.com/vela/quickapp/en/guide/other/faq.html',
                ),
                child: const Text('Документация Xiaomi Vela'),
              ),
            ],
          ),
        ],
      );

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
                  if (bytes != null &&
                      item?.hash == _rpkWithVerifiedReleaseCertificate)
                    const Text('Сертификат этого RPK совпадает с сертификатом '
                        'официального APK МЭШапа.'),
                  const SizedBox(height: 8),
                  if (bytes != null)
                    FilledButton.icon(
                        onPressed: busy || openingNativeScreen ? null : install,
                        icon: const Icon(Icons.install_mobile),
                        label: const Text('Открыть установщик')),
                  if (bytes != null)
                    TextButton(
                        onPressed: busy || openingNativeScreen
                            ? null
                            : () => install(direct: false),
                        child: const Text('Через Gadgetbridge')),
                  OutlinedButton.icon(
                    onPressed: openingNativeScreen ? null : _openManager,
                    icon: const Icon(Icons.manage_search),
                    label:
                        const Text('Проверить или удалить МЭШап на браслете'),
                  ),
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
                  _installationHelp(),
                ])));
  }
}

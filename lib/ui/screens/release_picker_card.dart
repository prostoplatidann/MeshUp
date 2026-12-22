import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/release_catalog.dart';
import '../../core/services/app_updater_service.dart';
import 'apk_update_button.dart';

/// Real OS package rather than guessing from the tagged checkout (e.g. .dev).
class ReleaseInstallContext {
  final String versionName;
  final int build;
  final String package;
  final int sdk;
  final List<String> abis;
  const ReleaseInstallContext(
    this.versionName,
    this.build,
    this.package,
    this.sdk,
    this.abis,
  );

  static Future<ReleaseInstallContext?> read() async {
    try {
      final result = await const MethodChannel('ru.meshup/native')
          .invokeMapMethod<String, dynamic>('releaseInstallContext');
      if (result == null) return null;
      return ReleaseInstallContext(
        result['version'] as String,
        result['build'] as int,
        result['package'] as String,
        result['sdk'] as int,
        List<String>.from(result['abis'] as List),
      );
    } catch (_) {
      return null;
    }
  }

  String? get unsupported {
    if (package != 'ru.meshup.meshup_app')
      return 'Это отдельная сборка. Релизный APK не обновит её и не перенесёт её данные.';
    if (sdk < 24 || !abis.any((a) => a == 'armeabi-v7a' || a == 'arm64-v8a')) {
      return 'Для релизного APK нужны Android 7.0 или новее и ARM. На этом устройстве совместимость не подтверждена.';
    }
    return null;
  }

  int? compare(CatalogRelease release) {
    // Beta 1 was built after the stable release with the same core version.
    if (versionName == '1.11.0' &&
        build == 40 &&
        release.label == '1.11.0-beta.1') return 1;
    if (versionName == '1.11.0-beta.1' &&
        build == 41 &&
        release.label == '1.11.0') return -1;
    try {
      // The public tag labels are semantic versions; Android separately checks
      // the embedded versionCode and signatures when the user opens the APK.
      return release.version.compareTo(
        Version.parse(versionName.split('+').first),
      );
    } on FormatException {
      return null;
    }
  }
}

class ReleasePickerCard extends StatefulWidget {
  final bool includeBeta;
  final ReleaseCatalog catalog;
  final Future<ReleaseInstallContext?> Function() getDevice;
  final Future<bool> Function(Uri)? openExternal;
  final VoidCallback onBackup;
  const ReleasePickerCard({
    super.key,
    required this.includeBeta,
    required this.onBackup,
    this.catalog = const ReleaseCatalog(),
    this.getDevice = ReleaseInstallContext.read,
    this.openExternal,
  });

  @override
  State<ReleasePickerCard> createState() => _ReleasePickerCardState();
}

class _ReleasePickerCardState extends State<ReleasePickerCard> {
  final Map<String, CatalogRelease> _byTag = {};
  final Map<String, AsyncSnapshot<String>> _notes = {};
  CatalogRelease? _selected;
  ReleaseInstallContext? _device;
  bool _loadedDevice = false,
      _expanded = false,
      _busy = false,
      _hasMore = true,
      _opening = false;
  int _nextPage = 1, _generation = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.getDevice().then((value) {
      if (mounted)
        setState(() {
          _device = value;
          _loadedDevice = true;
        });
    });
  }

  @override
  void didUpdateWidget(ReleasePickerCard old) {
    super.didUpdateWidget(old);
    if (old.includeBeta != widget.includeBeta ||
        old.catalog != widget.catalog) {
      _generation++;
      _byTag.clear();
      _notes.clear();
      _selected = null;
      _nextPage = 1;
      _expanded = false;
      _busy = false;
      _hasMore = true;
      _error = null;
    }
  }

  List<CatalogRelease> get _ordered => _byTag.values.toList()
    ..sort((a, b) {
      final c = b.version.compareTo(a.version);
      return c != 0 ? c : a.tag.compareTo(b.tag);
    });

  CatalogRelease? get _stableChoice {
    for (final r in _ordered) {
      if (!r.prerelease && r.apk != null) return r;
    }
    return null;
  }

  Future<void> _load() async {
    if (_busy || !_hasMore) return;
    final generation = _generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.catalog.loadPage(
        _nextPage,
        includeBeta: widget.includeBeta,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        for (final release in result.releases) {
          _byTag[release.tag] = release;
        }
        _nextPage++;
        _hasMore = result.hasMore;
      });
    } catch (e) {
      if (mounted && generation == _generation)
        setState(
          () => _error = e is CatalogError
              ? e.message
              : 'Не удалось прочитать список версий.',
        );
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<bool> _launch(Uri uri) async {
    try {
      final action = widget.openExternal;
      return await (action != null
          ? action(uri)
          : launchUrl(uri, mode: LaunchMode.externalApplication));
    } catch (_) {
      return false;
    }
  }

  void _reportLinkFailure() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Не удалось открыть ссылку. Проверьте браузер и повторите.',
        ),
      ),
    );
  }

  Future<void> _download(CatalogRelease release) async {
    final device = _device;
    if (_opening ||
        device == null ||
        device.unsupported != null ||
        release.apk == null) return;
    setState(() => _opening = true);
    final cmp = device.compare(release);
    final older = cmp != null && cmp < 0;
    final caution = older || cmp == null;
    try {
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            older
                ? 'Скачать более раннюю версию?'
                : 'Скачать МЭШап ${release.label}?',
          ),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Установлена ${device.versionName} (сборка ${device.build}). Выбрана ${release.label}.',
              ),
              const SizedBox(height: 12),
              Text(
                caution
                    ? '1. Сохраните настройки отдельно. Экспорт не сохраняет вход или офлайн-дневник.\n\n'
                        '2. Скачайте APK в общую папку «Загрузки» и убедитесь, что файл там.\n\n'
                        '3. Не удаляйте МЭШап заранее. Тег не сообщает код сборки APK. Откройте скачанный файл: совместимость проверит Android. Если он отклонит понижение версии, безопаснее оставить текущую. Удаление сотрёт локальные данные и потребует повторного входа.'
                    : 'Браузер скачает APK с GitHub. Откройте его в «Загрузках» и подтвердите установку в Android. Установщик проверит подпись и совместимость.',
              ),
              if (release.prerelease) ...[
                const SizedBox(height: 8),
                const Text('Это тестовый выпуск, в нём возможны ошибки.'),
              ],
              if (caution) ...[
                const SizedBox(height: 8),
                const Text(
                  'Если вам всё же нужна чистая установка старой версии, делайте её вручную только после проверки экспорта и файла APK. В старой версии могут отсутствовать исправления; импорт настроек не гарантирован.',
                ),
              ],
            ],
          ),
          actions: [
            if (caution)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'backup'),
                child: const Text('Экспорт настроек'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'download'),
              child: const Text('Скачать APK'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (action == 'backup') {
        widget.onBackup();
        return;
      }
      if (action == 'download' && !await _launch(release.apk!))
        _reportLinkFailure();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _toggleList() {
    setState(() => _expanded = !_expanded);
    if (_expanded && _nextPage == 1) _load();
  }

  Future<void> _loadNotes(CatalogRelease release) async {
    final generation = _generation;
    setState(() {
      _notes[release.tag] = const AsyncSnapshot.waiting();
    });
    try {
      final text = await widget.catalog.notes(release);
      if (mounted && generation == _generation) {
        setState(() {
          _notes[release.tag] = AsyncSnapshot.withData(
            ConnectionState.done,
            text,
          );
        });
      }
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() {
          _notes[release.tag] = AsyncSnapshot.withError(
            ConnectionState.done,
            e,
          );
        });
      }
    }
  }

  Widget _notesTile(CatalogRelease release, {required String scope}) {
    final state = _notes[release.tag];
    return ExpansionTile(
      key: ValueKey('notes-$scope-${release.tag}'),
      tilePadding: const EdgeInsets.symmetric(horizontal: 8),
      childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      title: const Text('Что изменилось'),
      onExpansionChanged: (open) {
        if (open && state == null) _loadNotes(release);
      },
      children: [
        if (state?.hasError == true) ...[
          const Text('Описание не загрузилось.'),
          TextButton(
            onPressed: () => _loadNotes(release),
            child: const Text('Повторить'),
          ),
        ] else if (state?.hasData == true)
          Align(
            alignment: Alignment.centerLeft,
            child: SelectableText(
              state!.data!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          )
        else if (state != null)
          const LinearProgressIndicator(),
      ],
    );
  }

  String _subtitle(CatalogRelease r, CatalogRelease? stable) => [
        if (_device?.compare(r) == 0) 'Установленная версия',
        if (r.tag == stable?.tag)
          (_hasMore ? 'Стабильная' : 'Последняя стабильная')
        else if (r.prerelease)
          'Бета'
        else
          'Стабильная',
        if (r.apk == null) 'Нет APK',
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final r = _selected;
    final stable = _stableChoice;
    final entries = _ordered;
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Версия приложения',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              r == null
                  ? 'Новые и предыдущие выпуски с GitHub'
                  : 'Выбрана ${r.label} · ${_subtitle(r, stable)}',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _opening ? null : _toggleList,
              icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
              label: Text(
                _expanded
                    ? 'Свернуть список'
                    : r == null
                        ? 'Выбрать версию'
                        : 'Сменить версию',
              ),
            ),
            if (_expanded) ...[
              for (final v in entries) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  title: Text(v.label),
                  subtitle: Text(_subtitle(v, stable)),
                  trailing: Icon(
                    v.tag == r?.tag
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                  ),
                  onTap: () {
                    setState(() {
                      _selected = v;
                      _expanded = false;
                    });
                  },
                ),
                _notesTile(v, scope: 'list'),
              ],
              if (_busy) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(_error!),
                ),
              if (entries.isEmpty && !_busy && _error == null)
                const Text('Пока нет выпусков выбранного канала.'),
              if (!_busy && (_hasMore || _error != null))
                TextButton(
                  onPressed: _load,
                  child: Text(
                    _error == null ? 'Показать ещё' : 'Повторить загрузку',
                  ),
                ),
            ] else if (r != null) ...[
              _notesTile(r, scope: 'selected'),
              if (r.digest != null)
                ExpansionTile(
                  title: const Text('Контрольная сумма APK'),
                  children: [
                    SelectableText(
                      r.digest!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              if (!_loadedDevice) const LinearProgressIndicator(),
              if (_loadedDevice && _device == null)
                const Text(
                  'Не удалось определить установленный пакет Android. Доступна страница релиза.',
                ),
              if (_device?.unsupported != null) Text(_device!.unsupported!),
              if (r.apk != null &&
                  r.digest != null &&
                  _device?.unsupported == null &&
                  (_device?.compare(r) ?? 0) > 0)
                ApkUpdateButton(
                  key: ValueKey(r.tag),
                  release: GitHubReleaseInfo(
                    version: r.label,
                    tagName: r.tag,
                    apkDownloadUrl: r.apk.toString(),
                    sha256Checksum: r.digest,
                  ),
                )
              else if (r.apk != null &&
                  _device != null &&
                  _device!.unsupported == null &&
                  (_device!.compare(r) ?? 0) <= 0)
                FilledButton.icon(
                  onPressed: _opening ? null : () => _download(r),
                  icon: const Icon(Icons.download_rounded),
                  label: Text('Скачать APK ${r.label}'),
                )
              else if (r.apk == null)
                const Text('В этом релизе нет официального APK для телефона.'),
              TextButton.icon(
                onPressed: _opening
                    ? null
                    : () async {
                        if (!await _launch(r.page)) _reportLinkFailure();
                      },
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Страница релиза'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

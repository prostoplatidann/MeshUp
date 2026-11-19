import 'publication_tile.dart';
import 'package:flutter/material.dart';
import '../../core/utils/date_utils.dart';
import '../../ui/widgets/cdz_browser_sheet.dart' show launchExternalUrl;
import 'library_controller.dart';
import 'library_models.dart';
import 'source_editor.dart';

class OrganizerCard extends StatelessWidget {
  final LibraryController library;
  final Organizer source;
  const OrganizerCard(this.library, this.source, {super.key});
  Future<void> _edit(BuildContext context) async {
    final draft = await editSource(context,
        source: source,
        initial: source.personal
            ? source.pages
            : library.extraPages[source.id] ?? []);
    if (draft == null || !context.mounted) return;
    if (source.personal) {
      await library.saveOwn(Organizer(
          source.id, draft.title, source.subjects, [draft.site], draft.pages));
    } else {
      await library.setExtra(source, draft.pages);
    }
  }

  @override
  Widget build(BuildContext context) {
    final followed = library.following.contains(source.id),
        pages = library.pages(source);
    return Card(
        child: ExpansionTile(
            title: Text(source.title),
            subtitle: Text(
                source.subjects.isEmpty ? 'Свой источник' : source.subjects,
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
            leading: IconButton(
                tooltip: library.favorites.contains(source.id)
                    ? 'Убрать из избранного'
                    : 'В избранное',
                onPressed: () => library.favorite(
                    source, !library.favorites.contains(source.id)),
                icon: Icon(library.favorites.contains(source.id)
                    ? Icons.star
                    : Icons.star_border)),
            onExpansionChanged: (v) {
              if (v) library.refresh(source);
            },
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: followed,
              title: const Text('Подписка на публикации'),
              onChanged: (v) => library.follow(source, v)),
          for (final u in source.sites)
            TextButton.icon(
                onPressed: () => launchExternalUrl(context, '$u'),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(u.host == 'unecon.ru'
                    ? 'Страница соорганизатора · СПбГЭУ'
                    : u.host == 'olympiad.gazprom.ru'
                        ? 'Регистрация · основной сайт Газпрома'
                        : 'Сайт · ${u.host}${source.sites.length > 1 ? u.path : ''}')),
          if (pages.isEmpty)
            const Text(
                'Сайт есть в каталоге. Лента не подключена: можно добавить страницу новостей или заданий.'),
          if (library.busy(source)) const LinearProgressIndicator(),
          if (source.references.isNotEmpty)
            ExpansionTile(
                title: const Text('Из подборки 2026/27'),
                subtitle: const Text(
                    'Проверенные ссылки, доступны до обновления ленты'),
                children: [
                  for (final e in source.references)
                    PublicationTile(e, library.publicClient,
                        key: ValueKey(e.url))
                ]),
          for (final p in pages) _Channel(library, source, p),
          Wrap(spacing: 8, children: [
            if (pages.isNotEmpty)
              TextButton(
                  onPressed: library.busy(source)
                      ? null
                      : () => library.refresh(source, force: true),
                  child: const Text('Обновить')),
            TextButton(
                onPressed: () => _edit(context),
                child:
                    Text(source.personal ? 'Редактировать' : 'Мои источники')),
            if (source.personal)
              TextButton(
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                                title: const Text(
                                    'Удалить свою олимпиаду и подписку?'),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(c),
                                      child: const Text('Отмена')),
                                  TextButton(
                                      onPressed: () => Navigator.pop(c, true),
                                      child: const Text('Удалить'))
                                ]));
                    if (ok == true && context.mounted)
                      await library.removeOwn(source);
                  },
                  child: const Text('Удалить'))
          ])
        ]));
  }
}

class _Channel extends StatelessWidget {
  final LibraryController library;
  final Organizer source;
  final SourcePage page;
  const _Channel(this.library, this.source, this.page);
  @override
  Widget build(BuildContext context) {
    final snap = library.snapshot(source, page),
        error = library.error(source, page),
        entries = snap?.entries ?? const <Publication>[];
    return ExpansionTile(
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: library.pages(source).length == 1,
        title: Text('${switch (page.kind) {
          PageKind.news => "Новости",
          PageKind.materials => "Материалы",
          PageKind.discover => "Публикации"
        }} · ${entries.length}'),
        subtitle: Text([
          if (error != null) error,
          if (snap != null)
            'Сохранено: ${MeshDateUtils.formatActualAsOf(snap.checked)}',
          if (snap == null && error == null) '${page.url.host}'
        ].join('\n')),
        children: [
          if (snap != null && entries.isEmpty)
            const Text(
                'На этой странице не найдены открытые публикации или файлы.'),
          for (final e in entries)
            PublicationTile(e, library.publicClient, key: ValueKey(e.url)),
          TextButton(
              onPressed: () => launchExternalUrl(context, '${page.url}'),
              child: const Text('Страница источника'))
        ]);
  }
}

import 'publication_tile.dart';
import 'package:flutter/material.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../ui/widgets/cdz_browser_sheet.dart' show launchExternalUrl;
import 'library_controller.dart';
import 'library_models.dart';
import 'source_editor.dart';

class OrganizerCard extends StatelessWidget {
  final LibraryController library;
  final Organizer source;
  final bool initiallyExpanded;
  const OrganizerCard(this.library, this.source, {super.key, this.initiallyExpanded=false});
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
    final cs = Theme.of(context).colorScheme;
    final followed = library.following.contains(source.id),
        pages = library.pages(source);
    final favorite = library.favorites.contains(source.id);
    final starColor = favorite
        ? (Theme.of(context).brightness == Brightness.dark
            ? MeshTheme.markThree
            : const Color(0xFF8A5A14))
        : cs.onSurfaceVariant;
    return Material(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        iconColor: cs.onSurfaceVariant,
        collapsedIconColor: cs.onSurfaceVariant,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        onExpansionChanged: (v) {
          if (v) library.refresh(source);
        },
        leading: _StarButton(
          active: favorite,
          color: starColor,
          tooltip: favorite ? 'Убрать из избранного' : 'В избранное',
          onTap: () => library.favorite(source, !favorite),
        ),
        title: Text(
          source.title,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            height: 1.25,
            color: cs.onSurface,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            source.subjects.isEmpty ? 'Свой источник' : source.subjects,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.8,
              height: 1.3,
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
        children: [
          _FollowRow(
            followed: followed,
            onChanged: (v) => library.follow(source, v),
          ),
          if (source.sites.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 7,
              children: [
                for (final u in source.sites)
                  _SiteChip(
                    label: u.host == 'unecon.ru'
                        ? 'Страница соорганизатора · СПбГЭУ'
                        : u.host == 'olympiad.gazprom.ru'
                            ? 'Регистрация · основной сайт Газпрома'
                            : 'Сайт · ${u.host}${source.sites.length > 1 ? u.path : ''}',
                    onTap: () => launchExternalUrl(context, '$u'),
                  ),
              ],
            ),
          ],
          if (pages.isEmpty) ...[
            const SizedBox(height: 8),
            const _QuietNotice(
                text:
                    'Сайт есть в каталоге. Лента не подключена: можно добавить страницу новостей или заданий.'),
          ],
          if (library.busy(source)) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: const LinearProgressIndicator(minHeight: 3),
            ),
          ],
          if (source.references.isNotEmpty) ...[
            const SizedBox(height: 8),
            _Panel(
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
                childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                iconColor: cs.onSurfaceVariant,
                collapsedIconColor: cs.onSurfaceVariant,
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                leading: _SoftBadge(icon: Icons.bookmark_rounded, color: cs.primary),
                title: Text(
                  'Из подборки 2026/27',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                subtitle: Text(
                  'Проверенные ссылки, доступны до обновления ленты',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                children: [
                  for (final e in source.references)
                    PublicationTile(e, library.publicClient,
                        key: ValueKey(e.url))
                ],
              ),
            ),
          ],
          for (final p in pages) ...[
            const SizedBox(height: 8),
            _Channel(library, source, p),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (pages.isNotEmpty)
                _ActionButton(
                  icon: Icons.refresh_rounded,
                  label: 'Обновить',
                  tone: _ActionTone.accent,
                  onTap: library.busy(source)
                      ? null
                      : () => library.refresh(source, force: true),
                ),
              _ActionButton(
                icon: source.personal
                    ? Icons.edit_outlined
                    : Icons.tune_rounded,
                label: source.personal ? 'Редактировать' : 'Мои источники',
                onTap: () => _edit(context),
              ),
              if (source.personal)
                _ActionButton(
                  icon: Icons.delete_outline_rounded,
                  label: 'Удалить',
                  tone: _ActionTone.danger,
                  onTap: () async {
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
                                      style: TextButton.styleFrom(
                                          foregroundColor:
                                              Theme.of(c).colorScheme.error),
                                      onPressed: () => Navigator.pop(c, true),
                                      child: const Text('Удалить'))
                                ]));
                    if (ok == true && context.mounted)
                      await library.removeOwn(source);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Channel extends StatelessWidget {
  final LibraryController library;
  final Organizer source;
  final SourcePage page;
  const _Channel(this.library, this.source, this.page);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final snap = library.snapshot(source, page),
        error = library.error(source, page),
        entries = snap?.entries ?? const <Publication>[];
    final (icon, accent) = switch (page.kind) {
      PageKind.news => (Icons.newspaper_rounded, cs.primary),
      PageKind.materials => (Icons.description_outlined, cs.tertiary),
      PageKind.discover => (Icons.public_rounded, cs.secondary),
    };
    return _Panel(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        initiallyExpanded: library.pages(source).length == 1,
        iconColor: cs.onSurfaceVariant,
        collapsedIconColor: cs.onSurfaceVariant,
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        leading: _SoftBadge(icon: icon, color: accent),
        title: Text(
          '${switch (page.kind) {
            PageKind.news => "Новости",
            PageKind.materials => "Материалы",
            PageKind.discover => "Публикации"
          }} · ${entries.length}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            [
              if (error != null) error,
              if (snap != null)
                'Сохранено: ${MeshDateUtils.formatActualAsOf(snap.checked)}',
              if (snap == null && error == null) '${page.url.host}'
            ].join('\n'),
            style: TextStyle(
              fontSize: 11.5,
              height: 1.32,
              color: error != null ? cs.onSurface : cs.onSurfaceVariant,
            ),
          ),
        ),
        children: [
          if (snap != null && entries.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: _QuietNotice(
                  text:
                      'На этой странице не найдены открытые публикации или файлы.'),
            ),
          for (final e in entries)
            PublicationTile(e, library.publicClient, key: ValueKey(e.url)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: cs.primary,
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, 34),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                textStyle:
                    const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              onPressed: () => launchExternalUrl(context, '${page.url}'),
              icon: const Icon(Icons.open_in_new_rounded, size: 15),
              label: const Text('Страница источника'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({required this.child});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _SoftBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _SoftBadge({required this.icon, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 17, color: color),
    );
  }
}

class _StarButton extends StatelessWidget {
  final bool active;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;
  const _StarButton({
    required this.active,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: active
                      ? color.withValues(alpha: 0.16)
                      : cs.onSurfaceVariant.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(
                  child: Icon(
                    active ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 21,
                    color: active ? color : cs.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FollowRow extends StatelessWidget {
  final bool followed;
  final ValueChanged<bool> onChanged;
  const _FollowRow({required this.followed, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Material(
        color: followed
            ? cs.primary.withValues(alpha: 0.10)
            : cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
              color: followed
                  ? cs.primary.withValues(alpha: 0.35)
                  : cs.outlineVariant.withValues(alpha: 0.7)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onChanged(!followed),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
            child: Row(children: [
              Icon(Icons.rss_feed_rounded,
                  size: 16,
                  color: followed ? cs.primary : cs.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Подписка на публикации',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ),
              Switch(
                value: followed,
                onChanged: onChanged,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SiteChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _SiteChip({required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.8)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: cs.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.open_in_new_rounded, size: 14, color: cs.primary),
            ]),
          ),
        ),
      ),
    );
  }
}

class _QuietNotice extends StatelessWidget {
  final String text;
  const _QuietNotice({required this.text});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.info_outline_rounded,
              size: 15, color: cs.onSurfaceVariant),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
      ]),
    );
  }
}

enum _ActionTone { neutral, accent, danger }

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final _ActionTone tone;
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone = _ActionTone.neutral,
  });
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final bg = switch (tone) {
      _ActionTone.accent => cs.primary.withValues(alpha: 0.12),
      _ActionTone.danger => cs.error.withValues(alpha: 0.10),
      _ActionTone.neutral => cs.surfaceContainerHigh,
    };
    final fg = switch (tone) {
      _ActionTone.accent => cs.primary,
      _ActionTone.danger => cs.error,
      _ActionTone.neutral => cs.onSurface,
    };
    final border = switch (tone) {
      _ActionTone.accent => cs.primary.withValues(alpha: 0.30),
      _ActionTone.danger => cs.error.withValues(alpha: 0.28),
      _ActionTone.neutral => cs.outlineVariant.withValues(alpha: 0.75),
    };
    final effectiveFg =
        enabled ? fg : cs.onSurfaceVariant.withValues(alpha: 0.6);
    return Material(
      color: enabled ? bg : cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: enabled ? border : cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 15, color: effectiveFg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: effectiveFg,
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

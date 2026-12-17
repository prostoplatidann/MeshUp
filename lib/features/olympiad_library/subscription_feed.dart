import 'package:flutter/material.dart';
import '../../core/utils/date_utils.dart';
import 'library_models.dart';
import 'library_controller.dart';
import 'publication_tile.dart';

/// No inferred publication date: show the feed date if provided, otherwise
/// preserve the organizer's order and label when the page was last fetched.
class SubscriptionFeed extends StatefulWidget {
  final LibraryController library;
  const SubscriptionFeed(this.library, {super.key});
  @override
  State<SubscriptionFeed> createState() => _SubscriptionFeedState();
}

class _SubscriptionFeedState extends State<SubscriptionFeed> {
  PublicationKind kind = PublicationKind.news;
  @override
  Widget build(BuildContext context) {
    final lib = widget.library,
        rows = <({Publication item, String origin})>[],
        seen = <Uri>{};
    var failures = 0;
    bool busy = false;
    for (final s
        in lib.sources.values.where((s) => lib.following.contains(s.id))) {
      busy |= lib.busy(s);
      for (final p in lib.pages(s)) {
        final snap = lib.snapshot(s, p);
        if (lib.error(s, p) != null) failures++;
        if (snap == null) continue;
        for (final e in snap.entries)
          if (e.kind == kind && seen.add(e.url))
            rows.add((
              item: e,
              origin:
                  '${s.title} · сохранено ${MeshDateUtils.formatActualAsOf(snap.checked)}'
            ));
      }
      for (final e in s.references)
        if (e.kind == kind && seen.add(e.url))
          rows.add((item: e, origin: '${s.title} · из подборки 2026/27'));
    }
    return RefreshIndicator(
        onRefresh: () => lib.refreshFollowing(force: true),
        child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: rows.length + 1,
            itemBuilder: (context, i) {
              if (i > 0)
                return PublicationTile(rows[i - 1].item, lib.publicClient,
                    origin: rows[i - 1].origin,
                    key: ValueKey(rows[i - 1].item.url));
              final cs = Theme.of(context).colorScheme;
              Widget seg(PublicationKind k, String label) => Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: Material(
                      color: kind == k
                          ? cs.primary.withValues(alpha: 0.16)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                          onTap: () => setState(() => kind = k),
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              child: Text(label,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: kind == k
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: kind == k
                                          ? cs.primary
                                          : cs.onSurfaceVariant))))));
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                                color: cs.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                    color: cs.outlineVariant
                                        .withValues(alpha: 0.5))),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              seg(PublicationKind.news, 'Новости'),
                              seg(PublicationKind.material, 'Материалы')
                            ])))),
                if (busy)
                  Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                              minHeight: 3,
                              backgroundColor: cs.surfaceContainerLow,
                              color: cs.primary))),
                if (failures > 0)
                  Container(
                      margin: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: cs.error.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: cs.error.withValues(alpha: 0.30))),
                      child: Row(children: [
                        Icon(Icons.cloud_off_rounded,
                            size: 18, color: cs.error),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(
                                'Не обновились источники: $failures. Потяните вниз, чтобы повторить.',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.3))),
                      ])),
                if (rows.isEmpty)
                  Container(
                      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 22),
                      decoration: BoxDecoration(
                          color: cs.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.55))),
                      child: Row(children: [
                        Icon(Icons.inbox_rounded,
                            size: 20, color: cs.onSurfaceVariant),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(
                                lib.following.isEmpty
                                    ? 'Включите подписку на публикации в карточке олимпиады.'
                                    : 'В выбранных источниках пока нет таких публикаций.',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    color: cs.onSurfaceVariant))),
                      ]))
              ]);
            }));
  }
}

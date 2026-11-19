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
              return Column(children: [
                SegmentedButton<PublicationKind>(segments: const [
                  ButtonSegment(
                      value: PublicationKind.news, label: Text('Новости')),
                  ButtonSegment(
                      value: PublicationKind.material, label: Text('Материалы'))
                ], selected: {
                  kind
                }, onSelectionChanged: (v) => setState(() => kind = v.first)),
                if (busy) const LinearProgressIndicator(),
                if (failures > 0)
                  Text(
                      'Не обновились источники: $failures. Потяните вниз, чтобы повторить.'),
                if (rows.isEmpty)
                  Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(lib.following.isEmpty
                          ? 'Включите подписку на публикации в карточке олимпиады.'
                          : 'В выбранных источниках пока нет таких публикаций.'))
              ]);
            }));
  }
}

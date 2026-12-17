import 'catalogue_topics.dart';
import 'practice_tasks.dart';
import '../../core/models/practice_grade.dart';
import '../../core/utils/app_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetBundle;
import '../../state/app_controller.dart';
import '../../ui/widgets/cdz_browser_sheet.dart' show launchExternalUrl;
import 'library_controller.dart';
import 'library_models.dart';
import 'organizer_card.dart';
import 'source_editor.dart';
import 'subscription_feed.dart';

enum _View { catalogue, favorites, practice, subscriptions, feed }

/// Opens the catalogue screen; [direction] preselects one catalogue folder,
/// [favorites] opens the starred list directly (folder cards in «Олимпиады»).
Future<void> openOlympiadLibrary(BuildContext context, AppController ctrl,
    {String? direction, bool favorites = false}) {
  final bundle = DefaultAssetBundle.of(context);
  return Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ListenableBuilder(
          listenable: ctrl,
          builder: (context, _) {
            final profile = ctrl.profile, child = ctrl.activeChild;
            if (!ctrl.isDemo &&
                (!ctrl.isAuthenticated || profile == null || child == null))
              return const Scaffold(
                  body: SafeArea(
                      child: Center(
                          child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                  'Для подписок выберите профиль ученика',
                                  textAlign: TextAlign.center)))));
            final owner =
                ctrl.isDemo ? 'demo' : '${profile!.profileId}.${child!.id}';
            return _LibraryScreen(
                owner, PracticeGrade.profile(child?.className), bundle,
                key: ValueKey(owner),
                initialDirection: direction,
                initialFavorites: favorites);
          })));
}

class _LibraryScreen extends StatefulWidget {
  final String owner;
  final int? profileGrade;
  final AssetBundle bundle;
  final String? initialDirection;
  final bool initialFavorites;
  const _LibraryScreen(this.owner, this.profileGrade, this.bundle,
      {super.key, this.initialDirection, this.initialFavorites = false});
  @override
  State<_LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<_LibraryScreen> {
  late final library = LibraryController(widget.owner,
      asset: () => widget.bundle.loadString(LibraryController.assetPath));
  late final load = library.init();
  String query = '', subject = '';
  late String direction = widget.initialDirection ?? '';
  int? gradeOverride;
  late _View view =
      widget.initialFavorites ? _View.favorites : _View.catalogue;
  final search = TextEditingController();
  bool get onlyFollowed => view == _View.subscriptions;
  @override
  void dispose() {
    search.dispose();
    library.dispose();
    super.dispose();
  }

  Future<void> add() async {
    if (library.sources.values.where((s) => s.personal).length >= 50) {
      showAppSnackBar(context,
          const SnackBar(content: Text('Можно добавить до 50 своих олимпиад')));
      return;
    }
    final draft = await editSource(context);
    if (!mounted || draft == null) return;
    final source = Organizer('own-${DateTime.now().microsecondsSinceEpoch}',
        draft.title, '', [draft.site], draft.pages);
    setState(() {
      view = _View.subscriptions;
      search.clear();
      query = '';
    });
    await library.saveOwn(source);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
      future: load,
      builder: (context, state) => ListenableBuilder(
          listenable: library,
          builder: (context, _) {
            String norm(String s) => s.toLowerCase().replaceAll('ё', 'е');
            final cs = Theme.of(context).colorScheme;
            final all = library.sources.values;
            final subjects =
                all.expand(CatalogueTopics.subjects).toSet().toList()..sort();
            final shown = all
                .where((s) =>
                    (!onlyFollowed || library.following.contains(s.id)) &&
                    (view != _View.favorites ||
                        library.favorites.contains(s.id)) &&
                    (subject.isEmpty ||
                        CatalogueTopics.subjects(s).contains(subject)) &&
                    (direction.isEmpty ||
                        CatalogueTopics.groups(s).contains(direction)) &&
                    norm('${s.title} ${s.subjects} ${s.sites.join(' ')}')
                        .contains(norm(query.trim())))
                .toList()
              ..sort((a, b) => a.title.compareTo(b.title));
            final groups = <String, List<Organizer>>{};
            for (final s in shown)
              (groups[CatalogueTopics.section(s)] ??= []).add(s);
            final sections = [
              for (final title in [
                ...CatalogueTopics.directions.keys,
                'Многопрофильные',
                'Без направления'
              ])
                if (groups[title] != null) ...<Object>[title, ...groups[title]!]
            ];
            final topicBrowser = view != _View.feed && view != _View.practice;
            return Scaffold(
                appBar: AppBar(
                    title: const Text('Каталог олимпиад'),
                    actions: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: IconButton(
                            tooltip: 'Добавить свой источник',
                            onPressed: library.ready ? add : null,
                            style: IconButton.styleFrom(
                                backgroundColor:
                                    cs.primary.withValues(alpha: 0.12),
                                foregroundColor: cs.primary,
                                disabledBackgroundColor: cs.onSurfaceVariant
                                    .withValues(alpha: 0.08),
                                disabledForegroundColor: cs.onSurfaceVariant,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12))),
                            icon: const Icon(Icons.add_rounded)),
                      )
                    ]),
                body: !library.ready
                    ? _LibraryStatus(
                        loading: !state.hasError,
                        message: 'Не удалось прочитать локальный каталог')
                    : SafeArea(
                        top: false,
                        child: Column(children: [
                          _LibraryTabs(
                              view: view,
                              favorites: library.favorites.length,
                              subscriptions: library.following.length,
                              onChanged: (v) => setState(() => view = v)),
                          Expanded(
                              child: view == _View.feed
                                  ? SubscriptionFeed(library)
                                  : !topicBrowser
                                      ? PracticeTasks(library,
                                          grade: gradeOverride ??
                                              widget.profileGrade ??
                                              0,
                                          profile: widget.profileGrade,
                                          onGrade: (n) =>
                                              setState(() => gradeOverride = n))
                                      : RefreshIndicator(
                                          onRefresh: () => library
                                              .refreshFollowing(force: true),
                                          child: ListView.builder(
                                              key: PageStorageKey(view),
                                              physics:
                                                  const AlwaysScrollableScrollPhysics(),
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      14, 2, 14, 24),
                                              itemCount: sections.length + 1,
                                              itemBuilder: (context, i) {
                                                if (i == 0)
                                                  return Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                        const SizedBox(
                                                            height: 4),
                                                        TextField(
                                                            controller: search,
                                                            textInputAction:
                                                                TextInputAction
                                                                    .search,
                                                            decoration:
                                                                InputDecoration(
                                                              prefixIcon: Icon(
                                                                  Icons
                                                                      .search_rounded,
                                                                  color: cs
                                                                      .onSurfaceVariant),
                                                              labelText:
                                                                  'Название, предмет или сайт',
                                                            ),
                                                            onChanged: (v) =>
                                                                setState(() =>
                                                                    query = v)),
                                                        const SizedBox(
                                                            height: 10),
                                                        SingleChildScrollView(
                                                          scrollDirection:
                                                              Axis.horizontal,
                                                          clipBehavior:
                                                              Clip.none,
                                                          child: Row(children: [
                                                            _FilterPill(
                                                              value: direction,
                                                              hint:
                                                                  'Все направления',
                                                              items:
                                                                  CatalogueTopics
                                                                      .directions
                                                                      .keys,
                                                              onChanged: (v) =>
                                                                  setState(() =>
                                                                      direction =
                                                                          v),
                                                            ),
                                                            const SizedBox(
                                                                width: 8),
                                                            _FilterPill(
                                                              value: subject,
                                                              hint:
                                                                  'Все предметы',
                                                              items: subjects,
                                                              onChanged: (v) =>
                                                                  setState(() =>
                                                                      subject =
                                                                          v),
                                                            ),
                                                          ]),
                                                        ),
                                                        if (view ==
                                                            _View.catalogue)
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                                    top: 8),
                                                            child: Align(
                                                              alignment:
                                                                  Alignment
                                                                      .centerLeft,
                                                              child:
                                                                  TextButton.icon(
                                                                style: TextButton
                                                                    .styleFrom(
                                                                  foregroundColor:
                                                                      cs.onSurfaceVariant,
                                                                  backgroundColor:
                                                                      cs.surfaceContainerLow,
                                                                  padding:
                                                                      const EdgeInsets
                                                                          .symmetric(
                                                                          horizontal:
                                                                              11,
                                                                          vertical:
                                                                              7),
                                                                  minimumSize:
                                                                      const Size(
                                                                          0, 34),
                                                                  tapTargetSize:
                                                                      MaterialTapTargetSize
                                                                          .shrinkWrap,
                                                                  visualDensity:
                                                                      VisualDensity
                                                                          .compact,
                                                                  shape:
                                                                      RoundedRectangleBorder(
                                                                    borderRadius:
                                                                        BorderRadius
                                                                            .circular(
                                                                                11),
                                                                    side: BorderSide(
                                                                        color:
                                                                            cs.outlineVariant),
                                                                  ),
                                                                  textStyle:
                                                                      const TextStyle(
                                                                          fontSize:
                                                                              12,
                                                                          fontWeight:
                                                                              FontWeight
                                                                                  .w600,
                                                                          height:
                                                                              1.25),
                                                                ),
                                                                onPressed: () =>
                                                                    launchExternalUrl(
                                                                        context,
                                                                        'https://rsr-olymp.ru/'),
                                                                icon: const Icon(
                                                                    Icons
                                                                        .open_in_new_rounded,
                                                                    size: 14),
                                                                label: Text(
                                                                    'Перечень РСОШ ${library.season} · первоисточник'),
                                                              ),
                                                            ),
                                                          ),
                                                        if (shown.isEmpty)
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                                    top: 16),
                                                            child: _EmptyNotice(
                                                              icon: query
                                                                          .isNotEmpty ||
                                                                      subject
                                                                          .isNotEmpty ||
                                                                      direction
                                                                          .isNotEmpty
                                                                  ? Icons
                                                                      .search_off_rounded
                                                                  : onlyFollowed
                                                                      ? Icons
                                                                          .notifications_none_rounded
                                                                      : Icons
                                                                          .star_border_rounded,
                                                              text: query
                                                                          .isNotEmpty ||
                                                                      subject
                                                                          .isNotEmpty ||
                                                                      direction
                                                                          .isNotEmpty
                                                                  ? 'Нет олимпиад с такими фильтрами'
                                                                  : onlyFollowed
                                                                      ? 'Включите подписку в карточке олимпиады.'
                                                                      : 'Нажмите звезду у нужной олимпиады в каталоге.',
                                                            ),
                                                          ),
                                                        const SizedBox(
                                                            height: 4),
                                                      ]);
                                                final row = sections[i - 1];
                                                if (row is String)
                                                  return Padding(
                                                      padding: const EdgeInsets
                                                          .fromLTRB(4, 18, 4, 8),
                                                      child: Row(children: [
                                                        Container(
                                                          width: 3,
                                                          height: 14,
                                                          decoration:
                                                              BoxDecoration(
                                                            color: cs.primary,
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        2),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 8),
                                                        Expanded(
                                                          child: Text(
                                                              '$row · ${groups[row]!.length}',
                                                              maxLines: 2,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                letterSpacing:
                                                                    0.1,
                                                                color: cs
                                                                    .onSurface,
                                                              )),
                                                        ),
                                                      ]));
                                                final source = row as Organizer;
                                                return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            bottom: 8),
                                                    child: OrganizerCard(
                                                        library, source,
                                                        key: ValueKey(
                                                            source.id)));
                                              })))
                        ])));
          }));
}

class _LibraryTabs extends StatelessWidget {
  final _View view;
  final int favorites;
  final int subscriptions;
  final ValueChanged<_View> onChanged;
  const _LibraryTabs({
    required this.view,
    required this.favorites,
    required this.subscriptions,
    required this.onChanged,
  });

  String _label(_View v) => switch (v) {
        _View.catalogue => 'Каталог',
        _View.favorites => 'Избранное · $favorites',
        _View.subscriptions => 'Подписки · $subscriptions',
        _View.feed => 'Лента',
        _View.practice => 'Практика',
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final v in _View.values)
              Padding(
                padding: EdgeInsets.only(
                    right: v == _View.values.last ? 0 : 2),
                child: _TabPill(
                  label: _label(v),
                  selected: v == view,
                  onTap: () => onChanged(v),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? cs.surfaceContainerHighest : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? cs.primary : cs.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Warm tonal dropdown pill: the selected value is highlighted with a soft
/// primary tint instead of a bare underline.
class _FilterPill extends StatelessWidget {
  final String value;
  final String hint;
  final Iterable<String> items;
  final ValueChanged<String> onChanged;
  const _FilterPill({
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = value.isNotEmpty;
    final options = ['', ...items];
    final menuWidth =
        (MediaQuery.sizeOf(context).width - 28).clamp(200.0, 360.0).toDouble();
    return PopupMenuButton<String>(
      tooltip: hint,
      initialValue: value,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: cs.surfaceContainerHigh,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: cs.outlineVariant),
      ),
      constraints: BoxConstraints(
        minWidth: 200,
        maxWidth: menuWidth,
        maxHeight: 420,
      ),
      itemBuilder: (context) => [
        for (final key in options)
          PopupMenuItem<String>(
            value: key,
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: Text(
                  key.isEmpty ? hint : key,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight:
                        key == value ? FontWeight.w700 : FontWeight.w500,
                    color: key == value ? cs.primary : cs.onSurface,
                  ),
                ),
              ),
              if (key == value) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, size: 17, color: cs.primary),
              ],
            ]),
          ),
      ],
      child: Ink(
        decoration: BoxDecoration(
          color: active
              ? cs.primary.withValues(alpha: 0.12)
              : cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: active
                  ? cs.primary.withValues(alpha: 0.42)
                  : cs.outlineVariant),
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: Text(
              active ? value : hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? cs.primary : cs.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 2),
          Icon(Icons.keyboard_arrow_down_rounded,
              size: 18, color: active ? cs.primary : cs.onSurfaceVariant),
        ]),
      ),
    );
  }
}

class _EmptyNotice extends StatelessWidget {
  final IconData icon;
  final String text;
  const _EmptyNotice({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: cs.onSurfaceVariant.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: cs.onSurfaceVariant),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.8,
                height: 1.35,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _LibraryStatus extends StatelessWidget {
  final bool loading;
  final String message;
  const _LibraryStatus({required this.loading, required this.message});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: loading
            ? const SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(strokeWidth: 2.8),
              )
            : Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cs.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child:
                        Icon(Icons.error_outline_rounded, size: 19, color: cs.error),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      message,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ]),
              ),
      ),
    );
  }
}

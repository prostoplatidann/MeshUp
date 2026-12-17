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
                  body: Center(
                      child: Text('Для подписок выберите профиль ученика')));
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
            Widget filter(String value, String hint, Iterable<String> items,
                    ValueChanged<String> change) =>
                DropdownButton<String>(
                    isExpanded: true,
                    value: value,
                    onChanged: (v) {
                      if (v != null) setState(() => change(v));
                    },
                    items: [
                      for (final key in ['', ...items])
                        DropdownMenuItem(
                            value: key,
                            child: Text(key.isEmpty ? hint : key,
                                overflow: TextOverflow.ellipsis))
                    ]);
            return Scaffold(
                appBar: AppBar(title: const Text('Каталог олимпиад'), actions: [
                  IconButton(
                      tooltip: 'Добавить свой источник',
                      onPressed: library.ready ? add : null,
                      icon: const Icon(Icons.add))
                ]),
                body: !library.ready
                    ? Center(
                        child: state.hasError
                            ? const Text(
                                'Не удалось прочитать локальный каталог')
                            : const CircularProgressIndicator())
                    : SafeArea(
                        top: false,
                        child: Column(children: [
                          SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(children: [
                                for (final v in _View.values)
                                  Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                          label: Text(switch (v) {
                                            _View.catalogue => 'Каталог',
                                            _View.favorites =>
                                              'Избранное · ${library.favorites.length}',
                                            _View.subscriptions =>
                                              'Подписки · ${library.following.length}',
                                            _View.feed => 'Лента',
                                            _View.practice => 'Практика'
                                          }),
                                          selected: v == view,
                                          onSelected: (_) =>
                                              setState(() => view = v)))
                              ])),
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
                                                      12, 4, 12, 20),
                                              itemCount: sections.length + 1,
                                              itemBuilder: (context, i) {
                                                if (i == 0)
                                                  return Column(children: [
                                                    TextField(
                                                        controller: search,
                                                        decoration:
                                                            const InputDecoration(
                                                                prefixIcon:
                                                                    Icon(Icons
                                                                        .search),
                                                                labelText:
                                                                    'Название, предмет или сайт'),
                                                        onChanged: (v) =>
                                                            setState(() =>
                                                                query = v)),
                                                    Row(children: [
                                                      Expanded(
                                                          child: filter(
                                                              direction,
                                                              'Все направления',
                                                              CatalogueTopics
                                                                  .directions
                                                                  .keys,
                                                              (v) => direction =
                                                                  v)),
                                                      const SizedBox(width: 12),
                                                      Expanded(
                                                          child: filter(
                                                              subject,
                                                              'Все предметы',
                                                              subjects,
                                                              (v) =>
                                                                  subject = v))
                                                    ]),
                                                    if (view == _View.catalogue)
                                                      TextButton(
                                                          onPressed: () =>
                                                              launchExternalUrl(
                                                                  context,
                                                                  'https://rsr-olymp.ru/'),
                                                          child: Text(
                                                              'Перечень РСОШ ${library.season} · первоисточник')),
                                                    if (shown.isEmpty)
                                                      Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .all(18),
                                                          child: Text(query
                                                                      .isNotEmpty ||
                                                                  subject
                                                                      .isNotEmpty ||
                                                                  direction
                                                                      .isNotEmpty
                                                              ? 'Нет олимпиад с такими фильтрами'
                                                              : onlyFollowed
                                                                  ? 'Включите подписку в карточке олимпиады.'
                                                                  : 'Нажмите звезду у нужной олимпиады в каталоге.'))
                                                  ]);
                                                final row = sections[i - 1];
                                                if (row is String)
                                                  return Padding(
                                                      padding: const EdgeInsets
                                                          .fromLTRB(
                                                          4, 18, 4, 4),
                                                      child: Text(
                                                          '$row · ${groups[row]!.length}',
                                                          style: Theme.of(
                                                                  context)
                                                              .textTheme
                                                              .titleMedium));
                                                final source = row as Organizer;
                                                return OrganizerCard(
                                                    library, source,
                                                    key: ValueKey(source.id));
                                              })))
                        ])));
          }));
}

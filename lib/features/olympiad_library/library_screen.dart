import 'package:flutter/material.dart';
import '../../state/app_controller.dart';
import '../../ui/widgets/cdz_browser_sheet.dart' show launchExternalUrl;
import 'library_controller.dart';
import 'library_models.dart';
import 'organizer_card.dart';
import 'source_editor.dart';
import 'subscription_feed.dart';

enum _View { catalogue, subscriptions, feed }

Future<void> openOlympiadLibrary(BuildContext context, AppController ctrl) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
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
              return _LibraryScreen(owner, key: ValueKey(owner));
            })));

class _LibraryScreen extends StatefulWidget {
  final String owner;
  const _LibraryScreen(this.owner, {super.key});
  @override
  State<_LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<_LibraryScreen> {
  late final library = LibraryController(widget.owner);
  late final load = library.init();
  String query = '';
  _View view = _View.catalogue;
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
      ScaffoldMessenger.of(context).showSnackBar(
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
            final shown = library.sources.values
                .where((s) =>
                    (!onlyFollowed || library.following.contains(s.id)) &&
                    norm('${s.title} ${s.subjects} ${s.sites.join(' ')}')
                        .contains(norm(query.trim())))
                .toList();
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
                    : Column(children: [
                        if (view != _View.feed)
                          Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: TextFormField(
                                  controller: search,
                                  decoration: const InputDecoration(
                                      prefixIcon: Icon(Icons.search),
                                      labelText: 'Название, предмет или сайт'),
                                  onChanged: (s) => setState(() => query = s))),
                        Wrap(spacing: 8, children: [
                          ChoiceChip(
                              label: Text('Все · ${library.sources.length}'),
                              selected: view == _View.catalogue,
                              onSelected: (_) =>
                                  setState(() => view = _View.catalogue)),
                          ChoiceChip(
                              label: Text(
                                  'Подписки · ${library.following.length}'),
                              selected: onlyFollowed,
                              onSelected: (_) =>
                                  setState(() => view = _View.subscriptions)),
                          ChoiceChip(
                              label: const Text('Лента'),
                              selected: view == _View.feed,
                              onSelected: (_) =>
                                  setState(() => view = _View.feed))
                        ]),
                        Expanded(
                            child: view == _View.feed
                                ? SubscriptionFeed(library)
                                : RefreshIndicator(
                                    onRefresh: () =>
                                        library.refreshFollowing(force: true),
                                    child: ListView.builder(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                            12, 4, 12, 24),
                                        itemCount: shown.length + 1,
                                        itemBuilder: (context, i) {
                                          if (i > 0)
                                            return OrganizerCard(
                                                library, shown[i - 1],
                                                key: ValueKey(shown[i - 1].id));
                                          return Column(children: [
                                            if (!onlyFollowed)
                                              TextButton(
                                                  onPressed: () =>
                                                      launchExternalUrl(context,
                                                          'https://rsr-olymp.ru/'),
                                                  child: Text(
                                                      'Перечень РСОШ ${library.season} · первоисточник')),
                                            if (shown.isEmpty)
                                              Padding(
                                                  padding:
                                                      const EdgeInsets.all(24),
                                                  child: Text(query.isNotEmpty
                                                      ? 'Ничего не найдено'
                                                      : 'Нажмите звезду рядом с олимпиадой. Её источники будут обновляться при входе в каталог.'))
                                          ]);
                                        })))
                      ]));
          }));
}

part of 'native_sections.dart';

enum _GameTab {
  earn('Заработать', MeshFeed.challenges),
  gifts('Подарить', MeshFeed.prizes),
  history('Отправленные', MeshFeed.sentGifts);

  final String label;
  final MeshFeed feed;
  const _GameTab(this.label, this.feed);
}

class GamificationScreen extends StatefulWidget {
  final AppController ctrl;
  const GamificationScreen(this.ctrl, {super.key});
  @override
  State<GamificationScreen> createState() => _GameState();
}

class _GameState extends State<GamificationScreen> with WidgetsBindingObserver {
  AppController get ctrl => widget.ctrl;
  static const store = 'https://school.mos.ru/diary/study/gamification';
  _GameTab tab = _GameTab.earn;
  final errors = <MeshFeed, String>{};
  String? recipientError;
  int run = 0, page = 1, selection = 0;
  bool loading = true, loadingPeers = false;
  List<GiftRecipient> peers = [];
  GiftRecipient? peer;
  String giftId = '';
  SectionSnapshot? snapshot(MeshFeed f, [int p = 1]) =>
      ctrl.cachedFeed(f, DateTime.now(), 0, p);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && !loading) refresh();
  }

  Future<void> refresh({bool more = false}) async {
    final generation = ++run, feed = tab.feed;
    if (!more) page = 1;
    setState(() {
      loading = true;
      errors.clear();
    });
    await Future.wait([
      if (!more) MeshFeed.gameProfile,
      if (!more) MeshFeed.gameRank,
      feed
    ].map((f) async {
      try {
        await ctrl.refreshNativeFeed(
            f, DateTime.now(), 0, f == feed ? page : 1);
      } catch (e) {
        if (mounted && generation == run) errors[f] = sectionError(e);
      }
    }));
    if (mounted && generation == run) setState(() => loading = false);
  }

  void resetGift() {
    selection++;
    giftId = '';
    peer = null;
    peers = [];
    recipientError = null;
    loadingPeers = false;
  }

  Future<void> selectGift(String id) async {
    setState(() {
      resetGift();
      giftId = id;
      loadingPeers = true;
    });
    final token = selection;
    try {
      final list = await ctrl.giftRecipients();
      if (mounted && selection == token) setState(() => peers = list);
    } catch (e) {
      if (mounted && selection == token)
        setState(() => recipientError = sectionError(e));
    } finally {
      if (mounted && selection == token) setState(() => loadingPeers = false);
    }
  }

  Future<void> chooseRecipient() async {
    final token = selection;
    final result = await showModalBottomSheet<GiftRecipient>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) {
          String query = '';
          return StatefulBuilder(builder: (context, update) {
            final matches = peers
                .where((p) => p.name.toLowerCase().contains(query))
                .toList();
            return FractionallySizedBox(
                heightFactor: .75,
                child: Padding(
                    padding: EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(context).bottom),
                    child: Column(children: [
                      const ListTile(title: Text('Кому подарить?')),
                      TextField(
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Имя одноклассника'),
                          onChanged: (v) =>
                              update(() => query = v.trim().toLowerCase())),
                      if (matches.isEmpty) const Text('Никого не найдено'),
                      Expanded(
                          child: ListView.builder(
                              itemCount: matches.length,
                              itemBuilder: (_, i) => ListTile(
                                  leading: const Icon(Icons.person_outline),
                                  title: Text(matches[i].name),
                                  onTap: () =>
                                      Navigator.pop(ctx, matches[i])))),
                    ])));
          });
        });
    if (mounted && token == selection && result != null)
      setState(() => peer = result);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final balance =
        snapshot(MeshFeed.gameProfile)?.records.firstOrNull?.value?.toInt();
    final place =
        snapshot(MeshFeed.gameRank)?.records.firstOrNull?.value?.toInt();
    final rows = [
      for (var i = 1; i <= page; i++) ...?snapshot(tab.feed, i)?.records
    ];
    final gift = rows
        .where((r) =>
            tab == _GameTab.gifts && r.reference == giftId && giftId.isNotEmpty)
        .firstOrNull;
    final buying = gift != null &&
        peer != null &&
        !loading &&
        !ctrl.isDemo &&
        errors[MeshFeed.gameProfile] == null &&
        errors[MeshFeed.prizes] == null &&
        balance != null &&
        gift.value != null &&
        balance >= gift.value!;
    final url = tab == _GameTab.gifts
        ? '$store?view=store${buying ? '&reward_id=$giftId' : ''}'
        : tab == _GameTab.history
            ? '$store/gifts?view=from-me'
            : '$store?view=tasks';
    return Scaffold(
        appBar: AppBar(title: const Text('Геймификация МЭШ'), actions: [
          IconButton(
              tooltip: 'Обновить',
              onPressed: loading ? null : () => refresh(),
              icon: const Icon(Icons.refresh))
        ]),
        body: RefreshIndicator(
            onRefresh: () => refresh(),
            child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (ctrl.isDemo)
                    const Text('ДЕМОНСТРАЦИЯ · звёзды и подарки учебные'),
                  Card(
                      color: cs.primaryContainer,
                      child: ListTile(
                          leading: const Icon(Icons.stars_rounded, size: 38),
                          title: Text(
                              balance == null
                                  ? 'Баланс пока неизвестен'
                                  : '$balance ★',
                              style:
                                  Theme.of(context).textTheme.headlineMedium),
                          subtitle: Text(place == null
                              ? 'Мои звёзды'
                              : 'Мои звёзды · $place место в игровом рейтинге'))),
                  Wrap(spacing: 8, children: [
                    for (final t in _GameTab.values)
                      ChoiceChip(
                          label: Text(t.label),
                          selected: t == tab,
                          onSelected: (_) {
                            if (t != tab) {
                              setState(() {
                                resetGift();
                                tab = t;
                              });
                              refresh();
                            }
                          })
                  ]),
                  if (loading) const LinearProgressIndicator(),
                  for (final e in errors.entries)
                    ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text(
                            '${e.key == MeshFeed.gameProfile ? 'Баланс' : e.key == MeshFeed.gameRank ? 'Рейтинг' : tab.label}: ${e.value}'),
                        subtitle: snapshot(e.key) == null
                            ? null
                            : const Text('Показаны сохранённые данные'),
                        trailing: IconButton(
                            icon: const Icon(Icons.refresh),
                            onPressed: () => refresh())),
                  if (tab == _GameTab.earn) ...[
                    const ListTile(
                        title: Text('За что дают звёзды'),
                        subtitle: Text(
                            'Откройте задание и выполните его в МЭШ. Звёзды начисляет МЭШ по условиям задания.')),
                    for (final work in rows)
                      Card(
                          child: ExpansionTile(
                              title: Text(work.title),
                              subtitle: Text([
                                work.kind,
                                if (work.value != null)
                                  'До ${work.value!.toInt()} ★',
                                if (work.until.isNotEmpty)
                                  'до ${MeshDateUtils.formatRuDate(work.until)}'
                              ].where((s) => s.isNotEmpty).join(' · ')),
                              children: [
                            if (work.description.isNotEmpty)
                              Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Text(work.description)),
                            for (final m in work.links.entries)
                              ListTile(
                                  leading:
                                      const Icon(Icons.play_lesson_outlined),
                                  title: Text(m.key),
                                  onTap: ctrl.isDemo
                                      ? null
                                      : () async {
                                          await openMeshSectionUrl(
                                              context, ctrl,
                                              title: m.key, url: m.value);
                                          if (mounted) await refresh();
                                        }),
                            if (work.links.isEmpty)
                              const ListTile(
                                  title:
                                      Text('МЭШ не вернула материалы задания')),
                          ])),
                  ] else if (tab == _GameTab.history) ...[
                    const ListTile(
                        title: Text('Отправленные подарки'),
                        subtitle: Text('Здесь только записи из истории МЭШ.')),
                    for (final r in rows)
                      ListTile(
                          leading: const Icon(Icons.card_giftcard),
                          title: Text(r.title),
                          subtitle: Text(MeshDateUtils.formatRuDate(r.day))),
                  ] else if (gift == null) ...[
                    const ListTile(
                        title: Text('1. Выберите подарок'),
                        subtitle: Text('Звёзды не списываются при выборе.')),
                    for (final g in rows)
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.redeem),
                              title: Text(g.title),
                              subtitle: Text(
                                  '${g.value?.toInt() ?? '—'} ★${balance != null && g.value != null && balance < g.value! ? ' · не хватает ${g.value!.toInt() - balance} ★' : ''}'),
                              enabled: !loading &&
                                  balance != null &&
                                  g.value != null &&
                                  balance >= g.value! &&
                                  !errors.containsKey(MeshFeed.gameProfile) &&
                                  !errors.containsKey(MeshFeed.prizes),
                              onTap: () => selectGift(g.reference))),
                  ] else ...[
                    Card(
                        child: ListTile(
                            leading: const Icon(Icons.redeem),
                            title: Text(gift.title),
                            subtitle: Text('${gift.value?.toInt()} ★'),
                            trailing: TextButton(
                                onPressed: () => setState(resetGift),
                                child: const Text('Изменить')))),
                    const ListTile(title: Text('2. Выберите одноклассника')),
                    if (loadingPeers)
                      const LinearProgressIndicator()
                    else if (recipientError != null)
                      ListTile(
                          title: Text(recipientError!),
                          trailing: IconButton(
                              icon: const Icon(Icons.refresh),
                              onPressed: () => selectGift(giftId)))
                    else if (peers.isEmpty)
                      const ListTile(
                          title: Text(
                              'В классе нет доступных получателей подарков'))
                    else
                      OutlinedButton.icon(
                          icon: const Icon(Icons.person_outline),
                          label: Text(peer?.name ?? 'Выбрать получателя'),
                          onPressed: chooseRecipient),
                    if (peer != null)
                      ListTile(
                          title: const Text('3. Подтвердите в МЭШ'),
                          subtitle: Text(ctrl.isDemo
                              ? 'В демонстрации отправка и списание звёзд недоступны.'
                              : 'В официальном магазине выберите получателя «${peer!.name}» и подтвердите подарок. Здесь звёзды не списаны. После возвращения проверьте историю.')),
                    if (peer != null && !ctrl.settings.showWebFallbackLink)
                      const Text(
                          'Переход к магазину отключён в настройках веб-версии.'),
                  ],
                  if (!loading && !errors.containsKey(tab.feed) && rows.isEmpty)
                    const ListTile(title: Text('МЭШ пока не вернула записей')),
                  if (!loading &&
                      gift == null &&
                      !ctrl.isDemo &&
                      !errors.containsKey(tab.feed) &&
                      (snapshot(tab.feed, page)?.records.length ?? 0) >= 50)
                    TextButton(
                        onPressed: () {
                          page++;
                          refresh(more: true);
                        },
                        child: const Text('Загрузить ещё')),
                  if (!ctrl.isDemo)
                    NativeWebFallbackFooter(
                        ctrl: ctrl,
                        url: url,
                        onReturn: () => refresh(),
                        label: buying
                            ? 'Перейти к подтверждению в магазине МЭШ'
                            : 'Открыть этот раздел в МЭШ'),
                ])));
  }
}

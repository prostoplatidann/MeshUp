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
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (ctx) {
          String query = '';
          return StatefulBuilder(builder: (context, update) {
            final cs = Theme.of(context).colorScheme;
            final matches = peers
                .where((p) => p.name.toLowerCase().contains(query))
                .toList();
            return FractionallySizedBox(
                heightFactor: .78,
                child: Padding(
                    padding: EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(context).bottom),
                    child: Column(children: [
                      const SizedBox(height: 10),
                      Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                              color: cs.outlineVariant,
                              borderRadius: BorderRadius.circular(2))),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                          child: Row(children: [
                            Container(
                                width: 38,
                                height: 38,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                    color: cs.secondary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12)),
                                child: Icon(Icons.person_add_alt_1_rounded,
                                    size: 19, color: cs.secondary)),
                            const SizedBox(width: 12),
                            const Expanded(
                                child: Text('Кому подарить?',
                                    style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        height: 1.2))),
                          ])),
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: TextField(
                              decoration: const InputDecoration(
                                  prefixIcon: Icon(Icons.search_rounded),
                                  hintText: 'Имя одноклассника',
                                  isDense: true),
                              onChanged: (v) =>
                                  update(() => query = v.trim().toLowerCase()))),
                      const SizedBox(height: 8),
                      Expanded(
                          child: matches.isEmpty
                              ? Center(
                                  child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Text('Никого не найдено',
                                          style: TextStyle(
                                              fontSize: 13,
                                              color: cs.onSurfaceVariant))))
                              : ListView.builder(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 4, 12, 12),
                                  itemCount: matches.length,
                                  itemBuilder: (_, i) {
                                    final p = matches[i];
                                    return Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 3),
                                        child: Material(
                                            color: cs.surfaceContainerHigh
                                                .withValues(alpha: 0.55),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            clipBehavior: Clip.antiAlias,
                                            child: InkWell(
                                                onTap: () =>
                                                    Navigator.pop(ctx, p),
                                                child: Padding(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 12,
                                                        vertical: 10),
                                                    child: Row(children: [
                                                      Container(
                                                          width: 34,
                                                          height: 34,
                                                          alignment:
                                                              Alignment.center,
                                                          decoration:
                                                              BoxDecoration(
                                                                  color: cs
                                                                      .primary
                                                                      .withValues(
                                                                          alpha:
                                                                              0.14),
                                                                  shape: BoxShape
                                                                      .circle),
                                                          child: Icon(
                                                              Icons
                                                                  .person_outline_rounded,
                                                              size: 18,
                                                              color:
                                                                  cs.primary)),
                                                      const SizedBox(width: 11),
                                                      Expanded(
                                                          child: Text(p.name,
                                                              style: const TextStyle(
                                                                  fontSize: 14,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600))),
                                                      Icon(
                                                          Icons
                                                              .chevron_right_rounded,
                                                          size: 19,
                                                          color: cs
                                                              .onSurfaceVariant),
                                                    ])))));
                                  })),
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
        appBar: AppBar(title: ChromeTitle(ctrl, 'game', 'Геймификация МЭШ'), actions: [
          IconButton(
              tooltip: 'Обновить',
              onPressed: loading ? null : () => refresh(),
              icon: const Icon(Icons.refresh_rounded))
        ]),
        body: RefreshIndicator(
            onRefresh: () => refresh(),
            child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (ctrl.isDemo)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('ДЕМОНСТРАЦИЯ · звёзды и подарки учебные',
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.9,
                                color: cs.secondary))),
                  Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                cs.secondary.withValues(alpha: 0.24),
                                cs.primary.withValues(alpha: 0.09)
                              ]),
                          border: Border.all(
                              color: cs.secondary.withValues(alpha: 0.35))),
                      child: Row(children: [
                        Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                color: cs.secondary.withValues(alpha: 0.20),
                                shape: BoxShape.circle),
                            child: Icon(Icons.stars_rounded,
                                size: 26, color: cs.secondary)),
                        const SizedBox(width: 14),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(
                                  balance == null
                                      ? 'Баланс пока неизвестен'
                                      : '$balance ★',
                                  style: TextStyle(
                                      fontSize: balance == null ? 15 : 30,
                                      fontWeight: FontWeight.w800,
                                      height: 1.08)),
                              const SizedBox(height: 4),
                              Text(
                                  place == null
                                      ? 'Мои звёзды'
                                      : 'Мои звёзды · $place место в игровом рейтинге',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.3,
                                      color: cs.onSurfaceVariant)),
                            ])),
                      ])),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                              color: cs.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                  color: cs.outlineVariant.withValues(alpha: 0.5))),
                          child: Row(children: [
                            for (final t in _GameTab.values)
                              Padding(
                                  padding: const EdgeInsets.only(right: 2),
                                  child: Material(
                                      color: t == tab
                                          ? cs.primary.withValues(alpha: 0.16)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(999),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                          onTap: () {
                                            if (t != tab) {
                                              setState(() {
                                                resetGift();
                                                tab = t;
                                              });
                                              refresh();
                                            }
                                          },
                                          child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 14,
                                                      vertical: 8),
                                              child: Text(t.label,
                                                  style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: t == tab
                                                          ? FontWeight.w800
                                                          : FontWeight.w600,
                                                      color: t == tab
                                                          ? cs.primary
                                                          : cs.onSurfaceVariant))))),
                              )
                          ]))),
                  if (loading)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                                minHeight: 3,
                                backgroundColor: cs.surfaceContainerLow,
                                color: cs.primary))),
                  for (final e in errors.entries)
                    Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                            color: cs.error.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: cs.error.withValues(alpha: 0.30))),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 19, color: cs.error),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(
                                        '${e.key == MeshFeed.gameProfile ? 'Баланс' : e.key == MeshFeed.gameRank ? 'Рейтинг' : tab.label}: ${e.value}',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            height: 1.3)),
                                    if (snapshot(e.key) != null)
                                      Padding(
                                          padding: const EdgeInsets.only(top: 3),
                                          child: Text('Показаны сохранённые данные',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: cs.onSurfaceVariant))),
                                  ])),
                            ])),
                  const SizedBox(height: 6),
                  if (tab == _GameTab.earn) ...[
                    Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                            color: cs.secondary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: cs.secondary.withValues(alpha: 0.28))),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.lightbulb_outline_rounded,
                                  size: 19, color: cs.secondary),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    const Text('За что дают звёзды',
                                        style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text(
                                        'Откройте задание и выполните его в МЭШ. Звёзды начисляет МЭШ по условиям задания.',
                                        style: TextStyle(
                                            fontSize: 12,
                                            height: 1.35,
                                            color: cs.onSurfaceVariant)),
                                  ])),
                            ])),
                    for (final work in rows)
                      Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          color: cs.surfaceContainerLow,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                  color: cs.outlineVariant
                                      .withValues(alpha: 0.55))),
                          child: Theme(
                              data: Theme.of(context).copyWith(
                                  dividerColor: Colors.transparent),
                              child: ExpansionTile(
                                  tilePadding:
                                      const EdgeInsets.fromLTRB(12, 4, 8, 4),
                                  childrenPadding:
                                      const EdgeInsets.fromLTRB(12, 0, 12, 8),
                                  shape: const Border(),
                                  collapsedShape: const Border(),
                                  iconColor: cs.onSurfaceVariant,
                                  collapsedIconColor: cs.onSurfaceVariant,
                                  leading: Container(
                                      width: 34,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                          color: cs.secondary
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(11)),
                                      child: Icon(Icons.stars_rounded,
                                          size: 18, color: cs.secondary)),
                                  title: Text(work.title,
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          height: 1.25)),
                                  subtitle: Text([
                                    work.kind,
                                    if (work.value != null)
                                      'До ${work.value!.toInt()} ★',
                                    if (work.until.isNotEmpty)
                                      'до ${MeshDateUtils.formatRuDate(work.until)}'
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.3,
                                          color: cs.onSurfaceVariant)),
                                  children: [
                                    if (work.description.isNotEmpty)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 8),
                                          child: Text(work.description,
                                              style: TextStyle(
                                                  fontSize: 12.5,
                                                  height: 1.4,
                                                  color: cs.onSurfaceVariant))),
                                    for (final m in work.links.entries)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 6),
                                          child: Material(
                                              color: cs.surfaceContainerHigh
                                                  .withValues(alpha: 0.55),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              clipBehavior: Clip.antiAlias,
                                              child: InkWell(
                                                  onTap: ctrl.isDemo
                                                      ? null
                                                      : () async {
                                                          await openMeshSectionUrl(
                                                              context, ctrl,
                                                              title: m.key,
                                                              url: m.value);
                                                          if (mounted) {
                                                            await refresh();
                                                          }
                                                        },
                                                  child: Padding(
                                                      padding:
                                                          const EdgeInsets.all(
                                                              11),
                                                      child: Row(children: [
                                                        Icon(
                                                            Icons
                                                                .play_circle_outline_rounded,
                                                            size: 18,
                                                            color: ctrl.isDemo
                                                                ? cs
                                                                    .onSurfaceVariant
                                                                : cs.primary),
                                                        const SizedBox(width: 9),
                                                        Expanded(
                                                            child: Text(m.key,
                                                                style: const TextStyle(
                                                                    fontSize: 13,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600))),
                                                        Icon(
                                                            Icons
                                                                .chevron_right_rounded,
                                                            size: 17,
                                                            color: cs
                                                                .onSurfaceVariant),
                                                      ]))))),
                                    if (work.links.isEmpty)
                                      Row(children: [
                                        Icon(Icons.info_outline_rounded,
                                            size: 16,
                                            color: cs.onSurfaceVariant),
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: Text(
                                                'МЭШ не вернула материалы задания',
                                                style: TextStyle(
                                                    fontSize: 12.5,
                                                    color: cs.onSurfaceVariant))),
                                      ]),
                                  ]))),
                  ] else if (tab == _GameTab.history) ...[
                    Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                            color: cs.tertiary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: cs.tertiary.withValues(alpha: 0.28))),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.card_giftcard_rounded,
                                  size: 19, color: cs.tertiary),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    const Text('Отправленные подарки',
                                        style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text('Здесь только записи из истории МЭШ.',
                                        style: TextStyle(
                                            fontSize: 12,
                                            height: 1.35,
                                            color: cs.onSurfaceVariant)),
                                  ])),
                            ])),
                    for (final r in rows)
                      Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: cs.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: cs.outlineVariant
                                      .withValues(alpha: 0.55))),
                          child: Row(children: [
                            Container(
                                width: 34,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                    color: cs.tertiary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(11)),
                                child: Icon(Icons.card_giftcard_rounded,
                                    size: 18, color: cs.tertiary)),
                            const SizedBox(width: 11),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(r.title,
                                      style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  Text(MeshDateUtils.formatRuDate(r.day),
                                      style: TextStyle(
                                          fontSize: 11.5,
                                          color: cs.onSurfaceVariant)),
                                ])),
                          ])),
                  ] else if (gift == null) ...[
                    Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: cs.outlineVariant
                                    .withValues(alpha: 0.55))),
                        child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.redeem_rounded,
                                  size: 19, color: cs.secondary),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    const Text('1. Выберите подарок',
                                        style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text('Звёзды не списываются при выборе.',
                                        style: TextStyle(
                                            fontSize: 12,
                                            height: 1.35,
                                            color: cs.onSurfaceVariant)),
                                  ])),
                            ])),
                    for (final g in rows)
                      Builder(builder: (_) {
                        final enabled = !loading &&
                            balance != null &&
                            g.value != null &&
                            balance >= g.value! &&
                            !errors.containsKey(MeshFeed.gameProfile) &&
                            !errors.containsKey(MeshFeed.prizes);
                        final cost =
                            '${g.value?.toInt() ?? '—'} ★${balance != null && g.value != null && balance < g.value! ? ' · не хватает ${g.value!.toInt() - balance} ★' : ''}';
                        return Opacity(
                            opacity: enabled ? 1 : 0.55,
                            child: Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Material(
                                    color: cs.surfaceContainerLow,
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                        side: BorderSide(
                                            color: cs.outlineVariant
                                                .withValues(alpha: 0.55))),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                        onTap: enabled
                                            ? () => selectGift(g.reference)
                                            : null,
                                        child: Padding(
                                            padding: const EdgeInsets.all(12),
                                            child: Row(children: [
                                              Container(
                                                  width: 36,
                                                  height: 36,
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                      color: cs.secondary
                                                          .withValues(
                                                              alpha: 0.14),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              11)),
                                                  child: Icon(
                                                      Icons.redeem_rounded,
                                                      size: 19,
                                                      color: cs.secondary)),
                                              const SizedBox(width: 11),
                                              Expanded(
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                    Text(g.title,
                                                        style: const TextStyle(
                                                            fontSize: 14,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            height: 1.25)),
                                                    const SizedBox(height: 3),
                                                    Text(cost,
                                                        style: TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: cs
                                                                .onSurfaceVariant)),
                                                  ])),
                                              Icon(
                                                  enabled
                                                      ? Icons
                                                          .chevron_right_rounded
                                                      : Icons.lock_outline_rounded,
                                                  size: 18,
                                                  color: cs.onSurfaceVariant),
                                            ]))))));
                      }),
                  ] else ...[
                    Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                        decoration: BoxDecoration(
                            color: cs.secondary.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: cs.secondary.withValues(alpha: 0.3))),
                        child: Row(children: [
                          Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: cs.secondary.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(11)),
                              child: Icon(Icons.redeem_rounded,
                                  size: 19, color: cs.secondary)),
                          const SizedBox(width: 11),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(gift.title,
                                    style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        height: 1.25)),
                                const SizedBox(height: 3),
                                Text('${gift.value?.toInt()} ★',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: cs.secondary)),
                              ])),
                          TextButton(
                              onPressed: () => setState(resetGift),
                              child: const Text('Изменить')),
                        ])),
                    Padding(
                        padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
                        child: Row(children: [
                          Icon(Icons.person_search_rounded,
                              size: 18, color: cs.onSurfaceVariant),
                          const SizedBox(width: 8),
                          const Text('2. Выберите одноклассника',
                              style: TextStyle(
                                  fontSize: 13.5, fontWeight: FontWeight.w700)),
                        ])),
                    if (loadingPeers)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                  minHeight: 3,
                                  backgroundColor: cs.surfaceContainerLow,
                                  color: cs.primary)))
                    else if (recipientError != null)
                      Container(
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
                                child: Text(recipientError!,
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.3))),
                            IconButton(
                                tooltip: 'Повторить',
                                icon: const Icon(Icons.refresh_rounded),
                                onPressed: () => selectGift(giftId)),
                          ]))
                    else if (peers.isEmpty)
                      Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                              color: cs.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: cs.outlineVariant
                                      .withValues(alpha: 0.55))),
                          child: Text(
                              'В классе нет доступных получателей подарков',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: cs.onSurfaceVariant)))
                    else
                      SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(46),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14))),
                              icon: const Icon(Icons.person_outline_rounded,
                                  size: 18),
                              label: Text(peer?.name ?? 'Выбрать получателя'),
                              onPressed: chooseRecipient)),
                    if (peer != null) ...[
                      const SizedBox(height: 10),
                      Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                              color: cs.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: cs.outlineVariant
                                      .withValues(alpha: 0.55))),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                    ctrl.isDemo
                                        ? Icons.science_outlined
                                        : Icons.verified_rounded,
                                    size: 19,
                                    color: ctrl.isDemo
                                        ? cs.onSurfaceVariant
                                        : cs.tertiary),
                                const SizedBox(width: 10),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      const Text('3. Подтвердите в МЭШ',
                                          style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700)),
                                      const SizedBox(height: 4),
                                      Text(
                                          ctrl.isDemo
                                              ? 'В демонстрации отправка и списание звёзд недоступны.'
                                              : 'В официальном магазине выберите получателя «${peer!.name}» и подтвердите подарок. Здесь звёзды не списаны. После возвращения проверьте историю.',
                                          style: TextStyle(
                                              fontSize: 12.5,
                                              height: 1.35,
                                              color: cs.onSurfaceVariant)),
                                    ])),
                              ])),
                    ],
                    if (peer != null && !ctrl.settings.showWebFallbackLink)
                      Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Row(children: [
                            Icon(Icons.info_outline_rounded,
                                size: 16, color: cs.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(
                                    'Переход к магазину отключён в настройках веб-версии.',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant))),
                          ])),
                  ],
                  if (!loading &&
                      !errors.containsKey(tab.feed) &&
                      rows.isEmpty)
                    Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 24),
                        decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                                color: cs.outlineVariant
                                    .withValues(alpha: 0.55))),
                        child: Column(children: [
                          Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: cs.surfaceContainerHigh
                                      .withValues(alpha: 0.65),
                                  shape: BoxShape.circle),
                              child: Icon(Icons.inbox_rounded,
                                  size: 23,
                                  color: cs.onSurfaceVariant
                                      .withValues(alpha: 0.7))),
                          const SizedBox(height: 10),
                          const Text('МЭШ пока не вернула записей',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                        ])),
                  if (!loading &&
                      gift == null &&
                      !ctrl.isDemo &&
                      !errors.containsKey(tab.feed) &&
                      (snapshot(tab.feed, page)?.records.length ?? 0) >= 50)
                    Center(
                        child: TextButton(
                            onPressed: () {
                              page++;
                              refresh(more: true);
                            },
                            child: const Text('Загрузить ещё'))),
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

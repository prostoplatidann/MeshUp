import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../frog_guide/companion/events.dart';
import '../frog_guide/companion/world.dart';
import '../frog_guide/target.dart';
import '../local_reader/reader_model.dart';
import 'catalog.dart';
import 'online_source.dart';
import 'providers.dart';
import 'recommend.dart';

typedef ReadAcquisition = Future<void> Function(String id,
    Future<ReaderBook> Function() load, bool Function(ReaderBook) matches);

class ReaderDesk extends StatefulWidget {
  const ReaderDesk(
      {super.key,
      required this.books,
      required this.continueBook,
      required this.busy,
      required this.onOpen,
      required this.onRemove,
      required this.onImport,
      required this.acquire,
      this.providers,
      this.wiki,
      this.recommend = true});
  final List<ReaderBook> books;
  final ReaderBook? continueBook;
  final bool busy, recommend;
  final ValueChanged<ReaderBook> onOpen;
  final ValueChanged<int> onRemove;
  final VoidCallback onImport;
  final ReadAcquisition acquire;
  final BookProviders? providers;
  final WikisourceClient? wiki;
  @override
  State<ReaderDesk> createState() => _ReaderDeskState();
}

class _ReaderDeskState extends State<ReaderDesk> with WidgetsBindingObserver {
  final q = TextEditingController();
  late final api = widget.providers ?? BookProviders();
  late final wiki = widget.wiki ?? WikisourceClient();
  final focus = FocusNode();
  var tab = 0, epoch = 0;
  var source = BookSource.wikisource;
  var loading = false, visible = true, foreground = true, ownDialog = false;
  String? failure, interest, lastSearch;
  bool personalize = false;
  List<BookHit> hits = [];
  final declined = <String>{};
  bool searched = false;
  List<CatalogEdition> vetted = [];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    BookCatalog.load().then((c) {
      if (mounted) setState(() => vetted = c.editions);
    });
  }

  void cancel() {
    epoch++;
    api.cancel();
    wiki.cancel();
    loading = false;
    hits = [];
    searched = false;
    failure = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final v = ModalRoute.isCurrentOf(context) != false &&
        TickerMode.of(context) &&
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible !=
            false;
    if (visible && !v && !ownDialog) {
      cancel();
      q.clear();
      declined.clear();
      interest = null;
      lastSearch = null;
      personalize = false;
    }
    visible = v;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    foreground = s == AppLifecycleState.resumed;
    if (!foreground) {
      cancel();
      q.clear();
      declined.clear();
      interest = null;
      lastSearch = null;
      personalize = false;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    cancel();
    q.dispose();
    focus.dispose();
    super.dispose();
  }

  bool ok(int e) => mounted && e == epoch && visible && foreground;
  void change(int v) {
    if (tab == v) return;
    focus.unfocus();
    setState(() {
      cancel();
      tab = v;
    });
  }

  Future<void> search({String? term}) async {
    if (widget.busy || !visible || !foreground) return;
    final query = term ?? q.text.trim();
    if (!BookProviders.validQuery(query)) {
      setState(() => failure = 'Введите от 2 до 120 символов.');
      return;
    }
    focus.unfocus();
    cancel();
    final t = epoch;
    setState(() => loading = true);
    FrogScope.react(context, FrogPlace.reader,
        tab == 2 ? FrogCue.bookRecommendation : FrogCue.bookSearch);
    try {
      final found = await api.search(source, query, topic: tab == 2);
      if (ok(t))
        setState(() {
          if (tab == 1) lastSearch = query;
          final last = widget.continueBook;
          hits = tab == 2 && personalize
              ? rankBookRecommendations(found,
                  localText: [
                    if (lastSearch != null) lastSearch!,
                    if (last != null) last.name,
                    if (last?.author != null) last!.author!,
                    ...widget.books
                        .where((b) => b.ordinal > 1 || b.bookmarks.isNotEmpty)
                        .take(5)
                        .expand(
                            (b) => [if (b.author != null) b.author!, b.name]),
                  ],
                  alreadyOwned: widget.books
                      .map((b) => b.catalogEditionId)
                      .whereType<String>()
                      .toSet())
              : found;
          searched = true;
        });
    } catch (e) {
      if (ok(t))
        setState(() => failure = e is WikiFailure
            ? e.message
            : 'Источник не ответил. Можно сменить источник или повторить.');
    } finally {
      if (ok(t)) setState(() => loading = false);
    }
  }

  CatalogEdition? pinned(BookHit h) => h.source == BookSource.wikisource
      ? vetted
          .where((e) => e.sourceTitle == h.title || e.title == h.title)
          .firstOrNull
      : null;
  Future<bool> confirm(WidgetBuilder builder) async {
    if (ownDialog || loading || !visible || !foreground) return false;
    final start = epoch;
    ownDialog = true;
    try {
      final result = await showDialog<bool>(context: context, builder: builder);
      if (!mounted ||
          result != true ||
          !foreground ||
          start != epoch ||
          ModalRoute.isCurrentOf(context) == false) return false;
      // On a slow device Navigator.pop completes before TickerMode and the
      // parent shelf lease change back. Never bypass these guards or hand a
      // stale download to another profile. Recheck after the actual transition.
      for (var f = 0; f < 24; f++) {
        if (!mounted ||
            !foreground ||
            start != epoch ||
            ModalRoute.isCurrentOf(context) == false) return false;
        if (TickerMode.of(context) &&
            context.getInheritedWidgetOfExactType<FrogArea>()?.visible !=
                false) {
          visible = true;
          break;
        }
        await WidgetsBinding.instance.endOfFrame;
      }
      return visible;
    } finally {
      ownDialog = false;
    }
  }

  Future<void> openExternal(BookHit h) async {
    if (!visible || !foreground) return;
    final confirmed = await confirm((c) => AlertDialog(
            title: const Text('Открыть сайт источника?'),
            content: Text(
                h.page.host + ' · в браузере действуют правила библиотеки.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Отмена')),
              TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Открыть'))
            ]));
    if (mounted && confirmed && foreground)
      await launchUrl(h.page, mode: LaunchMode.externalApplication);
  }

  Future<void> download(BookHit h) async {
    if (widget.busy || !visible || !foreground) return;
    final p = pinned(h);
    if (h.file == null && p == null && h.source != BookSource.wikisource)
      return;
    // A nested dialog temporarily covers the route. Re-establish authorization
    // on return; nothing contacts the content host before this button.
    final yes = await confirm((c) => AlertDialog(
            title: const Text('Скачать и открыть?'),
            content: Text(h.title +
                '\n\n' +
                (p != null
                    ? 'Проверенное издание · публичный файл проекта на raw.githubusercontent.com.'
                    : h.rights +
                        '\nПолный текст и проверка прав: ' +
                        h.page.host +
                        '.') +
                '\n\nКопия сохранится только в этой библиотеке.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Отмена')),
              FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Скачать'))
            ]));
    if (!mounted ||
        yes != true ||
        !foreground ||
        ModalRoute.isCurrentOf(context) == false) return;
    final ticket = epoch;
    if (p != null) {
      await widget.acquire(p.id, () async {
        if (!ok(ticket)) throw const WikiFailure('Отменено.');
        return p.loadBook(wiki: wiki, stillCurrent: () => ok(ticket));
      }, p.matches);
    } else {
      await widget.acquire(h.key, () async {
        if (!ok(ticket)) throw const WikiFailure('Отменено.');
        return api.acquire(h);
      }, (b) => b.catalogEditionId == h.key && b.name == h.title);
    }
  }

  Future<void> previewCover(BookHit h) async {
    final t = epoch;
    try {
      final bytes = await api.cover(h);
      if (!ok(t)) return;
      await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
                  title: Text(h.title),
                  content: Image.memory(Uint8List.fromList(bytes),
                      cacheWidth: 180,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) =>
                          const Text('Обложка не открылась.')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Закрыть'))
                  ]));
    } catch (_) {
      if (ok(t)) setState(() => failure = 'Не удалось получить обложку.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shown =
        hits.where((h) => tab != 2 || !declined.contains(h.key)).toList();
    return CustomScrollView(
        key: PageStorageKey('reader.desk.$tab'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
              padding: const EdgeInsets.fromLTRB(17, 12, 17, 28),
              sliver: SliverList.list(children: [
                Text('Читалка',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final v in [
                    (0, 'Моя библиотека'),
                    (1, 'Онлайн-каталог'),
                    (2, 'Рекомендации')
                  ])
                    ChoiceChip(
                        key: ValueKey('reader.tab.' + v.$1.toString()),
                        label: Text(v.$2),
                        selected: tab == v.$1,
                        onSelected: (_) => change(v.$1))
                ]),
                const SizedBox(height: 18),
                if (widget.busy || loading) const LinearProgressIndicator(),
                if (tab == 0) ...[
                  if (widget.continueBook case final last?)
                    FrogPlatform(FrogPlatformKind.shelf, 'continue',
                        child: Card(
                            child: ListTile(
                                leading: const Icon(Icons.auto_stories),
                                title: const Text('Продолжить чтение'),
                                subtitle: Text(last.name),
                                onTap: widget.busy
                                    ? null
                                    : () => widget.onOpen(last)))),
                  if (widget.books.isEmpty)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                            'Здесь будут только твои книги. Найди издание в онлайн-каталоге или добавь свой файл.',
                            style: TextStyle(color: cs.onSurfaceVariant))),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.tonalIcon(
                          onPressed: widget.busy ? null : widget.onImport,
                          icon: const Icon(Icons.add),
                          label: const Text('Импорт TXT, EPUB или FB2'))),
                  for (final e in widget.books.indexed)
                    FrogPlatform(FrogPlatformKind.book, e.$1,
                        child: Card(
                            child: ListTile(
                                onTap: widget.busy
                                    ? null
                                    : () => widget.onOpen(e.$2),
                                leading: const Icon(Icons.menu_book_outlined),
                                title: Text(e.$2.name),
                                subtitle: Text(
                                    [
                                      if (e.$2.author?.isNotEmpty == true)
                                        e.$2.author!,
                                      'Стр. ' +
                                          e.$2.ordinal.toString() +
                                          ' из ' +
                                          e.$2.totalPages.toString()
                                    ].join(' · '),
                                    style:
                                        TextStyle(color: cs.onSurfaceVariant)),
                                trailing: IconButton(
                                    tooltip: 'Убрать с полки',
                                    icon: const Icon(Icons.more_horiz),
                                    onPressed: widget.busy
                                        ? null
                                        : () => widget.onRemove(e.$1))))),
                ] else if (tab == 2 && !widget.recommend)
                  const Text('Рекомендации отключены в настройках лягушки.')
                else ...[
                  if (tab == 2) ...[
                    const Text('Что тебе интересно?'),
                    SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Подстроить порядок под моё чтение'),
                        subtitle: const Text(
                            'Только на этом экране: последняя книга, прочитанные авторы и последний запрос. В поисковик уйдёт лишь выбранная ниже тема.'),
                        value: personalize,
                        onChanged: (v) => setState(() {
                              cancel();
                              personalize = v;
                            })),
                    const Text(
                        'Интерес используется для этой подборки. История полки никуда не отправляется.'),
                    Wrap(spacing: 5, children: [
                      for (final s in const [
                        'Фантастика',
                        'Приключения',
                        'Наука',
                        'Поэзия'
                      ])
                        ChoiceChip(
                            label: Text(s),
                            selected: interest == s,
                            onSelected: (_) => setState(() {
                                  cancel();
                                  interest = s;
                                }))
                    ]),
                    const SizedBox(height: 8)
                  ],
                  DropdownButtonFormField<BookSource>(
                      initialValue: source,
                      decoration:
                          const InputDecoration(labelText: 'Где искать'),
                      items: [
                        for (final s in BookSource.values)
                          DropdownMenuItem(value: s, child: Text(s.label))
                      ],
                      onChanged: (v) {
                        if (v != null)
                          setState(() {
                            cancel();
                            source = v;
                          });
                      }),
                  const SizedBox(height: 8),
                  if (tab == 1)
                    TextField(
                        controller: q,
                        focusNode: focus,
                        maxLength: 120,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => search(),
                        decoration: InputDecoration(
                            labelText: source == BookSource.openLibrary
                                ? 'Название, автор или ISBN'
                                : 'Название или автор')),
                  Text(
                      'По кнопке поиска только введённый запрос уйдёт на ' +
                          source.destination +
                          '. Без данных дневника.',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant)),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                          onPressed: loading ||
                                  widget.busy ||
                                  tab == 2 && interest == null
                              ? null
                              : () => search(
                                  term: tab == 1
                                      ? null
                                      : _term(interest!, source)),
                          icon: const Icon(Icons.search),
                          label: Text(tab == 1
                              ? 'Искать онлайн'
                              : 'Найти рекомендации'))),
                  if (failure != null)
                    Text(failure!, style: TextStyle(color: cs.error)),
                  if (searched && !loading && hits.isEmpty)
                    const Text(
                        'Ничего не найдено. Попробуй имя автора, другое написание или другой источник.'),
                  if (!loading && hits.isNotEmpty && shown.isEmpty)
                    const Text(
                        'Других находок по этой теме нет. Попробуй другую тему или источник.'),
                  for (final h in shown.take(tab == 2 ? 3 : 20))
                    FrogPlatform(FrogPlatformKind.book, h.key,
                        child: Card(
                            child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(h.title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  color: cs.onSurface,
                                                  fontWeight: FontWeight.w700)),
                                      if (h.author.isNotEmpty)
                                        Text(h.author,
                                            style: TextStyle(
                                                color: cs.onSurfaceVariant)),
                                      Text(h.source.label +
                                          (h.formats.isEmpty
                                              ? ''
                                              : ' · ' + h.formats.join(', '))),
                                      if (h.summary.isNotEmpty)
                                        Text(h.summary,
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis),
                                      if (pinned(h) case final edition?)
                                        Text('Проверенный TXT: ' +
                                            (edition.sizeBytes / 1024)
                                                .ceil()
                                                .toString() +
                                            ' КиБ'),
                                      Wrap(spacing: 4, children: [
                                        if (h.file != null ||
                                            h.source == BookSource.wikisource ||
                                            pinned(h) != null)
                                          TextButton.icon(
                                              onPressed: widget.busy
                                                  ? null
                                                  : () => download(h),
                                              icon: const Icon(Icons.download),
                                              label: Text(h.source ==
                                                          BookSource
                                                              .wikisource &&
                                                      pinned(h) == null
                                                  ? 'Проверить и читать'
                                                  : 'Скачать и читать')),
                                        if (h.source != BookSource.gutenberg)
                                          TextButton(
                                              onPressed: () => openExternal(h),
                                              child: const Text(
                                                  'Страница источника')),
                                        if (h.cover != null)
                                          TextButton(
                                              onPressed: () => previewCover(h),
                                              child: const Text('Обложка')),
                                        if (tab == 2)
                                          TextButton(
                                              onPressed: () => setState(
                                                  () => declined.add(h.key)),
                                              child: const Text('Другую книгу'))
                                      ])
                                    ])))),
                ]
              ]))
        ]);
  }

  static String _term(String interest, BookSource source) {
    return switch (interest) {
      'Фантастика' =>
        source == BookSource.wikisource ? 'фантастика' : 'science fiction',
      'Приключения' =>
        source == BookSource.wikisource ? 'приключения' : 'adventures',
      'Наука' => source == BookSource.wikisource ? 'наука' : 'science',
      _ => source == BookSource.wikisource ? 'стихотворение' : 'poetry'
    };
  }
}

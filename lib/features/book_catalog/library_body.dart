import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../local_reader/reader_model.dart';
import '../frog_guide/target.dart';
import 'online_source.dart';
export 'online_source.dart' show WikiFailure;
import 'catalog.dart';
export 'catalog.dart' show CatalogEdition;

/// Presentation only. The existing guarded reader owns the shelf, saving,
/// cancellation, session lifecycle and private file picker. No parallel store.
class CatalogLibraryBody extends StatefulWidget {
  const CatalogLibraryBody({
    super.key,
    required this.books,
    this.continueBook,
    this.wikiClient,
    required this.busy,
    required this.demo,
    required this.onImport,
    required this.onOpenBook,
    required this.onRemoveBook,
    required this.onOpenEdition,
  });

  final List<ReaderBook> books;

  /// Most recently opened saved book, provided by the owning private shelf.
  final ReaderBook? continueBook;
  final WikisourceClient? wikiClient;
  final bool busy, demo;
  final VoidCallback onImport;
  final ValueChanged<ReaderBook> onOpenBook;
  final ValueChanged<int> onRemoveBook;
  final void Function(CatalogEdition edition, bool saveOnly,
      Future<ReaderBook> Function() load) onOpenEdition;

  @override
  State<CatalogLibraryBody> createState() => _CatalogLibraryBodyState();
}

class _CatalogLibraryBodyState extends State<CatalogLibraryBody>
    with WidgetsBindingObserver {
  late Future<BookCatalog> _future;
  final _query = TextEditingController();
  bool _shelf = false;
  bool _online = false,
      _onlineBusy = false,
      _visible = true,
      _foreground = true;
  int _searchEpoch = 0;
  String? _lastQuery, _onlineError;
  int? _nextOffset;
  final _onlineQuery = TextEditingController();
  late final _wiki = widget.wikiClient ?? WikisourceClient();
  final List<WikiHit> _hits = [];
  late final BookCatalog _approved = BookCatalog.approvedOnline;

  void _cancelOnline({bool clear = false}) {
    _wiki.cancel();
    _searchEpoch++;
    _onlineBusy = false;
    if (clear) {
      _hits.clear();
      _lastQuery = null;
      _nextOffset = null;
      _onlineError = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible !=
                false &&
            ModalRoute.isCurrentOf(context) != false &&
            TickerMode.of(context);
    if (_visible && !visible) {
      _cancelOnline(clear: true);
      _online = false;
      _onlineQuery.clear();
    }
    _visible = visible;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (!fg) {
      _cancelOnline(clear: true);
      _online = false;
      _onlineQuery.clear();
    }
    if (mounted) setState(() => _foreground = fg);
  }

  void _enterOnline() => setState(() {
        _cancelOnline(clear: true);
        _online = true;
        _shelf = false;
        _selectedId = null;
        _onlineQuery.text = _query.text;
      });
  Future<void> _searchOnline({bool more = false}) async {
    if (!_visible || !_foreground || _onlineBusy) return;
    final query = _onlineQuery.text.trim();
    final offset = more ? (_nextOffset ?? 0) : 0;
    _cancelOnline(clear: !more);
    final epoch = _searchEpoch;
    setState(() {
      _onlineBusy = true;
      _lastQuery = query;
      _onlineError = null;
    });
    try {
      final page = await _wiki.search(query, offset: offset);
      if (!mounted || epoch != _searchEpoch || !_visible || !_foreground)
        return;
      setState(() {
        final seen = _hits.map((e) => e.pageId).toSet();
        _hits.addAll(page.hits.where((e) => seen.add(e.pageId)));
        _nextOffset = page.nextOffset;
        _onlineBusy = false;
      });
    } on WikiFailure catch (e) {
      if (mounted && epoch == _searchEpoch && _visible && _foreground)
        setState(() {
          _onlineError = e.message;
          _onlineBusy = false;
        });
    } catch (_) {
      if (mounted && epoch == _searchEpoch && _visible && _foreground)
        setState(() {
          _onlineError = 'Не удалось выполнить поиск.';
          _onlineBusy = false;
        });
    }
  }

  String? _genre, _selectedId;

  @override
  void initState() {
    super.initState();
    _future = BookCatalog.load();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelOnline(clear: true);
    _onlineQuery.dispose();
    _query.dispose();
    super.dispose();
  }

  ReaderBook? _saved(CatalogEdition edition) =>
      widget.books.where(edition.matches).firstOrNull;
  CatalogEdition? _editionFor(BookCatalog catalog, ReaderBook book) => ([
        ...catalog.editions,
        ..._approved.editions
      ]).where((e) => e.matches(book)).firstOrNull;

  void _read(CatalogEdition edition) {
    final existing = _saved(edition);
    if (existing != null) {
      widget.onOpenBook(existing);
    } else {
      _deliver(edition, false);
    }
  }

  /// Keep search and text acquisition on the same cancellable client. A late
  /// HTTP/DOM/model result cannot cross a tab switch, route, lock or lifecycle
  /// boundary: the captured generation changes even if the user quickly returns.
  void _deliver(CatalogEdition edition, bool saveOnly) {
    if (!mounted ||
        !_visible ||
        !_foreground ||
        widget.busy ||
        _selectedId != edition.id) return;
    _cancelOnline();
    final generation = _searchEpoch;
    bool started = false;
    bool valid() =>
        mounted &&
        _visible &&
        _foreground &&
        generation == _searchEpoch &&
        _selectedId == edition.id;
    widget.onOpenEdition(edition, saveOnly, () async {
      if (started || !valid()) throw const WikiFailure('Загрузка отменена.');
      started = true;
      try {
        final book = await edition.loadBook(
            wiki: edition.online ? _wiki : null, stillCurrent: valid);
        if (!valid()) throw const WikiFailure('Загрузка отменена.');
        return book;
      } catch (_) {
        if (!valid()) throw const WikiFailure('Загрузка отменена.');
        rethrow;
      }
    });
  }

  Future<void> _external(Uri uri) async {
    bool worked = false;
    try {
      worked = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Never send anything through a fallback browser or shared app client.
    }
    if (!worked && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось открыть внешний сайт')));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<BookCatalog>(
        future: _future,
        builder: (context, snap) {
          // Existing user files still work if the bundled catalogue fails.
          final catalog = snap.data ?? const BookCatalog([]);
          final selected = ([...catalog.editions, ..._approved.editions])
              .where((e) => e.id == _selectedId)
              .firstOrNull;
          final cs = Theme.of(context).colorScheme;
          return CustomScrollView(
            key: ValueKey(selected?.id ?? (_shelf ? 'shelf' : 'catalog')),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 36),
                sliver: SliverList.list(children: [
                  if (widget.busy) const LinearProgressIndicator(),
                  if (selected != null) ...[
                    Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => setState(() {
                            _cancelOnline();
                            _selectedId = null;
                          }),
                          icon: const Icon(Icons.arrow_back_rounded),
                          label: const Text('К списку книг'),
                        )),
                    const SizedBox(height: 8),
                    _detail(context, selected),
                  ] else ...[
                    _header(context, catalog),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                          child: _sectionButton(
                              'Каталог',
                              !_shelf,
                              () => setState(() {
                                    _shelf = false;
                                    _online = false;
                                    _cancelOnline(clear: true);
                                    _query.clear();
                                  }))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: _sectionButton(
                              'Моя полка · ${widget.books.length}',
                              _shelf,
                              () => setState(() {
                                    _shelf = true;
                                    _online = false;
                                    _cancelOnline(clear: true);
                                    _query.clear();
                                  }))),
                    ]),
                    const SizedBox(height: 18),
                    if (_shelf)
                      ..._shelfWidgets(context, catalog)
                    else if (_online)
                      ..._onlineWidgets(context)
                    else ...[
                      OutlinedButton.icon(
                          onPressed: widget.busy ? null : widget.onImport,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Выбрать файл TXT / EPUB / FB2')),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('catalog_search'),
                        controller: _query,
                        decoration: InputDecoration(
                          hintText: 'Автор, название или жанр',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _query.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Очистить поиск',
                                  icon: const Icon(Icons.close),
                                  onPressed: () => setState(_query.clear)),
                          filled: true,
                          fillColor: cs.surfaceContainerHigh,
                          border: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(20)),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                          onPressed: _enterOnline,
                          icon: const Icon(Icons.language_rounded),
                          label: const Text('Искать онлайн в Викитеке')),
                      const SizedBox(height: 12),
                      if (catalog.editions.isNotEmpty)
                        Wrap(spacing: 7, runSpacing: 4, children: [
                          for (final g in <String?>[null, ...catalog.genres])
                            ChoiceChip(
                                label: Text(g ?? 'Все жанры'),
                                selected: _genre == g,
                                onSelected: (_) => setState(() => _genre = g)),
                        ]),
                      const SizedBox(height: 16),
                      if (snap.hasError)
                        Card(
                            child: ListTile(
                          title: const Text('Подборка недоступна'),
                          subtitle: const Text(
                              'Свои файлы на полке по-прежнему можно открыть.'),
                          trailing: IconButton(
                              tooltip: 'Повторить',
                              onPressed: () => setState(() {
                                    _future = BookCatalog.load();
                                  }),
                              icon: const Icon(Icons.refresh)),
                        ))
                      else if (!snap.hasData)
                        const Center(child: CircularProgressIndicator())
                      else
                        ..._catalogWidgets(context, catalog),
                      const SizedBox(height: 18),
                      _links(context),
                    ],
                  ],
                ]),
              ),
            ],
          );
        },
      );

  Widget _sectionButton(String text, bool active, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: active ? cs.primaryContainer : cs.surfaceContainer,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: active ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
          child: Center(
              child: Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: active
                          ? cs.onPrimaryContainer
                          : cs.onSurfaceVariant))),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, BookCatalog catalog) {
    final cs = Theme.of(context).colorScheme;
    final reading = widget.books
        .where((b) => b.ordinal > 1 || b.bookmarks.isNotEmpty)
        .toList();
    final remembered =
        widget.books.contains(widget.continueBook) ? widget.continueBook : null;
    final book = remembered ?? reading.lastOrNull ?? widget.books.lastOrNull;
    final isContinuing = remembered != null;
    final edition = book == null ? null : _editionFor(catalog, book);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
            colors: [cs.primaryContainer, cs.surfaceContainerHigh],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.auto_stories_outlined,
              color: cs.onPrimaryContainer, size: 20),
          const SizedBox(width: 8),
          Expanded(
              child: Text('ЛИЧНАЯ БИБЛИОТЕКА',
                  style: TextStyle(
                      letterSpacing: 1.4,
                      fontSize: 11,
                      color: cs.onPrimaryContainer,
                      fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 12),
        Text(
            book == null
                ? 'Истории\nрядом'
                : isContinuing
                    ? 'Продолжить чтение'
                    : 'Книга на полке',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: cs.onSurface,
                fontFamily: 'serif',
                fontWeight: FontWeight.w700,
                height: 1.14)),
        const SizedBox(height: 10),
        if (book == null) ...[
          Text(
              'Русская классика уже на устройстве. Начните читать без поиска файлов и интернета.',
              style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
          const SizedBox(height: 14),
          if (catalog.editions.isNotEmpty)
            FilledButton.tonalIcon(
                onPressed: widget.busy
                    ? null
                    : () => setState(() {
                          _selectedId = catalog.editions.first.id;
                        }),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Выбрать первую книгу')),
        ] else ...[
          Text(edition?.title ?? book.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 7),
          LinearProgressIndicator(
              value: book.progress.clamp(0, 1).toDouble(),
              borderRadius: BorderRadius.circular(8)),
          const SizedBox(height: 6),
          Text('Страница ${book.ordinal} из ${book.totalPages}',
              style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: widget.busy ? null : () => widget.onOpenBook(book),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(isContinuing ? 'Продолжить' : 'Открыть книгу')),
        ],
      ]),
    );
  }

  List<Widget> _catalogWidgets(BuildContext context, BookCatalog catalog) {
    final results = catalog.search(_query.text, genre: _genre);
    final noSearch = _query.text.trim().isEmpty && _genre == null;
    return [
      Text(noSearch ? 'Классика на каждый день' : 'Найдено: ${results.length}',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      if (noSearch) const Text('Все издания доступны офлайн · без регистрации'),
      const SizedBox(height: 14),
      if (results.isEmpty)
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text(
                'Ничего не нашлось. Попробуйте фамилию автора или другой жанр.'))
      else
        LayoutBuilder(builder: (context, constraints) {
          final scaled = MediaQuery.textScalerOf(context).scale(14);
          final cols = (constraints.maxWidth >= 325 && scaled <= 19)
              ? (constraints.maxWidth >= 650 ? 3 : 2)
              : 1;
          final width = (constraints.maxWidth - 12 * (cols - 1)) / cols;
          return Wrap(spacing: 12, runSpacing: 14, children: [
            for (final e in results)
              SizedBox(width: width, child: _bookCard(context, e)),
          ]);
        }),
    ];
  }

  Widget _bookCard(BuildContext context, CatalogEdition edition) {
    final cs = Theme.of(context).colorScheme;
    final saved = _saved(edition);
    return Semantics(
      button: true,
      label: '${edition.title}. ${edition.author}',
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: () => setState(() => _selectedId = edition.id),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Cover(edition: edition, height: 154),
          Padding(
              padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(edition.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  Text(edition.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(saved != null ? 'На полке' : edition.genre,
                      style: TextStyle(
                          fontSize: 12,
                          color: cs.primary,
                          fontWeight: FontWeight.w600)),
                ],
              )),
        ]),
      ),
    );
  }

  Widget _detail(BuildContext context, CatalogEdition e) {
    final cs = Theme.of(context).colorScheme;
    final saved = _saved(e);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Center(
          child: SizedBox(width: 206, child: _Cover(edition: e, height: 238))),
      const SizedBox(height: 22),
      Text(e.title,
          style: Theme.of(context)
              .textTheme
              .headlineMedium
              ?.copyWith(fontFamily: 'serif', fontWeight: FontWeight.w800)),
      const SizedBox(height: 5),
      Text('${e.author} · ${e.year}',
          style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 5, children: [
        Chip(label: Text(e.genre)),
        Chip(
            avatar: Icon(
                e.online && saved == null
                    ? Icons.cloud_download_outlined
                    : Icons.offline_pin_outlined,
                size: 17),
            label: Text(
                e.online && saved == null ? 'Нужен интернет' : 'Уже офлайн')),
      ]),
      const SizedBox(height: 15),
      Text(e.description, style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: 18),
      if (e.online && saved == null)
        const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
                'Загрузка по нажатию на кнопку: Викитека получит номер редакции и сетевые сведения (IP и название клиента), но не школьный профиль или историю полки.')),
      SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: widget.busy ? null : () => _read(e),
            icon: const Icon(Icons.menu_book_rounded),
            label: Text(saved == null
                ? (e.online ? 'Скачать и читать' : 'Читать')
                : 'Продолжить чтение'),
          )),
      const SizedBox(height: 8),
      SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed:
                widget.busy || saved != null ? null : () => _deliver(e, true),
            icon: Icon(saved == null
                ? Icons.bookmark_add_outlined
                : Icons.check_rounded),
            label: Text(saved == null
                ? (e.online ? 'Скачать на мою полку' : 'На мою полку')
                : 'Уже на полке'),
          )),
      const SizedBox(height: 8),
      Text(
          saved == null
              ? (e.online
                  ? 'Будет отправлен только запрос этой редакции на ru.wikisource.org; сервис видит IP и обычные сетевые сведения. Прогресс без добавления на полку не сохраняется.'
                  : 'Без добавления на полку прогресс не сохраняется. Книга уже внутри приложения.')
              : 'Прогресс и закладки сохраняются на личной полке.',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
      const SizedBox(height: 20),
      Text('Об издании', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      Text(
          'Русский язык · Точный источник: ${e.sourceTitle}. ${e.sourceEdition}',
          style:
              TextStyle(height: 1.4, color: cs.onSurfaceVariant, fontSize: 13)),
      const SizedBox(height: 10),
      Text(
          'Оригинальный текст — общественное достояние. Автор умер в ${e.authorDeathYear} г. Цифровая редакция: участники русской Викитеки, редакция №${e.revision}. Убрана служебная разметка, редакционные сноски и номера строк; сохранён основной текст. Охраняемый вклад и оформление цифровой редакции — CC BY-SA 4.0.',
          style:
              TextStyle(height: 1.4, color: cs.onSurfaceVariant, fontSize: 12)),
      Wrap(spacing: 8, children: [
        TextButton(
            onPressed: () => _external(e.sourceUri),
            child: const Text('Источник ↗')),
        TextButton(
            onPressed: () => _external(e.historyUri),
            child: const Text('История ↗')),
        TextButton(
            onPressed: () => _external(CatalogEdition.licenseUri),
            child: const Text('Лицензия ↗')),
      ]),
    ]);
  }

  List<Widget> _shelfWidgets(BuildContext context, BookCatalog catalog) {
    final cs = Theme.of(context).colorScheme;
    return [
      Text('Мои книги',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(
          widget.demo
              ? 'Демо: эта полка временная. Прогресс может исчезнуть при закрытии.'
              : 'Копии и закладки остаются на устройстве. Выход из аккаунта очищает полку.',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
      const SizedBox(height: 12),
      FilledButton.tonalIcon(
          onPressed: widget.busy ? null : widget.onImport,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Выбрать файл TXT / EPUB / FB2')),
      const SizedBox(height: 6),
      Text('До $readerMaxBooks книг. UTF-8, только текст; без DRM и PDF.',
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
      const SizedBox(height: 16),
      if (widget.books.isEmpty)
        Card(
            child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.bookmarks_outlined, size: 30),
                    const SizedBox(height: 12),
                    const Text('Полка ждёт первую книгу'),
                    const SizedBox(height: 6),
                    const Text(
                        'Сохраните понравившуюся книгу из каталога или выберите свой файл.'),
                    TextButton(
                        onPressed: () => setState(() => _shelf = false),
                        child: const Text('К каталогу')),
                  ],
                )))
      else
        for (var i = 0; i < widget.books.length; i++)
          _shelfTile(context, catalog, i),
    ];
  }

  Widget _shelfTile(BuildContext context, BookCatalog catalog, int i) {
    final book = widget.books[i];
    final e = _editionFor(catalog, book);
    return Card(
      child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              if (e == null)
                const SizedBox(
                    width: 54,
                    height: 76,
                    child: Icon(Icons.description_outlined))
              else
                SizedBox(
                    width: 58,
                    height: 76,
                    child: _Cover(edition: e, height: 76, mini: true)),
              const SizedBox(width: 12),
              Expanded(
                  child: InkWell(
                onTap: widget.busy ? null : () => widget.onOpenBook(book),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e?.title ?? book.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      if (e != null)
                        Text(e.author,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 5),
                      LinearProgressIndicator(
                          value: book.progress.clamp(0, 1).toDouble(),
                          borderRadius: BorderRadius.circular(8)),
                      const SizedBox(height: 3),
                      Text('${book.ordinal} / ${book.totalPages}',
                          style: const TextStyle(fontSize: 12)),
                    ]),
              )),
              PopupMenuButton<String>(
                tooltip: 'Действия с книгой',
                enabled: !widget.busy,
                onSelected: (value) {
                  if (value == 'details' && e != null) {
                    setState(() => _selectedId = e.id);
                  } else if (value == 'remove') {
                    widget.onRemoveBook(i);
                  }
                },
                itemBuilder: (_) => [
                  if (e != null)
                    const PopupMenuItem(
                        value: 'details', child: Text('Об издании')),
                  const PopupMenuItem(
                      value: 'remove', child: Text('Удалить с полки')),
                ],
              ),
            ],
          )),
    );
  }

  List<Widget> _onlineWidgets(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final approved = _lastQuery == null || _lastQuery!.trim().length < 2
        ? <CatalogEdition>[]
        : _approved.search(_lastQuery!);
    final approvedSource = approved.map((e) => e.sourceTitle).toSet();
    return [
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              onPressed: () => setState(() {
                    _cancelOnline(clear: true);
                    _online = false;
                  }),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('К офлайн-каталогу'))),
      Text('Поиск в русской Викитеке',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14)),
          child: const Text(
              'Только по нажатию «Отправить поиск» введённый книжный запрос и обычные сетевые сведения (IP и название клиента) получит ru.wikisource.org. Учётные данные МЭШ, оценки, cookies, идентификаторы учеников и история полки не отправляются. Не вводите личные данные.')),
      const SizedBox(height: 12),
      TextField(
          key: const ValueKey('wiki_query'),
          controller: _onlineQuery,
          maxLength: 120,
          decoration: const InputDecoration(
              labelText: 'Название или автор',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder()),
          onChanged: (_) => setState(() => _cancelOnline(clear: true))),
      FilledButton.icon(
          key: const ValueKey('wiki_submit'),
          onPressed: _onlineBusy || !_foreground || !_visible
              ? null
              : () => _searchOnline(),
          icon: const Icon(Icons.language_rounded),
          label: const Text('Отправить поиск')),
      if (_onlineBusy) ...[
        const LinearProgressIndicator(),
        TextButton(
            onPressed: () => setState(() => _cancelOnline(clear: true)),
            child: const Text('Отменить'))
      ],
      if (_onlineError != null)
        Padding(
            padding: const EdgeInsets.all(10),
            child: Text(_onlineError!, style: TextStyle(color: cs.error))),
      if (_lastQuery != null && !_onlineBusy) ...[
        const SizedBox(height: 18),
        if (approved.isNotEmpty) ...[
          Text('Проверенные издания для загрузки · ${approved.length}',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          for (final e in approved)
            Card(
                child: ListTile(
                    leading: const Icon(Icons.cloud_download_outlined),
                    title: Text(e.title),
                    subtitle: Text(
                        '${e.author} · ${e.genre} · ${(e.sizeBytes / 1024).ceil()} КиБ чистого текста'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => setState(() => _selectedId = e.id))),
        ],
        const SizedBox(height: 10),
        Text('Результаты всей Викитеки',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const Text(
            'У непроверенных результатов доступна только официальная страница; право и совместимость файлов ещё не подтверждены.'),
        if (_hits.isEmpty && _onlineError == null)
          const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Викитека не вернула совпадений.')),
        for (final hit
            in _hits.where((hit) => !approvedSource.contains(hit.title)))
          Card(
              child: ListTile(
                  leading: const Icon(Icons.open_in_new),
                  title: Text(hit.title),
                  subtitle:
                      const Text('Открыть источник · не загружается в МЭШап'),
                  onTap: () => _external(hit.uri))),
        if (_nextOffset != null)
          OutlinedButton(
              onPressed: () => _searchOnline(more: true),
              child: const Text('Следующая страница Викитеки')),
      ],
    ];
  }

  Widget _links(BuildContext context) => Card(
        child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ещё книги',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                const Text(
                    'Внешние официальные каталоги. Для чтения у источника потребуется интернет; их книги не загружаются сюда автоматически.'),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.open_in_new),
                    title: const Text('Библиотека МЭШ'),
                    onTap: () =>
                        _external(Uri.https('uchebnik.mos.ru', '/catalogue'))),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.open_in_new),
                    title: const Text('РГБ · «Свет»'),
                    onTap: () =>
                        _external(Uri.https('svetapp.rusneb.ru', '/catalog'))),
              ],
            )),
      );
}

/// Original vector-like typeset book covers (not artwork downloaded from a
/// publisher; each layout uses only local Flutter text and simple shapes).
class _Cover extends StatelessWidget {
  const _Cover(
      {required this.edition, required this.height, this.mini = false});
  final CatalogEdition edition;
  final double height;
  final bool mini;
  @override
  Widget build(BuildContext context) {
    final tone = switch (edition.color) {
      'terracotta' => const Color(0xff783d36),
      'ochre' => const Color(0xff795321),
      'leaf' => const Color(0xff3d6652),
      'navy' => const Color(0xff344969),
      _ => const Color(0xff435668),
    };
    return Semantics(
        excludeSemantics: true,
        child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: tone,
                border: Border(
                    left: BorderSide(
                        width: mini ? 4 : 7, color: const Color(0x35000000))),
              ),
              padding: EdgeInsets.all(mini ? 7 : 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('МЭШап / ${edition.genre}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: const Color(0xfffaf3e6),
                          fontSize: mini ? 6 : 10,
                          letterSpacing: mini ? 0 : .5)),
                  Expanded(
                      child: Center(
                          child: Text(
                    edition.title,
                    maxLines: mini ? 3 : 4,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontFamily: 'serif',
                        color: const Color(0xfffaf3e6),
                        fontSize: mini ? 8 : (height > 200 ? 27 : 18),
                        fontWeight: FontWeight.w700,
                        height: 1.14),
                  ))),
                  if (!mini)
                    Row(children: [
                      Expanded(
                          child: Text('${edition.year}',
                              maxLines: 1,
                              style: const TextStyle(
                                  color: Color(0xfffaf3e6), fontSize: 11))),
                      Icon(
                          edition.genre == 'Поэзия'
                              ? Icons.auto_awesome_outlined
                              : edition.genre == 'Басни'
                                  ? Icons.eco_outlined
                                  : Icons.notes_rounded,
                          color: const Color(0xfffaf3e6),
                          size: 17),
                    ]),
                ],
              ),
            )));
  }
}

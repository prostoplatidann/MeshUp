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
  String? _transferError;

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
  CatalogEdition? _editionFor(BookCatalog catalog, ReaderBook book) =>
      catalog.editions.where((e) => e.matches(book)).firstOrNull;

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
        if (valid()) setState(() => _transferError = null);
        final book = await edition.loadBook(
            wiki: edition.online ? _wiki : null, stillCurrent: valid);
        if (!valid()) throw const WikiFailure('Загрузка отменена.');
        return book;
      } catch (e) {
        if (!valid()) throw const WikiFailure('Загрузка отменена.');
        setState(() => _transferError = e is WikiFailure
            ? e.message
            : 'Не удалось загрузить и проверить книгу.');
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

  void _choose(CatalogEdition edition) => setState(() {
        _cancelOnline();
        _transferError = null;
        _selectedId = edition.id;
        FocusScope.of(context).unfocus();
      });

  void _closeDetail() => setState(() {
        _cancelOnline();
        _selectedId = null;
        _transferError = null;
      });

  @override
  Widget build(BuildContext context) => FutureBuilder<BookCatalog>(
        future: _future,
        builder: (context, snap) {
          final catalog = snap.data ?? const BookCatalog([]);
          final selected =
              catalog.editions.where((e) => e.id == _selectedId).firstOrNull;
          final children = <Widget>[];
          if (widget.busy)
            children.add(const LinearProgressIndicator(minHeight: 2));
          if (selected != null) {
            children.addAll([
              Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: _closeDetail,
                      icon: const Icon(Icons.arrow_back_rounded),
                      label: const Text('К списку книг'))),
              _detail(context, selected),
            ]);
          } else {
            children.addAll([
              _title(context, catalog),
              const SizedBox(height: 14),
              _tabs(context),
              const SizedBox(height: 18)
            ]);
            if (_shelf) {
              children.addAll(_myBooks(context, catalog));
            } else if (_online) {
              children.addAll(_onlineWidgets(context, catalog));
            } else {
              children.addAll([
                _searchField(context),
                const SizedBox(height: 10),
                _filters(context, catalog),
                const SizedBox(height: 14)
              ]);
              if (snap.hasError) {
                children.add(Card(
                    child: ListTile(
                        title: const Text('Не удалось открыть каталог'),
                        trailing: IconButton(
                            icon: const Icon(Icons.refresh),
                            tooltip: 'Повторить',
                            onPressed: () => setState(
                                () => _future = BookCatalog.load())))));
              } else if (!snap.hasData) {
                children.add(const Center(child: CircularProgressIndicator()));
              } else {
                children.addAll(_browse(context, catalog));
              }
            }
          }
          return CustomScrollView(
            key: ValueKey(selected?.id ??
                (_shelf
                    ? 'shelf'
                    : _online
                        ? 'online'
                        : 'catalog')),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
                  sliver: SliverList.list(children: children))
            ],
          );
        },
      );

  Widget _title(BuildContext context, BookCatalog catalog) {
    final cs = Theme.of(context).colorScheme;
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Библиотека',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.8)),
        const SizedBox(height: 4),
        Text('${catalog.editions.length} изданий · русская классика',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
      ])),
      IconButton.filledTonal(
          tooltip: 'Выбрать файл TXT / EPUB / FB2',
          onPressed: widget.busy ? null : widget.onImport,
          icon: const Icon(Icons.note_add_outlined)),
    ]);
  }

  Widget _tabs(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget tab(String text, bool selected, VoidCallback action) => Expanded(
        child: Material(
            color: selected ? cs.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
            child: InkWell(
                borderRadius: BorderRadius.circular(13),
                onTap: action,
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
                    child: Text(text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? cs.onSurface
                                : cs.onSurfaceVariant))))));
    return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          tab(
              'Каталог',
              !_shelf,
              () => setState(() {
                    _shelf = false;
                    _online = false;
                    _cancelOnline(clear: true);
                    _selectedId = null;
                  })),
          tab(
              'Моя полка · ${widget.books.length}',
              _shelf,
              () => setState(() {
                    _shelf = true;
                    _online = false;
                    _cancelOnline(clear: true);
                    _selectedId = null;
                  })),
        ]));
  }

  Widget _searchField(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TextField(
      key: const ValueKey('catalog_search'),
      controller: _query,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      autocorrect: false,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
          hintText: 'Название или автор',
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
              borderRadius: BorderRadius.circular(17),
              borderSide: BorderSide.none)),
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => FocusScope.of(context).unfocus(),
    );
  }

  Widget _filters(BuildContext context, BookCatalog catalog) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final g in <String?>[null, ...catalog.genres])
            Padding(
                padding: const EdgeInsets.only(right: 7),
                child: ChoiceChip(
                    label: Text(g ?? 'Все'),
                    selected: _genre == g,
                    showCheckmark: false,
                    selectedColor: cs.primaryContainer,
                    onSelected: (_) => setState(() => _genre = g))),
        ]));
  }

  List<Widget> _browse(BuildContext context, BookCatalog catalog) {
    final cs = Theme.of(context).colorScheme;
    final results = catalog.search(_query.text, genre: _genre);
    final noSearch = _query.text.trim().isEmpty && _genre == null;
    final preferredIds = [
      'captain1978',
      'father',
      'kashtanka',
      'mumu',
      'queen',
      'borodino',
      'khameleon'
    ];
    final featured = <CatalogEdition>[];
    for (final id in preferredIds) {
      final candidate = catalog.editions
          .where((e) => e.id.startsWith('$id-') && !e.online)
          .firstOrNull;
      if (candidate != null) featured.add(candidate);
    }
    if (featured.isEmpty)
      featured.addAll(catalog.editions.where((e) => !e.online).take(5));
    final reading = widget.continueBook;
    return [
      if (noSearch && reading != null && widget.books.contains(reading)) ...[
        _continue(context, catalog, reading),
        const SizedBox(height: 20)
      ],
      if (noSearch && featured.isNotEmpty) ...[
        Text('Что почитать',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text('На устройстве, можно открыть сразу',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        const SizedBox(height: 10),
        SizedBox(
            height: 222 +
                ((MediaQuery.textScalerOf(context).scale(14) / 14 - 1) * 80)
                    .clamp(0, 120),
            child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: featured.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final e = featured[i];
                  return SizedBox(
                      width: 120,
                      child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _choose(e),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Cover(edition: e, height: 154),
                                const SizedBox(height: 7),
                                Text(e.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        height: 1.15)),
                                Text(e.author,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: cs.onSurfaceVariant))
                              ])));
                })),
        const SizedBox(height: 12),
      ],
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(noSearch ? 'Все издания' : 'Результаты · ${results.length}',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Встроенные и скачиваемые книги',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))
        ])),
        TextButton.icon(
            key: const ValueKey('catalog_online'),
            onPressed: _enterOnline,
            icon: const Icon(Icons.language_rounded, size: 17),
            label: const Text('Викитека')),
      ]),
      const SizedBox(height: 6),
      if (results.isEmpty) ...[
        Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: cs.surfaceContainer,
                borderRadius: BorderRadius.circular(18)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('В нашей коллекции такой книги пока нет',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text(
                  'Измените запрос или поищите в официальной Викитеке. Не каждое найденное там издание можно скачать в МЭШап.'),
              TextButton.icon(
                  onPressed: _enterOnline,
                  icon: const Icon(Icons.language),
                  label: const Text('Искать онлайн в Викитеке'))
            ])),
      ] else ...[
        for (final e in results) _editionRow(context, e),
      ],
      const SizedBox(height: 14),
      OutlinedButton.icon(
          onPressed: _enterOnline,
          icon: const Icon(Icons.language_rounded),
          label: const Text('Искать онлайн в Викитеке')),
      TextButton.icon(
          onPressed: widget.busy ? null : widget.onImport,
          icon: const Icon(Icons.note_add_outlined),
          label: const Text('Выбрать файл TXT / EPUB / FB2')),
      Text(
          'Поиск по коллекции не требует интернета. Загрузка отдельных изданий обращается только к каталогу МЭШапа на GitHub. Все тексты имеют указанный источник.',
          style: TextStyle(
              fontSize: 12, color: cs.onSurfaceVariant, height: 1.45)),
    ];
  }

  Widget _editionRow(BuildContext context, CatalogEdition e) {
    final cs = Theme.of(context).colorScheme;
    final saved = _saved(e) != null;
    final status = saved
        ? 'На полке'
        : e.online
            ? 'Скачать · ${_size(e.sizeBytes)}'
            : 'В приложении';
    return Material(
        color: Colors.transparent,
        child: InkWell(
            key: ValueKey('edition_${e.id}'),
            onTap: () => _choose(e),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(children: [
                  SizedBox(
                      width: 56,
                      child: _Cover(edition: e, height: 82, mini: true)),
                  const SizedBox(width: 13),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(e.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                    fontWeight: FontWeight.w800, height: 1.16)),
                        const SizedBox(height: 3),
                        Text('${e.author} • ${e.genre}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant)),
                        const SizedBox(height: 6),
                        Row(children: [
                          Icon(
                              saved
                                  ? Icons.bookmark
                                  : e.online
                                      ? Icons.cloud_download_outlined
                                      : Icons.check_circle_outline,
                              size: 15,
                              color: cs.primary),
                          const SizedBox(width: 5),
                          Flexible(
                              child: Text(status,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: cs.primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)))
                        ])
                      ])),
                  Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant)
                ]))));
  }

  String _size(int bytes) => bytes < 1024
      ? '$bytes Б'
      : bytes < 1024 * 1024
          ? '${(bytes / 1024).ceil()} КБ'
          : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';

  Widget _detail(BuildContext context, CatalogEdition e) {
    final cs = Theme.of(context).colorScheme;
    final saved = _saved(e);
    final requiredDownload = e.online && saved == null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 4),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 103, child: _Cover(edition: e, height: 153)),
        const SizedBox(width: 16),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e.title,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800, height: 1.14)),
          const SizedBox(height: 6),
          Text(e.author, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 5),
          Text('${e.genre} · ${e.year}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 10),
          Text(
              saved != null
                  ? 'На вашей полке'
                  : requiredDownload
                      ? '${_size(e.sizeBytes)} · загрузка'
                      : 'Готово к чтению офлайн',
              style: TextStyle(
                  fontSize: 12, color: cs.primary, fontWeight: FontWeight.w700))
        ]))
      ]),
      if (e.description.trim().isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(e.description,
            style:
                Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.42))
      ],
      const SizedBox(height: 20),
      if (requiredDownload) ...[
        Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12)),
            child: const Text(
                'При скачивании GitHub получит номер издания и обычные сетевые сведения, включая IP. Учётные данные МЭШ, оценки и история полки не отправляются. Книга сохранится на устройстве.')),
        const SizedBox(height: 10),
        SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
                onPressed: widget.busy ? null : () => _deliver(e, true),
                icon: const Icon(Icons.download_rounded),
                label: Text(widget.busy
                    ? 'Скачиваем и проверяем…'
                    : 'Скачать на мою полку'))),
      ] else ...[
        SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
                onPressed: widget.busy ? null : () => _read(e),
                icon: const Icon(Icons.auto_stories_rounded),
                label: Text(saved == null ? 'Читать' : 'Продолжить чтение'))),
        if (saved == null) ...[
          const SizedBox(height: 9),
          SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                  onPressed: widget.busy ? null : () => _deliver(e, true),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('На мою полку'))),
          const SizedBox(height: 6),
          Text(
              'Без добавления на полку книга откроется временно; ход чтения не сохранится.',
              style: TextStyle(
                  color: cs.onSurfaceVariant, fontSize: 12, height: 1.4))
        ],
        if (saved != null)
          Text(
              'Книга сохранена. Можно читать и возвращаться к закладкам без интернета.',
              style: TextStyle(
                  color: cs.onSurfaceVariant, fontSize: 13, height: 1.4)),
      ],
      if (_transferError != null) ...[
        const SizedBox(height: 12),
        Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(12)),
            child: Text(_transferError!,
                style: TextStyle(color: cs.onErrorContainer, height: 1.4)))
      ],
      const SizedBox(height: 24),
      Text('Об издании',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Text('${e.sourceTitle}\n${e.sourceEdition}',
          style: TextStyle(
              color: cs.onSurfaceVariant, fontSize: 12, height: 1.45)),
      const SizedBox(height: 8),
      Text(
          'Оригинальный текст находится в общественном достоянии. Цифровая редакция: участники русской Викитеки, №${e.revision}. Удалены служебные элементы и современные примечания; сохранён художественный текст. Охраняемый цифровой вклад — CC BY-SA 4.0.',
          style: TextStyle(
              color: cs.onSurfaceVariant, fontSize: 12, height: 1.45)),
      Wrap(spacing: 4, children: [
        TextButton(
            onPressed: () => _external(e.sourceUri),
            child: const Text('Источник ↗')),
        TextButton(
            onPressed: () => _external(e.historyUri),
            child: const Text('История ↗')),
        TextButton(
            onPressed: () => _external(CatalogEdition.licenseUri),
            child: const Text('Лицензия ↗'))
      ]),
    ]);
  }

  Widget _continue(BuildContext context, BookCatalog catalog, ReaderBook book) {
    final cs = Theme.of(context).colorScheme;
    final e = _editionFor(catalog, book);
    return Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: widget.busy ? null : () => widget.onOpenBook(book),
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  if (e != null)
                    SizedBox(
                        width: 55,
                        child: _Cover(edition: e, height: 82, mini: true))
                  else
                    const Icon(Icons.menu_book_rounded, size: 38),
                  const SizedBox(width: 13),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('Продолжить чтение',
                            style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(e?.title ?? book.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                            value: book.progress.clamp(0, 1).toDouble(),
                            borderRadius: BorderRadius.circular(8)),
                        const SizedBox(height: 4),
                        Text(
                            '${book.ordinal} из ${book.totalPages} · ${(book.progress * 100).round()}%',
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant))
                      ])),
                  const SizedBox(width: 8),
                  IconButton.filled(
                      onPressed:
                          widget.busy ? null : () => widget.onOpenBook(book),
                      tooltip: 'Продолжить',
                      icon: const Icon(Icons.play_arrow_rounded))
                ]))));
  }

  List<Widget> _myBooks(BuildContext context, BookCatalog catalog) {
    final cs = Theme.of(context).colorScheme;
    return [
      if (widget.continueBook != null &&
          widget.books.contains(widget.continueBook)) ...[
        _continue(context, catalog, widget.continueBook!),
        const SizedBox(height: 18)
      ],
      Row(children: [
        Expanded(
            child: Text('Мои книги',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800))),
        Text('${widget.books.length} / $readerMaxBooks',
            style: TextStyle(color: cs.onSurfaceVariant))
      ]),
      const SizedBox(height: 6),
      Text(
          widget.demo
              ? 'В деморежиме полка временная.'
              : 'Сохранённые книги доступны без сети. При выходе из аккаунта личная полка очищается.',
          style:
              TextStyle(color: cs.onSurfaceVariant, fontSize: 12, height: 1.4)),
      const SizedBox(height: 12),
      OutlinedButton.icon(
          onPressed: widget.busy ? null : widget.onImport,
          icon: const Icon(Icons.note_add_outlined),
          label: const Text('Выбрать файл TXT / EPUB / FB2')),
      const SizedBox(height: 8),
      if (widget.books.isEmpty)
        Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: cs.surfaceContainer,
                borderRadius: BorderRadius.circular(18)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.bookmarks_outlined, size: 30),
              const SizedBox(height: 10),
              const Text('Полка ждёт первую книгу',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Скачайте книгу из каталога или добавьте свой файл.'),
              TextButton(
                  onPressed: () => setState(() => _shelf = false),
                  child: const Text('К каталогу'))
            ])),
      for (var i = 0; i < widget.books.length; i++)
        _savedRow(context, catalog, i),
    ];
  }

  Widget _savedRow(BuildContext context, BookCatalog catalog, int index) {
    final book = widget.books[index], e = _editionFor(catalog, book);
    final cs = Theme.of(context).colorScheme;
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          if (e != null)
            SizedBox(
                width: 56, child: _Cover(edition: e, height: 82, mini: true))
          else
            const SizedBox(
                width: 56, height: 72, child: Icon(Icons.description_outlined)),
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
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        if (e != null)
                          Text(e.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: cs.onSurfaceVariant, fontSize: 12)),
                        const SizedBox(height: 7),
                        LinearProgressIndicator(
                            value: book.progress.clamp(0, 1).toDouble(),
                            borderRadius: BorderRadius.circular(6)),
                        const SizedBox(height: 3),
                        Text('${book.ordinal}/${book.totalPages}',
                            style: TextStyle(
                                fontSize: 11, color: cs.onSurfaceVariant))
                      ]))),
          PopupMenuButton<String>(
              tooltip: 'Действия с книгой',
              enabled: !widget.busy,
              onSelected: (value) {
                if (value == 'detail' && e != null) {
                  _choose(e);
                } else if (value == 'remove') {
                  widget.onRemoveBook(index);
                }
              },
              itemBuilder: (_) => [
                    if (e != null)
                      const PopupMenuItem(
                          value: 'detail', child: Text('Об издании')),
                    const PopupMenuItem(
                        value: 'remove', child: Text('Удалить с полки'))
                  ])
        ]));
  }

  List<Widget> _onlineWidgets(BuildContext context, BookCatalog catalog) {
    final cs = Theme.of(context).colorScheme;
    final approved =
        _lastQuery == null ? <CatalogEdition>[] : catalog.search(_lastQuery!);
    final known = approved.map((e) => e.sourceTitle).toSet();
    return [
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              onPressed: () => setState(() {
                    _cancelOnline(clear: true);
                    _online = false;
                  }),
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('К каталогу МЭШапа'))),
      Text('Поиск в Викитеке',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      const Text(
          'Это официальный внешний каталог. Результаты вне коллекции МЭШапа можно открыть в браузере, но не автоматически скачать.'),
      const SizedBox(height: 12),
      Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14)),
          child: const Text(
              'При нажатии «Отправить поиск» введённый книжный запрос, IP и обычные сведения клиента получит ru.wikisource.org. Школьные аккаунты, оценки и история полки не передаются. Не вводите личные данные.')),
      const SizedBox(height: 12),
      TextField(
          key: const ValueKey('wiki_query'),
          controller: _onlineQuery,
          maxLength: 120,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          autocorrect: false,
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
          icon: const Icon(Icons.search_rounded),
          label: const Text('Отправить поиск')),
      if (_onlineBusy) ...[
        const LinearProgressIndicator(),
        TextButton(
            onPressed: () => setState(() => _cancelOnline(clear: true)),
            child: const Text('Отменить'))
      ],
      if (_onlineError != null)
        Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(12)),
            child: Text(_onlineError!,
                style: TextStyle(color: cs.onErrorContainer))),
      if (_lastQuery != null && !_onlineBusy) ...[
        if (approved.isNotEmpty) ...[
          const SizedBox(height: 17),
          Text('В коллекции МЭШапа · ${approved.length}',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          for (final e in approved) _editionRow(context, e)
        ],
        const SizedBox(height: 16),
        Text('Результаты всей Викитеки',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        if (_hits.isEmpty && _onlineError == null)
          const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Викитека не вернула совпадений.')),
        for (final hit in _hits.where((hit) => !known.contains(hit.title)))
          ListTile(
              leading: const Icon(Icons.open_in_new),
              title: Text(hit.title),
              subtitle: const Text('Внешняя страница · не загружается в МЭШап'),
              onTap: () => _external(hit.uri)),
        if (_nextOffset != null)
          OutlinedButton(
              onPressed: () => _searchOnline(more: true),
              child: const Text('Следующая страница Викитеки')),
      ],
    ];
  }
}

/// A small, consistent set of original typographic covers, not publisher art.
class _Cover extends StatelessWidget {
  const _Cover(
      {required this.edition, required this.height, this.mini = false});
  final CatalogEdition edition;
  final double height;
  final bool mini;
  @override
  Widget build(BuildContext context) {
    final tone = switch (edition.color) {
      'terracotta' => const Color(0xff8a4538),
      'ochre' => const Color(0xff755523),
      'leaf' => const Color(0xff385e48),
      'navy' => const Color(0xff354b73),
      _ => const Color(0xff4c5369)
    };
    const paper = Color(0xfff9ecd4);
    return ExcludeSemantics(
        child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.1,
            child: ClipRRect(
                borderRadius: BorderRadius.circular(mini ? 7 : 10),
                child: Container(
                    height: height,
                    decoration: BoxDecoration(
                        color: tone,
                        border: Border(
                            left: BorderSide(
                                color: const Color(0x35000000),
                                width: mini ? 4 : 7))),
                    child: Stack(fit: StackFit.expand, children: [
                      CustomPaint(
                          painter: _CoverLines(
                              seed: edition.id.codeUnits
                                  .fold<int>(0, (n, c) => n + c),
                              color: paper.withValues(alpha: .27))),
                      Padding(
                          padding: EdgeInsets.all(mini ? 5 : 11),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!mini)
                                  Text(
                                      (edition.author
                                                  .split(' ')
                                                  .first
                                                  .characters
                                                  .first +
                                              '. ' +
                                              edition.author.split(' ').last)
                                          .toUpperCase(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: paper,
                                          fontSize: 8.5,
                                          letterSpacing: .6,
                                          fontWeight: FontWeight.w700)),
                                Expanded(child: LayoutBuilder(
                                    builder: (context, constraints) {
                                  if (mini)
                                    return Center(
                                        child: Text(
                                            edition.title.characters.first
                                                .toUpperCase(),
                                            style: const TextStyle(
                                                color: paper,
                                                fontFamily: 'serif',
                                                fontSize: 21,
                                                fontWeight: FontWeight.w700)));
                                  final words = edition.title
                                      .split(RegExp(r'[\s–—-]+'))
                                      .where((w) => w.isNotEmpty);
                                  var size = 17.0;
                                  final scaler =
                                      MediaQuery.textScalerOf(context);
                                  double measure(String word, double fontSize) {
                                    final painter = TextPainter(
                                        textDirection: TextDirection.ltr,
                                        textScaler: scaler,
                                        text: TextSpan(
                                            text: word,
                                            style: TextStyle(
                                                fontFamily: 'serif',
                                                fontWeight: FontWeight.w700,
                                                fontSize: fontSize)));
                                    painter.layout();
                                    final width = painter.width;
                                    painter.dispose();
                                    return width;
                                  }

                                  while (size > 9.5 &&
                                      words.any((w) =>
                                          measure(w, size) >
                                          constraints.maxWidth)) size -= .5;
                                  return Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(edition.title,
                                          maxLines: 5,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              color: paper,
                                              fontFamily: 'serif',
                                              fontSize: size,
                                              height: 1.16,
                                              fontWeight: FontWeight.w700)));
                                })),
                                if (!mini)
                                  Text('${edition.year}',
                                      style: const TextStyle(
                                          color: paper,
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600)),
                              ])),
                    ])))));
  }
}

class _CoverLines extends CustomPainter {
  const _CoverLines({required this.seed, required this.color});
  final int seed;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final x = size.width, y = size.height;
    canvas.drawRect(Rect.fromLTWH(3, 3, x - 6, y - 6), p);
    if (seed % 3 == 0) {
      for (var i = 0; i < 5; i++) {
        canvas.drawArc(
            Rect.fromCenter(
                center: Offset(x * .98, y * .83),
                width: x * (.38 + i * .25),
                height: y * (.16 + i * .18)),
            3.1,
            3.0,
            false,
            p);
      }
    } else if (seed % 3 == 1) {
      for (var i = 0; i < 5; i++) {
        canvas.drawLine(
            Offset(x * .5 + i * 4, y), Offset(x, y * .35 + i * 6), p);
      }
    } else {
      final q = Path()
        ..moveTo(x * .56, y * .14)
        ..lineTo(x * .9, y * .33)
        ..lineTo(x * .71, y * .56)
        ..lineTo(x * .95, y * .78);
      canvas.drawPath(q, p);
      canvas.drawCircle(Offset(x * .83, y * .72), x * .15, p);
    }
  }

  @override
  bool shouldRepaint(covariant _CoverLines old) =>
      old.seed != seed || old.color != color;
}

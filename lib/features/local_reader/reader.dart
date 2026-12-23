import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/services/account_privacy.dart';
import '../../state/app_controller.dart';
import '../frog_guide/companion/events.dart';
import '../frog_guide/companion/lane.dart';
import 'reader_model.dart';
import 'reader_store.dart';

String? _owner(AppController ctrl) {
  final session = ctrl.session;
  if (session == null ||
      !session.isAuthenticated ||
      ctrl.signOut != SignOutState.idle) {
    return null;
  }
  if (session.isDemo) return 'demo';
  if (session.profileId <= 0 ||
      session.studentId <= 0 ||
      session.personGuid.isEmpty) return null;
  return sha256
      .convert(
        utf8.encode(
          '${session.profileId}:${session.studentId}:${session.personGuid}',
        ),
      )
      .toString();
}

ReaderBook _parse(Map<dynamic, dynamic> picked) => parseReaderFile(picked);

/// Book titles, page text, search and progress stay in reader widgets and
/// storage. The frog receives only position-independent coarse event ticks.
Future<void> openLocalReader(BuildContext context, AppController ctrl) async {
  final owner = _owner(ctrl);
  if (owner == null || ctrl.isAppLocked) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Локальная полка недоступна')));
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/local-reader/library'),
      builder: (_) => _Library(ctrl: ctrl, owner: owner),
    ),
  );
}

class _Guard {
  _Guard(this.ctrl, this.owner)
      : epoch = AccountPrivacy.generation,
        demoSession = ctrl.isDemo ? ctrl.session : null;
  final AppController ctrl;
  final String owner;
  final int epoch;
  final Object? demoSession;
  bool invalidated = false;
  bool get owns {
    if (epoch != AccountPrivacy.generation ||
        _owner(ctrl) != owner ||
        (owner == 'demo' && !identical(demoSession, ctrl.session))) {
      invalidated = true;
    }
    return !invalidated;
  }

  bool get visible => owns && !ctrl.isAppLocked;
}

class _Library extends StatefulWidget {
  const _Library({required this.ctrl, required this.owner});
  final AppController ctrl;
  final String owner;
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  late final guard = _Guard(widget.ctrl, widget.owner);
  late final store = ReaderStore(widget.owner);
  ReaderShelf? shelf;
  bool busy = true;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await store.load();
      if (mounted && guard.owns)
        setState(() {
          shelf = result;
          busy = false;
          failed = false;
        });
    } catch (_) {
      if (mounted && guard.owns)
        setState(() {
          busy = false;
          failed = true;
        });
    }
  }

  void _message(String msg) {
    if (mounted && guard.visible) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _import() async {
    if (busy || shelf == null || !guard.visible) return;
    if (shelf!.books.length >= readerMaxBooks) {
      _message('Полка заполнена. Удалите ненужную книгу.');
      return;
    }
    setState(() => busy = true);
    ReaderBook? added;
    try {
      // Only this explicit button can open a picker. Cancellation is a no-op.
      final picked = await store.pick();
      if (picked == null || !mounted || !guard.visible) return;
      final book = await compute(_parse, picked);
      if (!mounted || !guard.visible) return;
      added = book;
      shelf!.books.add(book);
      await store.save(shelf!);
    } catch (_) {
      if (added != null) shelf?.books.remove(added);
      _message(
        'Не удалось импортировать. Нужен TXT/FB2 в UTF-8 или EPUB без защиты, в пределах лимитов.',
      );
    } finally {
      if (mounted && guard.owns) setState(() => busy = false);
    }
  }

  Future<void> _delete(int index) async {
    if (busy || !guard.visible) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить книгу с полки?'),
        content: const Text(
          'Прогресс и закладки этой копии тоже удалятся. Исходный файл останется.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || !guard.visible) return;
    final book = shelf!.books.removeAt(index);
    setState(() => busy = true);
    try {
      await store.save(shelf!);
    } catch (_) {
      shelf!.books.insert(index, book);
      _message('Не удалось удалить книгу');
    } finally {
      if (mounted && guard.owns) setState(() => busy = false);
    }
  }

  Future<void> _open(ReaderBook book) async {
    if (busy || !guard.visible) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/frog/reader'),
        builder: (_) =>
            _BookPage(guard: guard, store: store, shelf: shelf!, book: book),
      ),
    );
    if (mounted && guard.owns) setState(() {});
  }

  Widget _bookTile(int index) {
    final book = shelf!.books[index];
    return ListTile(
      leading: const Icon(Icons.menu_book_outlined),
      title: Text(book.name),
      subtitle: Text('Страница ${book.ordinal} из ${book.totalPages}'),
      onTap: busy ? null : () => _open(book),
      trailing: IconButton(
        tooltip: 'Удалить книгу',
        icon: const Icon(Icons.delete_outline),
        onPressed: busy ? null : () => _delete(index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ctrl,
        builder: (context, _) {
          if (!guard.visible) return const _PrivateUnavailable();
          return Scaffold(
            appBar: AppBar(title: const Text('Локальная читалка')),
            body: SafeArea(
              child: failed
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Не удалось открыть локальную полку'),
                          TextButton(
                            onPressed: () {
                              setState(() => busy = true);
                              _load();
                            },
                            child: const Text('Повторить'),
                          ),
                        ],
                      ),
                    )
                  : shelf == null
                      ? const Center(child: CircularProgressIndicator())
                      : ListView(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(widget.owner == 'demo'
                                      ? 'Демо: книги хранятся только в этой открытой полке. После выхода с экрана они исчезнут.'
                                      : 'Книги остаются на устройстве, отдельно от дневника и резервных копий. Выход из аккаунта очищает полку.'),
                                  const SizedBox(height: 8),
                                  FilledButton.icon(
                                    onPressed: busy ? null : _import,
                                    icon: const Icon(Icons.add),
                                    label: const Text(
                                        'Выбрать файл TXT / EPUB / FB2'),
                                  ),
                                  const Text(
                                      'TXT и FB2: UTF-8, до 2 МиБ. EPUB: до 12 МиБ, без DRM. PDF не поддерживается. До 20 книг, только текст.'),
                                  if (busy) const LinearProgressIndicator(),
                                ],
                              ),
                            ),
                            if (shelf!.books.isEmpty)
                              const Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Center(
                                      child: Text('На полке пока нет книг')))
                            else
                              for (var index = 0;
                                  index < shelf!.books.length;
                                  index++)
                                _bookTile(index),
                          ],
                        ),
            ),
          );
        },
      );
}

class _PrivateUnavailable extends StatelessWidget {
  const _PrivateUnavailable();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Читалка')),
        body:
            const Center(child: Text('Полка недоступна для текущего профиля')),
      );
}

class _BookPage extends StatefulWidget {
  const _BookPage({
    required this.guard,
    required this.store,
    required this.shelf,
    required this.book,
  });
  final _Guard guard;
  final ReaderStore store;
  final ReaderShelf shelf;
  final ReaderBook book;
  @override
  State<_BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<_BookPage> {
  ReaderBook get book => widget.book;
  ReaderShelf get shelf => widget.shelf;
  late bool sequential = book.page == 0;
  final completed = <int>{};
  final scroller = ScrollController();
  int chapterTick = 0;
  bool saving = false;

  @override
  void dispose() {
    scroller.dispose();
    super.dispose();
  }

  Future<bool> _persist() async {
    try {
      if (!widget.guard.visible) return false;
      await widget.store.save(shelf);
      return true;
    } catch (_) {
      if (mounted && widget.guard.visible)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось сохранить изменение')),
        );
      return false;
    }
  }

  void _top() {
    if (scroller.hasClients) scroller.jumpTo(0);
  }

  Future<void> _move(
    int c,
    int p, {
    bool advance = false,
    bool finish = false,
  }) async {
    if (saving || !widget.guard.visible) return;
    final oldC = book.chapter, oldP = book.page, oldSequential = sequential;
    final last = oldP == book.chapters[oldC].pages.length - 1;
    final newlyCompleted = advance &&
        last &&
        sequential &&
        !completed.contains(oldC) &&
        (finish || c == oldC + 1);
    setState(() {
      saving = true;
      book.chapter = c;
      book.page = p;
      if (c != oldC || !advance) sequential = p == 0;
    });
    final ok = await _persist();
    if (!mounted || !widget.guard.owns) return;
    setState(() {
      saving = false;
      if (!ok) {
        book.chapter = oldC;
        book.page = oldP;
        sequential = oldSequential;
      }
      if (ok && newlyCompleted) {
        completed.add(oldC);
        chapterTick++;
      }
    });
    if (ok && !finish) _top();
  }

  Future<void> _next() async {
    if (book.page + 1 < book.chapters[book.chapter].pages.length) {
      await _move(book.chapter, book.page + 1, advance: true);
    } else if (book.chapter + 1 < book.chapters.length) {
      await _move(book.chapter + 1, 0, advance: true);
    } else {
      await _move(book.chapter, book.page, advance: true, finish: true);
    }
  }

  void _previous() {
    if (book.page > 0) {
      _move(book.chapter, book.page - 1);
    } else if (book.chapter > 0) {
      _move(book.chapter - 1, book.chapters[book.chapter - 1].pages.length - 1);
    }
  }

  Future<void> _mark() async {
    if (saving || !widget.guard.visible) return;
    final pos = book.position;
    final existed = book.bookmarks.contains(pos);
    if (!existed && book.bookmarks.length >= 800) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Достигнут предел закладок')));
      return;
    }
    setState(() {
      saving = true;
      if (existed) {
        book.bookmarks.remove(pos);
      } else {
        book.bookmarks.add(pos);
      }
    });
    final ok = await _persist();
    if (mounted && widget.guard.owns)
      setState(() {
        saving = false;
        if (!ok) {
          if (existed) {
            book.bookmarks.add(pos);
          } else {
            book.bookmarks.remove(pos);
          }
        }
      });
  }

  Future<void> _appearance(int theme, double scale) async {
    if (saving || !widget.guard.visible) return;
    final oldT = shelf.theme, oldS = shelf.scale;
    setState(() {
      saving = true;
      shelf.theme = theme;
      shelf.scale = scale;
    });
    final ok = await _persist();
    if (mounted && widget.guard.owns)
      setState(() {
        saving = false;
        if (!ok) {
          shelf.theme = oldT;
          shelf.scale = oldS;
        }
      });
  }

  Future<void> _index(_IndexKind kind) async {
    final destination = await Navigator.of(context).push<(int, int)>(
      MaterialPageRoute(
        settings: const RouteSettings(name: '/local-reader/index'),
        builder: (_) => _IndexPage(guard: widget.guard, book: book, kind: kind),
      ),
    );
    if (destination != null && mounted && widget.guard.visible) {
      await _move(destination.$1, destination.$2);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.guard.ctrl,
        builder: (context, _) {
          if (!widget.guard.visible) return const _PrivateUnavailable();
          final bg = switch (shelf.theme) {
            1 => const Color(0xff17191c),
            2 => const Color(0xfffff0d7),
            _ => const Color(0xfffafafa),
          };
          final fg = shelf.theme == 1
              ? const Color(0xfff0f0f0)
              : const Color(0xff26221e);
          final chapter = book.chapters[book.chapter];
          final last = book.chapter == book.chapters.length - 1 &&
              book.page == chapter.pages.length - 1;
          return Scaffold(
            appBar: AppBar(
              title:
                  Text(book.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              actions: [
                FrogMomentLane(
                  ctrl: widget.guard.ctrl,
                  place: FrogPlace.reader,
                  chapterTick: chapterTick,
                ),
                IconButton(
                  tooltip: 'Закладка',
                  onPressed: saving ? null : _mark,
                  icon: Icon(
                    book.bookmarks.contains(book.position)
                        ? Icons.bookmark
                        : Icons.bookmark_border,
                  ),
                ),
                PopupMenuButton<String>(
                  enabled: !saving,
                  tooltip: 'Настройки чтения',
                  onSelected: (v) {
                    if (v == 'toc') {
                      _index(_IndexKind.toc);
                    } else if (v == 'marks') {
                      _index(_IndexKind.marks);
                    } else if (v == 'search') {
                      _index(_IndexKind.search);
                    } else if (v == 'smaller') {
                      _appearance(
                          shelf.theme, (shelf.scale - .1).clamp(.9, 1.5));
                    } else if (v == 'larger') {
                      _appearance(
                          shelf.theme, (shelf.scale + .1).clamp(.9, 1.5));
                    } else {
                      _appearance(int.parse(v), shelf.scale);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'toc', child: Text('Оглавление')),
                    PopupMenuItem(value: 'marks', child: Text('Закладки')),
                    PopupMenuItem(value: 'search', child: Text('Поиск')),
                    PopupMenuItem(value: '0', child: Text('Светлая тема')),
                    PopupMenuItem(value: '1', child: Text('Тёмная тема')),
                    PopupMenuItem(value: '2', child: Text('Тёплая тема')),
                    PopupMenuItem(
                        value: 'larger', child: Text('Увеличить текст')),
                    PopupMenuItem(
                        value: 'smaller', child: Text('Уменьшить текст')),
                  ],
                ),
              ],
            ),
            body: SafeArea(
              child: Column(
                children: [
                  const FrogCaption(place: FrogPlace.reader),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        Text(
                          chapter.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        LinearProgressIndicator(value: book.progress),
                        Text('Страница ${book.ordinal} из ${book.totalPages}'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ColoredBox(
                      color: bg,
                      child: Scrollbar(
                        controller: scroller,
                        child: SingleChildScrollView(
                          controller: scroller,
                          padding: const EdgeInsets.all(20),
                          child: SelectableText(
                            chapter.pages[book.page],
                            style: TextStyle(
                              color: fg,
                              fontSize: 18 * shelf.scale,
                              height: 1.55,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Предыдущая страница',
                          onPressed:
                              saving || book.ordinal == 1 ? null : _previous,
                          icon: const Icon(Icons.arrow_back),
                        ),
                        Flexible(
                          child: Text(
                            last ? 'Конец книги' : 'Листайте страницы',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        IconButton(
                          tooltip:
                              last ? 'Завершить книгу' : 'Следующая страница',
                          onPressed: saving ||
                                  (last && completed.contains(book.chapter))
                              ? null
                              : _next,
                          icon: Icon(last ? Icons.check : Icons.arrow_forward),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

enum _IndexKind { toc, marks, search }

class _IndexPage extends StatefulWidget {
  const _IndexPage({
    required this.guard,
    required this.book,
    required this.kind,
  });
  final _Guard guard;
  final ReaderBook book;
  final _IndexKind kind;
  @override
  State<_IndexPage> createState() => _IndexPageState();
}

class _IndexPageState extends State<_IndexPage> {
  String query = '';
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.guard.ctrl,
        builder: (context, _) {
          if (!widget.guard.visible) return const _PrivateUnavailable();
          final hits = <(int, int, String)>[];
          final book = widget.book;
          final term = query.trim().toLowerCase();
          for (var c = 0; c < book.chapters.length; c++) {
            final chapter = book.chapters[c];
            if (widget.kind == _IndexKind.toc) {
              hits.add((c, 0, chapter.title));
              continue;
            }
            for (var p = 0; p < chapter.pages.length; p++) {
              if (widget.kind == _IndexKind.marks &&
                  book.bookmarks.contains('$c:$p')) {
                hits.add((c, p, '${chapter.title} · ${p + 1}'));
              } else if (widget.kind == _IndexKind.search &&
                  term.isNotEmpty &&
                  chapter.pages[p].toLowerCase().contains(term)) {
                hits.add((c, p, '${chapter.title} · страница ${p + 1}'));
              }
            }
          }
          return Scaffold(
            appBar: AppBar(
              title: Text(switch (widget.kind) {
                _IndexKind.toc => 'Оглавление',
                _IndexKind.marks => 'Закладки',
                _IndexKind.search => 'Поиск',
              }),
            ),
            body: SafeArea(
              child: Column(
                children: [
                  if (widget.kind == _IndexKind.search)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: TextField(
                        maxLength: 100,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Найти в книге',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (s) => setState(() => query = s),
                      ),
                    ),
                  Expanded(
                    child: hits.isEmpty
                        ? Center(
                            child: Text(
                              widget.kind == _IndexKind.search && term.isEmpty
                                  ? 'Введите слово или фразу'
                                  : 'Ничего не найдено',
                            ),
                          )
                        : ListView.builder(
                            itemCount: hits.length,
                            itemBuilder: (context, i) {
                              final h = hits[i];
                              return ListTile(
                                title: Text(h.$3),
                                onTap: () =>
                                    Navigator.pop(context, (h.$1, h.$2)),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

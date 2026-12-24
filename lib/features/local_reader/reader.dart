import 'dart:async';
import '../../core/models/frog_presence.dart';
import '../frog_guide/companion/world.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/models/mesh_models.dart';
import '../../core/models/app_settings.dart';
import '../../ui/studio/tab_destinations.dart';
import '../frog_guide/target.dart';
import '../book_catalog/desk.dart';
import '../book_catalog/providers.dart';
import 'package:flutter/services.dart';
import '../book_catalog/online_source.dart' show WikisourceClient, WikiFailure;
import '../../core/models/pinned_material.dart';
import '../../core/services/account_privacy.dart';
import '../../state/app_controller.dart';
import '../frog_guide/companion/events.dart';
import '../frog_guide/companion/lane.dart';
import 'reader_model.dart';
import 'reader_store.dart';

String? _owner(AppController ctrl) => ctrl.signOut == SignOutState.idle
    ? readerOwnerForSession(ctrl.session)
    : null;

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
  const tab = NavTabId.reader;
  final navigate = TabDestinations.of(context);
  if (navigate != null && ctrl.activeNavTabs.contains(tab)) {
    navigate(tab);
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/local-reader/library'),
      builder: (_) => LocalReaderLibrary(ctrl: ctrl),
    ),
  );
}

/// The dedicated Books tab and fallback route use the same guarded shelf.
class LocalReaderLibrary extends StatefulWidget {
  const LocalReaderLibrary(
      {super.key,
      required this.ctrl,
      this.embedded = false,
      this.wikiClient,
      this.providers});
  final AppController ctrl;
  final bool embedded;
  final WikisourceClient? wikiClient;
  final BookProviders? providers;

  @override
  State<LocalReaderLibrary> createState() => _LocalReaderLibraryState();
}

class _LocalReaderLibraryState extends State<LocalReaderLibrary> {
  Object? _startedIdentity;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ctrl,
        builder: (context, _) {
          final ctrl = widget.ctrl;
          final owner = _owner(ctrl);
          final identity = (
            ctrl,
            owner,
            AccountPrivacy.generation,
            ctrl.isDemo ? ctrl.session : null,
            widget.wikiClient,
            widget.providers
          );
          if (_startedIdentity != identity) _startedIdentity = null;
          final area =
              context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible !=
                  false;
          final current = ModalRoute.isCurrentOf(context) != false;
          if (_startedIdentity == null &&
              owner != null &&
              !ctrl.isAppLocked &&
              (!widget.embedded || area) &&
              current) {
            _startedIdentity = identity;
          }
          // Never mount the private shelf for an unvisited IndexedStack child or
          // an initially locked owner. Once visited, retain its lease while a
          // legitimate book route covers it or a temporary PIN lock is active.
          if (owner == null || _startedIdentity == null) {
            return widget.embedded
                ? Center(
                    child: Text(ctrl.isAppLocked
                        ? 'Полка недоступна для текущего профиля'
                        : 'Локальная полка недоступна'))
                : const _PrivateUnavailable();
          }
          return _Library(
              key: ValueKey(identity),
              ctrl: ctrl,
              owner: owner,
              embedded: widget.embedded,
              wikiClient: widget.wikiClient,
              providers: widget.providers);
        },
      );
}

enum _AttachmentChoice { internal, external }

class _OpeningAttachment {
  const _OpeningAttachment(this.context, this.guard);
  final BuildContext context;
  final _Guard guard;
  bool get blocks => context.mounted && guard.visible;
}

final _openingAttachment = Expando<_OpeningAttachment>('reader attachment');

String? pinnedReaderFormat(PinnedMaterial item) => readerAttachmentFormat(
      item.originalFileName.isNotEmpty
          ? item.originalFileName
          : item.effectiveFileName,
    );

/// Common entry point for lessons, homework and pinned materials. The first
/// tap presents a choice; cancellation performs no I/O. Internal reading uses
/// a temporary in-memory book, never the personal shelf or diary backup.
Future<void> openReaderAttachmentWithChoice(
  BuildContext context,
  AppController ctrl, {
  LessonAttachment? attachment,
  PinnedMaterial? pinned,
  ValueChanged<bool>? onLoading,
}) async {
  if ((attachment == null) == (pinned == null)) return;
  if (pinned != null && !ctrl.canReadPinnedAttachment(pinned)) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
            'Закрепление не подтверждено для текущего ученика. Откройте исходный материал урока или ДЗ и закрепите его заново.')));
    return;
  }
  final format = attachment != null
      ? readerAttachmentFormat(attachment.name)
      : pinnedReaderFormat(pinned!);
  final owner = _owner(ctrl);
  if (owner == 'demo' && format == 'epub') {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
            'В демо нет EPUB-вложения. Импортируйте локальный EPUB через читалку.')));
    return;
  }
  final ticket = ctrl.readerAttachmentTicket;
  if (format == null ||
      owner == null ||
      ticket == null ||
      _openingAttachment[ctrl]?.blocks == true) return;
  final guard = _Guard(ctrl, owner, attachmentTicket: ticket, pinned: pinned);
  if (!guard.visible) return;
  final blocker = _OpeningAttachment(context, guard);
  _openingAttachment[ctrl] = blocker;
  var loading = false;
  bool current() =>
      context.mounted &&
      guard.visible &&
      ModalRoute.isCurrentOf(context) != false;
  try {
    final choice = await showDialog<_AttachmentChoice>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Как открыть вложение?'),
        content: const Text(
          'В читалке документ откроется временно, без добавления на полку. Другое приложение получит доступ к временной копии и может сохранить прочитанные данные.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, _AttachmentChoice.external),
            child: const Text('Другое приложение'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, _AttachmentChoice.internal),
            child: const Text('Читать здесь'),
          ),
        ],
      ),
    );
    if (choice == null || !current()) return;
    loading = true;
    onLoading?.call(true);
    final rawName = attachment?.name ?? pinned!.effectiveFileName;
    final name = readerAttachmentName(rawName, format);
    final bytes = await ctrl.readReaderAttachment(
      ticket,
      owner: owner,
      format: format,
      attachment: attachment,
      pinned: pinned,
    );
    if (!current()) return;
    if (choice == _AttachmentChoice.external) {
      // No source URL, authorization header, cookie or public path is given
      // to the chosen application; only a time-limited, read-only URI grant.
      final ttl = ctrl.isPinEnabled
          ? (ctrl.settings.autoLockSeconds * 1000).clamp(1000, 120000)
          : 120000;
      if (!await ReaderStore.openExternalAttachment(
            owner,
            name,
            bytes,
            ttlMs: ttl,
          ) &&
          current()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось открыть файл в другом приложении'),
          ),
        );
      }
      return;
    }
    final prepared = await ReaderStore.prepareAttachment(owner, name, bytes);
    if (!current()) return;
    final book = await compute(_parse, prepared);
    if (!current()) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/frog/reader'),
        builder: (_) => _BookPage(
          guard: guard,
          store: null,
          shelf: ReaderShelf(books: [book]),
          book: book,
        ),
      ),
    );
  } catch (_) {
    if (current())
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Не удалось открыть вложение: формат, размер или доступ к материалу',
          ),
        ),
      );
  } finally {
    if (loading) onLoading?.call(false);
    if (identical(_openingAttachment[ctrl], blocker))
      _openingAttachment[ctrl] = null;
  }
}

class _Guard {
  _Guard(this.ctrl, this.owner, {this.attachmentTicket, this.pinned})
      : epoch = AccountPrivacy.generation,
        demoSession = ctrl.isDemo ? ctrl.session : null;
  final AppController ctrl;
  final String owner;
  final int epoch;
  final Object? demoSession;
  final int? attachmentTicket;
  final PinnedMaterial? pinned;
  bool invalidated = false;
  bool get owns {
    if (epoch != AccountPrivacy.generation ||
        _owner(ctrl) != owner ||
        (attachmentTicket != null &&
            !ctrl.readerAttachmentCurrent(attachmentTicket!, pinned: pinned)) ||
        (owner == 'demo' && !identical(demoSession, ctrl.session))) {
      invalidated = true;
    }
    return !invalidated;
  }

  bool get visible => owns && !ctrl.isAppLocked;
}

class _Library extends StatefulWidget {
  const _Library(
      {super.key,
      required this.ctrl,
      required this.owner,
      required this.embedded,
      this.wikiClient,
      this.providers});
  final AppController ctrl;
  final String owner;
  final bool embedded;
  final WikisourceClient? wikiClient;
  final BookProviders? providers;
  @override
  State<_Library> createState() => _LibraryState();
}

final _activeLibrary = Expando<_LibraryState>('reader shelf lease');

class _LibraryState extends State<_Library> with WidgetsBindingObserver {
  late final guard = _Guard(widget.ctrl, widget.owner);
  late final store = ReaderStore(widget.owner);
  ReaderShelf? shelf;
  bool busy = true;
  bool failed = false;
  bool duplicate = false;
  bool _areaVisible = true, _routeVisible = true;
  bool _foreground = true;
  bool _loading = false, _loadScheduled = false;
  int _loadTicket = 0;
  int _catalogEpoch = 0;

  bool get ownsLease => identical(_activeLibrary[widget.ctrl], this);
  bool get interactive =>
      mounted &&
      ownsLease &&
      guard.visible &&
      context.getInheritedWidgetOfExactType<FrogArea>()?.visible != false &&
      ModalRoute.isCurrentOf(context) != false;
  // A native document picker intentionally pauses the app; don't apply the
  // public-network cancellation rule to that established return path.
  bool get catalogActive => _foreground && interactive;

  bool get _loadAllowed =>
      mounted &&
      ownsLease &&
      guard.visible &&
      _foreground &&
      _areaVisible &&
      _routeVisible &&
      context.getInheritedWidgetOfExactType<FrogArea>()?.visible != false;

  @override
  void initState() {
    super.initState();
    final previous = _activeLibrary[widget.ctrl];
    if (previous != null && previous.mounted && previous.guard.owns) {
      duplicate = true;
      return;
    }
    _activeLibrary[widget.ctrl] = this;
    final initial = WidgetsBinding.instance.lifecycleState;
    _foreground = initial == null || initial == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    widget.ctrl.addListener(_visibilityChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _areaVisible =
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible !=
            false;
    _routeVisible = ModalRoute.isCurrentOf(context) != false;
    _visibilityChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() => _foreground = state == AppLifecycleState.resumed);
    _visibilityChanged();
  }

  void _visibilityChanged() {
    if (!mounted || duplicate || !ownsLease) return;
    if (!_loadAllowed) {
      // A load that began before backgrounding, a lock, or a tab/route
      // switch cannot later insert content even after a quick resume.
      _catalogEpoch++;

      if (_loading) {
        // A later unlock/tab visit gets a fresh result, never the late
        // completion from before the lock/hidden interval.
        _loading = false;
        _loadTicket++;
      }
      return;
    }
    if (shelf != null || failed || _loading || _loadScheduled) return;
    _loadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadScheduled = false;
      if (_loadAllowed && shelf == null && !failed && !_loading) _load();
    });
  }

  @override
  void dispose() {
    if (!duplicate) {
      widget.ctrl.removeListener(_visibilityChanged);
      WidgetsBinding.instance.removeObserver(this);
    }
    _loadTicket++;
    _catalogEpoch++;
    if (ownsLease) _activeLibrary[widget.ctrl] = null;
    super.dispose();
  }

  Future<void> _load() async {
    if (!_loadAllowed || _loading || shelf != null) return;
    _loading = true;
    final ticket = ++_loadTicket;
    try {
      final result = await store.load();
      if (ticket == _loadTicket && _loadAllowed)
        setState(() {
          shelf = result;
          busy = false;
          failed = false;
        });
    } catch (_) {
      if (ticket == _loadTicket && _loadAllowed)
        setState(() {
          busy = false;
          failed = true;
        });
    } finally {
      if (ticket == _loadTicket) {
        _loading = false;
        _visibilityChanged();
      }
    }
  }

  void _message(String msg) {
    if (interactive) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _import() async {
    if (busy || shelf == null || !interactive) return;
    if (shelf!.books.length >= readerMaxBooks) {
      _message('Полка заполнена. Удалите ненужную книгу.');
      return;
    }
    setState(() => busy = true);
    ReaderBook? added;
    try {
      // Only this explicit button can open a picker. Cancellation is a no-op.
      final picked = await store.pick();
      if (picked == null || !interactive) return;
      final book = await compute(_parse, picked);
      if (!interactive) return;
      added = book;
      shelf!.books.add(book);
      await store.save(shelf!);
    } catch (_) {
      if (added != null) shelf?.books.remove(added);
      _message(
        'Не удалось импортировать. Нужен TXT/FB2 в UTF-8 или EPUB без защиты, в пределах лимитов.',
      );
    } finally {
      if (mounted && ownsLease && guard.owns) setState(() => busy = false);
    }
  }

  Future<void> _delete(int index) async {
    if (busy || !interactive) return;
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
    if (yes != true || !interactive) return;
    final currentShelf = shelf!;
    final previousIndex = currentShelf.lastReadIndex;
    if (index < 0 || index >= currentShelf.books.length) return;
    final book = currentShelf.books.removeAt(index);
    if (previousIndex == index)
      currentShelf.lastReadIndex = null;
    else if (previousIndex != null && previousIndex > index)
      currentShelf.lastReadIndex = previousIndex - 1;
    setState(() => busy = true);
    try {
      await store.save(currentShelf);
    } catch (_) {
      currentShelf.books.insert(index, book);
      currentShelf.lastReadIndex = previousIndex;
      _message('Не удалось удалить книгу');
    } finally {
      if (mounted && ownsLease && guard.owns) setState(() => busy = false);
    }
  }

  Future<void> _open(ReaderBook book) async {
    if (busy || !interactive || shelf == null || !shelf!.books.contains(book))
      return;
    final currentShelf = shelf!;
    final openedIndex = currentShelf.books.indexOf(book);
    final previousIndex = currentShelf.lastReadIndex;
    setState(() => busy = true);
    try {
      // Only a deliberate opening of a saved book changes this pointer.
      // Neither importing/add-only nor transient catalog/attachment reading does.
      if (previousIndex != openedIndex) {
        currentShelf.lastReadIndex = openedIndex;
        try {
          await store.save(currentShelf);
        } catch (_) {
          currentShelf.lastReadIndex = previousIndex;
          _message('Не удалось запомнить последнюю книгу');
        }
      }
      if (!interactive || !identical(currentShelf, shelf)) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/frog/reader'),
          builder: (_) => _BookPage(
              guard: guard,
              store: store,
              shelf: currentShelf,
              book: book,
              canWrite: () => mounted && ownsLease),
        ),
      );
    } finally {
      if (mounted && ownsLease && guard.owns)
        setState(() {
          busy = false;
        });
    }
  }

  /// Catalog uses the same book renderer and private shelf lease. The loader
  /// supplies a checked edition (bundled or explicitly requested from a public
  /// source); this reader owns no network client or school-API route for it.
  /// Only the separate "На полку" action (saveOnly) may persist the text.
  Future<void> openCatalogBook({
    required String editionId,
    required Future<ReaderBook> Function() load,
    required bool Function(ReaderBook) matches,
    required bool saveOnly,
    bool openAfterSave = false,
  }) async {
    final currentShelf = shelf;
    if (busy ||
        currentShelf == null ||
        !catalogActive ||
        !RegExp(r'^[a-z0-9._-]{1,120}$').hasMatch(editionId)) return;
    final sameId = currentShelf.books
        .where((b) => b.catalogEditionId == editionId)
        .toList();
    final existing = sameId.where(matches).firstOrNull;
    if (existing != null) {
      if (saveOnly && !openAfterSave) {
        _message('Издание уже на полке');
      } else {
        await _open(existing);
      }
      return;
    }
    if (saveOnly && sameId.isNotEmpty) {
      _message(
          'На полке уже есть другое содержимое этого издания. Удалите прежнюю копию вручную.');
      return;
    }
    if (saveOnly && currentShelf.books.length >= readerMaxBooks) {
      _message('Полка заполнена. Удалите ненужную книгу.');
      return;
    }
    setState(() => busy = true);
    final ticket = _catalogEpoch;
    ReaderBook? added;
    try {
      final book = await load();
      if (ticket != _catalogEpoch ||
          !catalogActive ||
          !identical(currentShelf, shelf)) return;
      if (book.catalogEditionId != editionId || !matches(book))
        throw const FormatException();
      if (saveOnly) {
        // No overwrite, automatic import, or addition under another owner.
        added = book;
        currentShelf.books.add(book);
        await store.save(currentShelf);
        if (!openAfterSave) _message('Издание добавлено на полку');
        if (mounted &&
            catalogActive &&
            ticket == _catalogEpoch &&
            openAfterSave) {
          setState(() => busy = false);
          FrogScope.react(context, FrogPlace.reader, FrogCue.bookAdded);
          await _open(book);
        }
      } else {
        final preview = ReaderShelf(
            books: [book],
            theme: currentShelf.theme,
            scale: currentShelf.scale,
            leading: currentShelf.leading,
            margin: currentShelf.margin);
        await Navigator.of(context).push(MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/frog/reader'),
          builder: (_) =>
              _BookPage(guard: guard, store: null, shelf: preview, book: book),
        ));
      }
    } catch (e) {
      if (added != null) currentShelf.books.remove(added);
      if (ticket == _catalogEpoch && catalogActive) {
        _message(e is WikiFailure
            ? e.message
            : 'Не удалось открыть издание или сохранить его на полке');
      }
    } finally {
      if (mounted && ownsLease && guard.owns) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ctrl,
        builder: (context, _) {
          if (!guard.visible || duplicate || !ownsLease) {
            final message = duplicate
                ? 'Полка уже открыта во вкладке книг'
                : 'Полка недоступна для текущего профиля';
            return widget.embedded
                ? Center(child: Text(message))
                : Scaffold(
                    appBar: AppBar(title: const Text('Читалка')),
                    body: Center(child: Text(message)));
          }
          final body = SafeArea(
            child: failed
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Не удалось открыть локальную полку'),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              busy = true;
                              failed = false;
                            });
                            _visibilityChanged();
                          },
                          child: const Text('Повторить'),
                        ),
                      ],
                    ),
                  )
                : shelf == null
                    ? const Center(child: CircularProgressIndicator())
                    : ReaderDesk(
                        books: shelf!.books,
                        wiki: widget.wikiClient,
                        providers: widget.providers,
                        continueBook: shelf!.continueBook,
                        busy: busy,
                        onImport: _import,
                        onOpen: _open,
                        onRemove: _delete,
                        recommend:
                            widget.ctrl.settings.frogLife.recommendations,
                        acquire: (id, load, matches) => openCatalogBook(
                            editionId: id,
                            load: load,
                            matches: matches,
                            saveOnly: true,
                            openAfterSave: true),
                      ),
          );
          final visibleBody = TickerMode(
              enabled: _foreground && _areaVisible && _routeVisible,
              child: body);
          final content = widget.embedded
              ? visibleBody
              : Scaffold(
                  appBar: AppBar(title: const Text('Читалка')),
                  body: visibleBody);
          return TickerMode(
              enabled: _foreground && _areaVisible && _routeVisible,
              child: FrogReaderSurface(
                  child: FrogRoamingBody(
                      ctrl: widget.ctrl,
                      place: FrogPlace.reader,
                      reading: false,
                      atTop: true,
                      staticFallback: true,
                      ownCaption: true,
                      child: content)));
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
    this.canWrite,
  });
  final _Guard guard;
  final ReaderStore? store;
  final ReaderShelf shelf;
  final ReaderBook book;
  final bool Function()? canWrite;
  @override
  State<_BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<_BookPage> with WidgetsBindingObserver {
  Timer? _longReading;
  bool _alreadyLong = false, _foreground = true;
  bool get _frogPermitted =>
      mounted &&
      _foreground &&
      widget.guard.visible &&
      widget.guard.ctrl.signOut == SignOutState.idle &&
      widget.guard.ctrl.settings.frogPresence == FrogPresence.companion &&
      widget.guard.ctrl.settings.frogLife.eventsAllowed('reader') &&
      !widget.guard.ctrl.settings.frogLife.quiet;
  void _watchTime() {
    final active = _frogPermitted &&
        ModalRoute.isCurrentOf(context) != false &&
        TickerMode.of(context);
    if (!active) {
      _longReading?.cancel();
      _longReading = null;
      return;
    }
    if (!_alreadyLong)
      _longReading ??= Timer(const Duration(minutes: 4), () {
        _longReading = null;
        if (_frogPermitted && ModalRoute.isCurrentOf(context) != false) {
          _alreadyLong = true;
          FrogScope.react(context, FrogPlace.reader, FrogCue.readingLong);
        }
      });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.guard.ctrl.addListener(_scheduleWatch);
  }

  void _scheduleWatch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _watchTime();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watchTime();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _foreground = s == AppLifecycleState.resumed;
    if (!_foreground) {
      _longReading?.cancel();
      _longReading = null;
    } else {
      _scheduleWatch();
    }
  }

  ReaderBook get book => widget.book;
  ReaderShelf get shelf => widget.shelf;
  late bool sequential = book.page == 0;
  final completed = <int>{};
  final scroller = ScrollController();
  int chapterTick = 0;
  int pageUiPulse = 0;
  FrogCue? pageUiCue;
  bool saving = false;
  double? _scrub;
  void _seek(int ordinal) {
    if (saving || !widget.guard.visible) return;
    var left = ordinal.clamp(1, book.totalPages).toInt() - 1;
    for (var c = 0; c < book.chapters.length; c++) {
      final length = book.chapters[c].pages.length;
      if (left < length) {
        _move(c, left);
        return;
      }
      left -= length;
    }
  }

  @override
  void dispose() {
    _longReading?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.guard.ctrl.removeListener(_scheduleWatch);
    scroller.dispose();
    super.dispose();
  }

  Future<bool> _persist() async {
    try {
      if (!widget.guard.visible || widget.canWrite?.call() == false)
        return false;
      await widget.store?.save(shelf);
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
        if (finish && oldC == book.chapters.length - 1) {
          pageUiCue = FrogCue.bookFinished;
          pageUiPulse++;
        } else {
          pageUiCue = null;
        }
      } else if (ok && widget.guard.visible && (c != oldC || p != oldP)) {
        pageUiCue = FrogCue.readerPageTurned;
        pageUiPulse++;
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
        const SnackBar(content: Text('Достигнут предел закладок')),
      );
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

  Future<void> _appearance(int theme, double scale,
      {double? leading, double? margin}) async {
    if (saving || !widget.guard.visible) return;
    final oldT = shelf.theme,
        oldS = shelf.scale,
        oldL = shelf.leading,
        oldM = shelf.margin;
    setState(() {
      saving = true;
      shelf.theme = theme;
      shelf.scale = scale;
      if (leading != null) shelf.leading = leading;
      if (margin != null) shelf.margin = margin;
    });
    final ok = await _persist();
    if (mounted && widget.guard.owns)
      setState(() {
        saving = false;
        if (!ok) {
          shelf.theme = oldT;
          shelf.scale = oldS;
          shelf.leading = oldL;
          shelf.margin = oldM;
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
          final colors =
              readerColors(shelf.theme, Theme.of(context).colorScheme);
          final bg = colors.$1, fg = colors.$2;
          final chapter = book.chapters[book.chapter];
          final last = book.chapter == book.chapters.length - 1 &&
              book.page == chapter.pages.length - 1;
          return FrogRoamingBody(
              ctrl: widget.guard.ctrl,
              place: FrogPlace.reader,
              reading: true,
              chapterTick: chapterTick,
              uiCue: pageUiCue,
              uiPulse: pageUiPulse,
              atTop: true,
              child: Scaffold(
                backgroundColor: bg,
                appBar: AppBar(
                  backgroundColor: bg,
                  foregroundColor: fg,
                  surfaceTintColor: Colors.transparent,
                  systemOverlayStyle: SystemUiOverlayStyle(
                      statusBarColor: bg,
                      systemNavigationBarColor: bg,
                      statusBarIconBrightness: bg.computeLuminance() < .3
                          ? Brightness.light
                          : Brightness.dark,
                      systemNavigationBarIconBrightness:
                          bg.computeLuminance() < .3
                              ? Brightness.light
                              : Brightness.dark),
                  elevation: 0,
                  title: Text(book.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  actions: [
                    FrogMomentLane(
                      ctrl: widget.guard.ctrl,
                      place: FrogPlace.reader,
                      chapterTick: chapterTick,
                      uiCue: pageUiCue,
                      uiPulse: pageUiPulse,
                      reading: true,
                      preferBody: true,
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
                        if (v == 'source' && book.provenance != null) {
                          showDialog<void>(
                              context: context,
                              builder: (c) => AlertDialog(
                                      title: const Text('Об издании и правах'),
                                      content: SelectableText(book.provenance!),
                                      actions: [
                                        TextButton(
                                            onPressed: () => Navigator.pop(c),
                                            child: const Text('Закрыть'))
                                      ]));
                        } else if (v == 'toc') {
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
                        } else if (v == 'leading') {
                          _appearance(shelf.theme, shelf.scale,
                              leading: shelf.leading >= 2.0
                                  ? 1.35
                                  : shelf.leading + .25);
                        } else if (v == 'margin') {
                          _appearance(shelf.theme, shelf.scale,
                              margin:
                                  shelf.margin >= 36 ? 14 : shelf.margin + 6);
                        } else {
                          _appearance(int.parse(v), shelf.scale);
                        }
                      },
                      itemBuilder: (_) => [
                        if (book.provenance != null)
                          const PopupMenuItem(
                              value: 'source',
                              child: Text('Об издании и правах')),
                        PopupMenuItem(value: 'toc', child: Text('Оглавление')),
                        PopupMenuItem(value: 'marks', child: Text('Закладки')),
                        PopupMenuItem(value: 'search', child: Text('Поиск')),
                        PopupMenuItem(
                            value: '0', child: Text('Как в приложении')),
                        PopupMenuItem(value: '3', child: Text('Светлая тема')),
                        PopupMenuItem(value: '4', child: Text('AMOLED')),
                        PopupMenuItem(
                            value: 'leading',
                            child: Text('Межстрочный интервал')),
                        PopupMenuItem(
                            value: 'margin', child: Text('Ширина полей')),
                        PopupMenuItem(value: '1', child: Text('Тёмная тема')),
                        PopupMenuItem(value: '2', child: Text('Сепия')),
                        PopupMenuItem(
                            value: 'larger', child: Text('Увеличить текст')),
                        PopupMenuItem(
                            value: 'smaller', child: Text('Уменьшить текст')),
                      ],
                    ),
                  ],
                ),
                body: FrogPlatform(FrogPlatformKind.heading, 'reader-body-top',
                    child: SafeArea(
                      child: Column(children: [
                        const FrogCaption(place: FrogPlace.reader),
                        if (book.author?.isNotEmpty == true)
                          Text(book.author!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: fg, fontWeight: FontWeight.w600)),
                        if (widget.store == null)
                          Padding(
                              padding: const EdgeInsets.fromLTRB(18, 2, 18, 3),
                              child: Text(
                                  'Временное чтение · не сохранено на полку',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: fg.withValues(alpha: .68),
                                      fontSize: 11))),
                        if (book.chapters.length > 1)
                          Padding(
                              padding: const EdgeInsets.fromLTRB(18, 8, 18, 2),
                              child: Text(chapter.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: fg.withValues(alpha: .72),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12))),
                        Expanded(
                            child: GestureDetector(
                          onHorizontalDragEnd: (details) {
                            if (saving) return;
                            final velocity = details.primaryVelocity ?? 0;
                            if (velocity < -160 && !last) {
                              _next();
                            } else if (velocity > 160 && book.ordinal > 1) {
                              _previous();
                            }
                          },
                          child: Scrollbar(
                            controller: scroller,
                            child: SingleChildScrollView(
                                controller: scroller,
                                padding: EdgeInsets.fromLTRB(
                                    shelf.margin, 22, shelf.margin, 40),
                                child: Align(
                                    alignment: Alignment.topCenter,
                                    child: ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(maxWidth: 680),
                                        child: SelectableText(
                                            chapter.pages[book.page],
                                            style: TextStyle(
                                                color: fg,
                                                fontFamily: 'serif',
                                                fontSize: 19 * shelf.scale,
                                                height: shelf.leading,
                                                letterSpacing: .1))))),
                          ),
                        )),
                        Container(
                            decoration: BoxDecoration(
                                border: Border(
                                    top: BorderSide(
                                        color: fg.withValues(alpha: .09)))),
                            padding: const EdgeInsets.fromLTRB(10, 4, 10, 5),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(children: [
                                    IconButton(
                                        tooltip: 'Предыдущая страница',
                                        onPressed: saving || book.ordinal == 1
                                            ? null
                                            : _previous,
                                        icon: const Icon(
                                            Icons.chevron_left_rounded),
                                        color: fg),
                                    Expanded(
                                        child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                          if (book.totalPages > 1)
                                            SliderTheme(
                                                data: SliderTheme.of(context).copyWith(
                                                    trackHeight: 3,
                                                    thumbShape: const RoundSliderThumbShape(
                                                        enabledThumbRadius: 6),
                                                    overlayShape:
                                                        const RoundSliderOverlayShape(
                                                            overlayRadius: 12),
                                                    activeTrackColor: fg
                                                        .withValues(alpha: .65),
                                                    inactiveTrackColor: fg
                                                        .withValues(alpha: .12),
                                                    thumbColor: fg),
                                                child: Slider(
                                                    value:
                                                        (_scrub ?? book.ordinal.toDouble())
                                                            .clamp(
                                                                1,
                                                                book.totalPages
                                                                    .toDouble())
                                                            .toDouble(),
                                                    min: 1,
                                                    max: book.totalPages
                                                        .toDouble(),
                                                    divisions:
                                                        book.totalPages - 1,
                                                    onChanged: saving
                                                        ? null
                                                        : (value) =>
                                                            setState(() => _scrub = value),
                                                    onChangeEnd: (value) {
                                                      setState(
                                                          () => _scrub = null);
                                                      _seek(value.round());
                                                    },
                                                    semanticFormatterCallback: (value) => 'Страница ${value.round()}')),
                                          Text(
                                              'Страница ${(_scrub ?? book.ordinal.toDouble()).round()} из ${book.totalPages}',
                                              style: TextStyle(
                                                  color:
                                                      fg.withValues(alpha: .72),
                                                  fontSize: 12),
                                              textAlign: TextAlign.center),
                                        ])),
                                    IconButton(
                                        tooltip: last
                                            ? 'Завершить книгу'
                                            : 'Следующая страница',
                                        onPressed: saving ||
                                                (last &&
                                                    completed
                                                        .contains(book.chapter))
                                            ? null
                                            : _next,
                                        color: fg,
                                        icon: Icon(last
                                            ? Icons.check_rounded
                                            : Icons.chevron_right_rounded)),
                                  ]),
                                  if (last)
                                    Text('Конец книги',
                                        style: TextStyle(
                                            color: fg.withValues(alpha: .65),
                                            fontSize: 11)),
                                ])),
                      ]),
                    )),
              ));
        },
      );
}

(Color, Color) readerColors(int theme, ColorScheme scheme) => switch (theme) {
      1 => (const Color(0xff17191c), const Color(0xfff0f0f0)),
      2 => (const Color(0xfffff0d7), const Color(0xff392b1d)),
      3 => (const Color(0xfffafafa), const Color(0xff242424)),
      4 => (Colors.black, const Color(0xffeeeeee)),
      _ => (scheme.surface, scheme.onSurface)
    };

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

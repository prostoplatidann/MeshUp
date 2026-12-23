import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/models/frog_presence.dart';
import '../../../state/app_controller.dart';
import '../target.dart';
import '../../local_reader/reader.dart';
import 'actor.dart';
import 'board.dart';
import 'diary_signals.dart';
import 'events.dart';
import 'scene.dart';

FrogSurface _surface(FrogPlace place) => switch (place) {
      FrogPlace.calendar => FrogSurface.calendar,
      FrogPlace.reader => FrogSurface.reader,
      _ => FrogSurface.diary
    };

enum _Choice { pat, jump, rest, read, music, library, skin, hide, off }

/// A passive, clear patch inside an existing toolbar, never a second pet. The
/// shell owns the only rendered actor. Transparent space remains pass-through.
class FrogMomentLane extends StatefulWidget {
  const FrogMomentLane(
      {super.key,
      required this.ctrl,
      required this.place,
      this.calendarDate,
      this.calendarLoading = false,
      this.calendarError = false,
      this.chapterTick = 0});
  final AppController ctrl;
  final FrogPlace place;
  final DateTime? calendarDate;
  final bool calendarLoading, calendarError;
  final int chapterTick;
  @override
  State<FrogMomentLane> createState() => _PerchState();
}

class _PerchState extends State<FrogMomentLane> {
  late FrogDock site;
  FrogBoard? lastBoard;
  bool active = false, menuOpen = false;
  int revision = 0;
  bool get allowedNow {
    if (!mounted || !active) return false;
    final s = context.getInheritedWidgetOfExactType<FrogScope>();
    return ModalRoute.of(context)?.isCurrent != false &&
        context.getInheritedWidgetOfExactType<FrogArea>()?.visible != false &&
        s?.guide.busy == false &&
        s?.canSpeak?.call(_surface(widget.place)) == true;
  }

  FrogDock _newSite() =>
      FrogDock(widget.place, () => allowedNow, () => unawaited(_open()));
  @override
  void initState() {
    super.initState();
    site = _newSite();
  }

  @override
  void didUpdateWidget(FrogMomentLane old) {
    super.didUpdateWidget(old);
    if (old.place != widget.place) {
      lastBoard?.detach(site);
      site = _newSite();
      revision++;
    }
  }

  @override
  void dispose() {
    active = false;
    revision++;
    lastBoard?.detach(site);
    super.dispose();
  }

  Future<void> _open() async {
    final origin = site, board = lastBoard, ctrl = widget.ctrl;
    if (menuOpen || !allowedNow || board == null || !board.visible) return;
    menuOpen = true;
    _Choice? pick;
    ModalRoute<dynamic>? menuRoute;
    try {
      pick = await showModalBottomSheet<_Choice>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (sheet) {
            menuRoute = ModalRoute.of(sheet);
            final actions = <(_Choice, IconData, String)>[
              (_Choice.pat, Icons.favorite_border_rounded, 'Погладить'),
              (_Choice.jump, Icons.trending_up_rounded, 'Прыгнуть'),
              (_Choice.rest, Icons.weekend_outlined, 'Отдохнуть'),
              (_Choice.read, Icons.menu_book_outlined, 'Почитать на месте'),
              (_Choice.music, Icons.headphones_outlined, 'Надеть наушники'),
              if (widget.place != FrogPlace.reader)
                (
                  _Choice.library,
                  Icons.local_library_outlined,
                  'Открыть читалку'
                ),
              (
                _Choice.skin,
                Icons.texture_rounded,
                ctrl.settings.frogLife.pixel
                    ? 'Обычный облик'
                    : 'Пиксельный облик'
              ),
              (_Choice.hide, Icons.snooze_rounded, 'Скрыть на 10 минут'),
              (_Choice.off, Icons.visibility_off_outlined, 'Выключить лягушку')
            ];
            return SafeArea(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Лягушка МЭШапа',
                              style: Theme.of(sheet).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            for (final (id, icon, label) in actions)
                              ActionChip(
                                  avatar: Icon(icon, size: 18),
                                  label: Text(label),
                                  onPressed: () => Navigator.pop(sheet, id))
                          ]),
                          const SizedBox(height: 6),
                          Text('Наушники — только поза, без звука.',
                              style: Theme.of(sheet).textTheme.bodySmall),
                        ])));
          });
      await menuRoute?.completed;
      if (pick == null || !mounted || site != origin || lastBoard != board)
        return;
      // The menu itself is a private modal. Revalidate only after its pop, never
      // carry a manual action to another account, tab, or newly covering route.
      for (var i = 0;
          i < 3 && mounted && (board.dock != origin || !board.visible);
          i++) {
        WidgetsBinding.instance.scheduleFrame();
        await WidgetsBinding.instance.endOfFrame;
      }
      if (!mounted ||
          site != origin ||
          board.dock != origin ||
          !allowedNow ||
          !board.visible) return;
      switch (pick) {
        case _Choice.off:
          await ctrl.updateSettings(
              ctrl.settings.copyWith(frogPresence: FrogPresence.off));
        case _Choice.skin:
          await ctrl.updateSettings(ctrl.settings.copyWith(
              frogLife: ctrl.settings.frogLife
                  .copyWith(pixel: !ctrl.settings.frogLife.pixel)));
        case _Choice.hide:
          board.hideForTenMinutes();
        case _Choice.library:
          if (widget.place != FrogPlace.reader)
            await openLocalReader(context, ctrl);
        case _Choice.pat:
          board.manual(origin, FrogGesture.happy);
        case _Choice.jump:
          board.manual(origin, FrogGesture.hop);
        case _Choice.rest:
          board.manual(origin, FrogGesture.rest);
        case _Choice.read:
          board.manual(origin, FrogGesture.read);
        case _Choice.music:
          board.manual(origin, FrogGesture.music);
      }
    } finally {
      menuOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = FrogScope.maybeOf(context);
    final board = scope?.board, dir = scope?.director;
    if (lastBoard != board) {
      lastBoard?.detach(site);
      lastBoard = board;
    }
    final area =
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible ?? true;
    final mq = MediaQuery.of(context), surface = _surface(widget.place);
    final scaler = scope?.ambientScaler ?? mq.textScaler;
    final current = ModalRoute.isCurrentOf(context) != false;
    bool base() =>
        scope != null &&
        dir != null &&
        board != null &&
        area &&
        current &&
        scope.ambientSurface == surface &&
        mq.viewInsets.bottom == 0 &&
        mq.size.height >= 330 &&
        mq.size.width >= 290 &&
        scaler.scale(12) <= 28;
    if (!base()) {
      active = false;
      revision++;
      board?.detach(site);
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
        listenable: scope!.guide,
        builder: (context, _) {
          active = !scope.guide.busy && scope.canSpeak?.call(surface) == true;
          if (!active) {
            revision++;
            board!.detach(site);
            return const SizedBox.shrink();
          }
          final prefs = scope.lifeOptions;
          final obs = prefs.quiet
              ? null
              : widget.place == FrogPlace.reader
                  ? FrogObservation.reader(widget.chapterTick > 0
                      ? FrogCue.chapterCompleted
                      : FrogCue.readerOpened)
                  : readFrogObservation(widget.ctrl, widget.place,
                      calendarDate: widget.calendarDate,
                      calendarLoading: widget.calendarLoading,
                      calendarError: widget.calendarError);
          return LayoutBuilder(builder: (context, box) {
            final h =
                math.min(50.0, box.maxHeight.isFinite ? box.maxHeight : 50.0);
            final wanted = mq.size.width < 350
                ? 58.0
                : mq.size.width < 410
                    ? 72.0
                    : 96.0;
            final width =
                math.min(wanted, box.maxWidth.isFinite ? box.maxWidth : wanted);
            if (h < 34 || width < 48) {
              active = false;
              revision++;
              board!.detach(site);
              return const SizedBox.shrink();
            }
            final id = ++revision, sz = Size(width, h);
            final changed = site.size != sz;
            site.size = sz;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && id == revision && allowedNow) {
                board!.engage(site, dir!, obs, prefs, mq.accessibleNavigation,
                    pulse: widget.place == FrogPlace.reader
                        ? widget.chapterTick
                        : 0);
                if (changed) board.geometryChanged();
              }
            });
            return CompositedTransformTarget(
                link: site.link,
                child: SizedBox(
                    key: ValueKey('frog.perch.${widget.place.name}'),
                    width: width,
                    height: h));
          });
        });
  }
}

/// Singular shell painter. The follower's parent covers the screen but has no
/// gesture recognizer; only the actor's small visible body is a hit target.
class FrogStage extends StatelessWidget {
  const FrogStage({super.key, required this.board});
  final FrogBoard board;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: board,
      builder: (ctx, _) {
        final d = board.dock;
        if (d == null || !board.visible) return const SizedBox.shrink();
        return Stack(fit: StackFit.expand, children: [
          Positioned(
              left: 0,
              top: 0,
              child: CompositedTransformFollower(
                  link: d.link,
                  showWhenUnlinked: false,
                  child: SizedBox.fromSize(
                      size: d.size,
                      child: FrogActor(
                          key: ObjectKey(d),
                          gesture: board.gesture,
                          pixel: board.options.pixel,
                          reduceMotion: board.options.reduceMotion ||
                              MediaQuery.disableAnimationsOf(ctx) ||
                              MediaQuery.accessibleNavigationOf(ctx),
                          performance: board.performance,
                          onTap: d.openMenu)))),
        ]);
      });
}

class FrogCaption extends StatelessWidget {
  const FrogCaption({super.key, required this.place});
  final FrogPlace place;
  @override
  Widget build(BuildContext context) {
    final sc = FrogScope.maybeOf(context), board = sc?.board;
    if (board == null ||
        sc?.ambientSurface != _surface(place) ||
        ModalRoute.isCurrentOf(context) == false ||
        context.dependOnInheritedWidgetOfExactType<FrogArea>()?.visible ==
            false) return const SizedBox.shrink();
    return ListenableBuilder(
        listenable: board,
        builder: (context, _) {
          final line = board.line;
          if (line == null ||
              !board.visible ||
              board.dock?.place != place ||
              !board.options.speech) return const SizedBox.shrink();
          return FrogScene(
              line: line,
              close: board.hideForTenMinutes,
              capability: board.invitation,
              invoke: board.invokeInvitation);
        });
  }
}

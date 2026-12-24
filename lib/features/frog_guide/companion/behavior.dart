import 'dart:async';
import 'dart:math';

import 'events.dart';

/// Implementations must be side-effect free and must not read the diary.
abstract interface class FrogBehavior {
  FutureOr<List<FrogLine>> propose(FrogEvent event);
}

/// An optional, separately enabled feature. No capabilities ship in beta.3.
/// Its owner handles any future consent; only a deliberate button tap invokes it.
class FrogCapability {
  const FrogCapability(this.label, this.activate);
  final String label;
  final void Function() activate;
}

class FrogTiming {
  const FrogTiming();
  Duration get dwell => const Duration(milliseconds: 2200);
  Duration get slowDwell => const Duration(milliseconds: 3500);
  Duration get visible => const Duration(seconds: 9);
  Duration get providerTimeout => const Duration(milliseconds: 900);
  Duration get gap => const Duration(seconds: 90);
  Duration get sameCue => const Duration(minutes: 12);
  Duration get gradeGap => const Duration(minutes: 4);
  Duration get window => const Duration(minutes: 10);
  Duration get dismissal => const Duration(minutes: 10);
  int get limit => 2;
}

/// Ephemeral arbitration for ONE account/demo host. No stream subscriptions,
/// polling, storage, platform APIs, logging or timers live here.
class FrogDirector {
  FrogDirector({
    required List<FrogBehavior> modules,
    Map<String, FrogCapability> capabilities = const {},
    this.timing = const FrogTiming(),
    this.readHush,
    this.writeHush,
    Duration Function()? now,
    Random? random,
  })  : _modules = List.unmodifiable(modules),
        _capabilities = Map.unmodifiable(capabilities),
        _now = now ?? _monotonic(),
        _random = random ?? Random();
  final List<FrogBehavior> _modules;
  final Map<String, FrogCapability> _capabilities;
  final FrogTiming timing;
  final Future<Duration> Function()? readHush;
  final Future<void> Function(Duration)? writeHush;
  Future<void>? _restored;
  Future<void> _restore() async {
    try {
      final left = await readHush!.call().timeout(timing.providerTimeout);
      if (left > Duration.zero && left <= timing.dismissal) {
        final until = _now() + left;
        if (_hushedUntil == null || until > _hushedUntil!) _hushedUntil = until;
      }
    } catch (_) {
      /* Optional preference; do not obstruct the diary. */
    }
  }

  final Duration Function() _now;
  final Random _random;
  final _shown = <Duration>[];
  final _uiShown = <Duration>[];
  final _tabShown = <Duration>[];
  final _interrupts = <void Function()>{};
  void watch(void Function() stop) => _interrupts.add(stop);
  void unwatch(void Function() stop) => _interrupts.remove(stop);

  /// Cancel dwell/expiry immediately on lock, background, guide or navigation,
  /// even if Flutter will not paint a new frame while the app is suspended.
  void interrupt() {
    for (final stop in _interrupts.toList()) {
      stop();
    }
  }

  final _lastCue = <FrogCue, Duration>{};
  final _cursor = <FrogCue, int>{};
  Duration? _hushedUntil, _lastGrade;
  static Duration Function() _monotonic() {
    final s = Stopwatch()..start();
    return () => s.elapsed;
  }

  /// Explicit hush also governs the idle mascot, not just speech.
  Future<Duration> remainingHush() async {
    if (readHush != null) await (_restored ??= _restore());
    final left = (_hushedUntil ?? Duration.zero) - _now();
    return left > Duration.zero ? left : Duration.zero;
  }

  bool eligible(FrogCue cue) {
    final at = _now(), last = _lastCue[cue];
    _shown.removeWhere((s) => at - s >= timing.window);
    _uiShown.removeWhere((s) => at - s >= timing.window);
    _tabShown.removeWhere((s) => at - s >= timing.window);
    if (cue == FrogCue.tabOpened) {
      return (_hushedUntil == null || at >= _hushedUntil!) &&
          _tabShown.length < 2 &&
          (last == null || at - last >= const Duration(minutes: 2));
    }
    if (cue.isUiReaction) {
      return (_hushedUntil == null || at >= _hushedUntil!) &&
          _uiShown.length < 5 &&
          (_uiShown.isEmpty ||
              at - _uiShown.last >= const Duration(seconds: 16)) &&
          (last == null || at - last >= const Duration(seconds: 40));
    }
    return (_hushedUntil == null || at >= _hushedUntil!) &&
        _shown.length < timing.limit &&
        (_shown.isEmpty || at - _shown.last >= timing.gap) &&
        (last == null || at - last >= timing.sameCue) &&
        (!cue.isGradeReaction ||
            _lastGrade == null ||
            at - _lastGrade! >= timing.gradeGap);
  }

  /// Re-check the screen, lifecycle, guide and cooldown after EVERY async reply.
  /// A late result cannot spend the budget, run an action or appear elsewhere.
  Future<FrogLine?> choose(FrogEvent event, bool Function() current) async {
    if (!current() || !eligible(event.cue)) return null;
    if (readHush != null) {
      await (_restored ??= _restore());
      if (!current() || !eligible(event.cue)) return null;
    }
    for (final rule in _modules) {
      List<FrogLine> lines;
      try {
        lines = await Future.sync(() => rule.propose(event))
            .timeout(timing.providerTimeout);
      } catch (_) {
        if (!current()) return null;
        continue; // An optional feature must never break the diary.
      }
      if (!current() || !eligible(event.cue)) return null;
      if (lines.isEmpty) continue;
      final i =
          (_cursor[event.cue] ?? _random.nextInt(lines.length)) % lines.length;
      _cursor[event.cue] = (i + 1) % lines.length;
      final at = _now();
      if (event.cue == FrogCue.tabOpened) {
        _tabShown.add(at);
      } else if (event.cue.isUiReaction) {
        _uiShown.add(at);
      } else {
        _shown.add(at);
      }
      _lastCue[event.cue] = at;
      if (event.cue.isGradeReaction && !event.cue.isUiReaction) _lastGrade = at;
      return lines[i];
    }
    return null;
  }

  void hush() {
    _hushedUntil = _now() + timing.dismissal;
    final persist = writeHush;
    if (persist != null) {
      unawaited(
        Future.sync(() => persist(timing.dismissal)).catchError((Object _) {}),
      );
    }
  }

  FrogCapability? invitation(FrogLine line) => _capabilities[line.invite];
}

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show LayerLink;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show Size;
import '../../../core/models/frog_presence.dart';
import 'ambient_policy.dart';
import 'behavior.dart';
import 'diary_signals.dart';
import 'events.dart';
import 'media_presence.dart';

/// The one clear part of the current header, not a diary record or label.
class FrogDock {
  FrogDock(this.place, this.usable, this.openSettings);
  final FrogPlace place;
  final bool Function() usable;
  final void Function() openSettings;
  final link = LayerLink();
  Size size = Size.zero;
}

/// Owns the sole foreground encounter for one authenticated (or demo) host.
/// Revocation > entrusted short reaction > silent independent life. No backlog.
class FrogBoard extends ChangeNotifier {
  FrogBoard(
      {FrogAmbientPolicy? ambient,
      Future<bool?> Function()? mediaProbe,
      Duration Function()? now})
      : _ambient = ambient ?? FrogAmbientPolicy(),
        _probe = mediaProbe ?? readFrogMediaActive,
        _now = now ?? _monotonic();
  static Duration Function() _monotonic() {
    final sw = Stopwatch()..start();
    return () => sw.elapsed;
  }

  final FrogAmbientPolicy _ambient;
  final Future<bool?> Function() _probe;
  final Duration Function() _now;
  final _tracker = FrogEventTracker();
  FrogDock? dock;
  FrogDirector? _director;
  FrogObservation? _last;
  int _lastPulse = 0;
  FrogLifeOptions options = const FrogLifeOptions();
  bool accessible = false, hushed = true, _disposed = false, _deferred = false;
  bool _landscape = false, _away = false, _media = false, _occupied = false;
  bool _departFinished = false, _explicitHush = false;
  bool get acceptsObservations => !_explicitHush && !_disposed;
  int _epoch = 0, _ticket = 0, _sampleToken = 0, performance = 0, _hellos = 0;
  Duration? _lastSample, _lastHello, _retainUntil;
  FrogDirector? _retainDirector;
  Timer? _dwell, _expire, _unhush, _returnIdle, _life, _mediaTimer;
  FrogLine? line;
  FrogGesture gesture = FrogGesture.idle;
  FrogEvent? _candidate;
  FrogCue? _showing;
  bool get _eligible => !_disposed && !hushed && dock?.usable() == true;
  bool get visible => _eligible && !_away;
  FrogCapability? get invitation =>
      line == null ? null : _director?.invitation(line!);

  void _notify() {
    if (_disposed) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_deferred) return;
      _deferred = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _deferred = false;
        if (!_disposed) notifyListeners();
      });
      SchedulerBinding.instance.ensureVisualUpdate();
    } else {
      notifyListeners();
    }
  }

  void _clearReaction() {
    _ticket++;
    _dwell?.cancel();
    _expire?.cancel();
    _returnIdle?.cancel();
    _dwell = null;
    _expire = null;
    _returnIdle = null;
    _occupied = false;
    _showing = null;
    line = null;
  }

  void _stopLife({bool holdRhythm = false}) {
    _life?.cancel();
    _life = null;
    _mediaTimer?.cancel();
    _mediaTimer = null;
    _sampleToken++;
    _media = false;
    _away = false;
    _departFinished = false;
    if (holdRhythm) {
      _ambient.forgetEnvironment();
    } else {
      _ambient.pause();
      _retainUntil = null;
      _retainDirector = null;
    }
  }

  /// Immediate even while the frame clock is stopped. No music timer remains.
  void interrupt() => _end();
  void _end({bool holdRhythm = false}) {
    _epoch++;
    _clearReaction();
    _stopLife(holdRhythm: holdRhythm);
    _tracker.reset();
    _unhush?.cancel();
    _unhush = null;
    _candidate = null;
    _last = null;
    _explicitHush = false;
    dock = null;
    hushed = true;
    gesture = FrogGesture.idle;
    _director?.unwatch(interrupt);
    _director = null;
    _notify();
  }

  void geometryChanged() => _notify();
  void detach(FrogDock d) {
    if (!identical(dock, d)) return;
    final keep = !hushed && !options.quiet;
    if (keep) {
      _retainUntil = _now() + const Duration(milliseconds: 500);
      _retainDirector = _director;
    }
    _end(holdRhythm: keep);
  }

  void engage(FrogDock d, FrogDirector director, FrogObservation? obs,
      FrogLifeOptions mode, bool readingA11y,
      {int pulse = 0, bool landscape = false}) {
    if (_disposed || !d.usable()) return;
    final changed = !identical(dock, d) || _director != director;
    if (changed) {
      final keep = !mode.quiet &&
          ((dock != null && !hushed && identical(_director, director)) ||
              (identical(_retainDirector, director) &&
                  _retainUntil != null &&
                  _now() <= _retainUntil!));
      _end(holdRhythm: keep);
      _retainUntil = null;
      _retainDirector = null;
      dock = d;
      _director = director;
      director.watch(interrupt);
    }
    final was = options,
        wasAccessible = accessible,
        rotated = _landscape != landscape;
    options = mode;
    accessible = readingA11y;
    _landscape = landscape;
    if (changed) _restore(d, director, _epoch);
    if (was.quiet != mode.quiet) {
      _clearReaction();
      _stopLife();
      _tracker.reset();
      _candidate = null;
      _last = null;
      gesture = FrogGesture.idle;
      performance++;
      _notify();
    } else if (was.gradeReactions != mode.gradeReactions) {
      _tracker.reset();
      _last = null;
      _candidate = null;
      if (_showing?.isGradeReaction == true || d.place == FrogPlace.grades) {
        _clearReaction();
        gesture = FrogGesture.idle;
        performance++;
        _notify();
      }
    }
    if (was.mediaReactions != mode.mediaReactions) {
      _sampleToken++;
      _mediaTimer?.cancel();
      _mediaTimer = null;
      _media = false;
    }
    if (accessible != wasAccessible && line != null) {
      if (accessible && mode.speech) {
        _expire?.cancel();
      } else {
        _armExpiry(_ticket);
      }
    }
    // A withdrawn speech preference must never leave the actor waiting forever
    // on a caption that is no longer visible to assistive technology.
    if (was.speech != mode.speech && line != null) {
      _expire?.cancel();
      _armExpiry(_ticket);
    }
    if (was != mode) _notify();
    if (rotated && _occupied) _ambient.forgetEnvironment();
    if (changed || was != mode || rotated) {
      _considerLife();
      _startMedia();
    }
    final freshPulse = pulse != _lastPulse;
    _lastPulse = pulse;
    if (!changed && obs == _last && was == mode && !freshPulse) return;
    _last = obs;
    if (obs == null || mode.quiet || _explicitHush) return;
    final e = _tracker.observe(obs);
    final oldCandidate = _candidate;
    _candidate = e;
    if (!e.cue.isActualReaction ||
        (e.cue.isGradeReaction && !options.gradeReactions)) {
      // A one-frame loading/error that has already cleared must not be announced.
      if (oldCandidate != e && _dwell != null) {
        _ticket++;
        _dwell?.cancel();
        _dwell = null;
      }
      return;
    }
    if (e != oldCandidate ||
        (freshPulse && e.cue == FrogCue.chapterCompleted)) {
      if (!hushed && !_occupied) _schedule(e);
    }
  }

  Future<void> _restore(FrogDock d, FrogDirector director, int epoch) async {
    final left = await director.remainingHush();
    bool live() => !_disposed && _epoch == epoch && dock == d && d.usable();
    if (!live()) return;
    void ready() {
      if (!live()) return;
      if (_explicitHush) {
        _candidate = null;
        _last = null;
        _tracker.reset();
        _explicitHush = false;
      }
      hushed = false;
      performance++;
      _notify();
      _considerLife();
      _startMedia();
      final e = _candidate;
      if (left == Duration.zero &&
          e != null &&
          e.cue.isActualReaction &&
          !options.quiet &&
          (!e.cue.isGradeReaction || options.gradeReactions)) _schedule(e);
    }

    if (left > Duration.zero) {
      _explicitHush = true;
      _candidate = null;
      _last = null;
      _tracker.reset();
      hushed = true;
      _unhush = Timer(left, ready);
    } else {
      ready();
    }
  }

  // At most one coarse OS-boolean probe in a 15 s window, only after opt-in,
  // while a visible, approved header owns foreground. Never listens to audio.
  static const _samplePeriod = Duration(seconds: 15);
  void _startMedia() {
    if (!_eligible ||
        _away ||
        options.quiet ||
        !options.mediaReactions ||
        _occupied ||
        _mediaTimer != null) return;
    final now = _now();
    final last = _lastSample;
    final gap = last == null ? Duration.zero : _samplePeriod - (now - last);
    final id = _sampleToken, epoch = _epoch;
    _mediaTimer =
        Timer(gap > Duration.zero ? gap : const Duration(milliseconds: 500),
            () async {
      bool live() =>
          !_disposed &&
          id == _sampleToken &&
          epoch == _epoch &&
          _eligible &&
          !_occupied &&
          !_away &&
          options.mediaReactions &&
          !options.quiet;
      if (!live()) {
        if (id == _sampleToken) _mediaTimer = null;
        return;
      }
      _lastSample = _now();
      bool? on;
      try {
        on = await _probe().timeout(const Duration(milliseconds: 1000));
      } catch (_) {
        on = null;
      }
      if (id != _sampleToken || epoch != _epoch) return;
      _mediaTimer = null;
      if (!live()) return;
      _media = on == true;
      _considerLife();
      _startMedia();
    });
  }

  void _considerLife() {
    _life?.cancel();
    _life = null;
    if (!_eligible || options.quiet || _occupied) return;
    final d = _ambient.update(
        place: dock!.place,
        mediaActive: _media,
        mediaReactions: options.mediaReactions,
        landscape: _landscape,
        lively: options.lively);
    final departing = d.presence == FrogAmbientPresence.departing;
    if (!departing) _departFinished = false;
    final away = !d.visible || (departing && _departFinished);
    if (away != _away || gesture != d.gesture) {
      if (away && !_away) {
        _sampleToken++;
        _mediaTimer?.cancel();
        _mediaTimer = null;
        _media = false;
      }
      _away = away;
      gesture = d.gesture;
      performance++;
      _notify();
    }
    final epoch = _epoch;
    _life = Timer(d.nextCheck, () {
      if (epoch == _epoch && _eligible) {
        _considerLife();
        _startMedia();
      }
    });
    if (!_away) _startMedia();
  }

  /// Exact serial protects against a late painter callback from a prior dock.
  void completed(FrogDock d, int serial) {
    if (!visible || d != dock || serial != performance || _occupied) return;
    if (gesture == FrogGesture.depart) {
      _departFinished = true;
      _away = true;
      _sampleToken++;
      _mediaTimer?.cancel();
      _mediaTimer = null;
      _media = false;
      _notify();
    }
  }

  /// A safe, explicit UI edge, never a subject, value, route string or title.
  void interaction(FrogPlace place, FrogCue cue) {
    if (!visible ||
        dock?.place != place ||
        options.quiet ||
        _occupied ||
        (cue != FrogCue.calculatorOpened && cue != FrogCue.lessonOpened))
      return;
    final e = (place: place, cue: cue);
    _schedule(e, ui: true);
  }

  void _schedule(FrogEvent e, {bool ui = false}) {
    final dir = _director;
    if (!visible ||
        gesture == FrogGesture.depart ||
        gesture == FrogGesture.arrive ||
        options.quiet ||
        dir == null ||
        _occupied ||
        !dir.eligible(e.cue) ||
        (e.cue.isGradeReaction && !options.gradeReactions)) return;
    _dwell?.cancel();
    final id = ++_ticket;
    bool live() =>
        visible &&
        id == _ticket &&
        (ui || e == _candidate) &&
        !_occupied &&
        !options.quiet &&
        (!e.cue.isGradeReaction || options.gradeReactions);
    final delay = e.cue == FrogCue.waiting || e.cue == FrogCue.unavailable
        ? dir.timing.slowDwell
        : dir.timing.dwell;
    _dwell = Timer(delay, () async {
      _dwell = null;
      if (!live()) return;
      final next = await dir.choose(e, live);
      if (!live() || next == null) return;
      _life?.cancel();
      _life = null;
      _occupied = true;
      _showing = e.cue;
      line = next;
      gesture = next.gesture;
      performance++;
      _notify();
      _armExpiry(id);
      if (const {
        FrogGesture.happy,
        FrogGesture.sad,
        FrogGesture.surprised,
        FrogGesture.happyHop
      }.contains(gesture)) {
        _returnIdle = Timer(
            Duration(
                milliseconds: gesture == FrogGesture.happyHop ? 1850 : 1100),
            () {
          if (id == _ticket && visible) {
            gesture = FrogGesture.idle;
            performance++;
            _notify();
          }
        });
      }
    });
  }

  void _armExpiry(int id) {
    if ((accessible && options.speech) || _director == null) return;
    _expire?.cancel();
    _expire = Timer(_director!.timing.visible, () {
      if (!_disposed && id == _ticket) _resume();
    });
  }

  void _resume() {
    _clearReaction();
    gesture = FrogGesture.idle;
    performance++;
    _notify();
    _considerLife();
    _startMedia();
  }

  /// A greeting, not a command menu. Quiet users can still initiate one.
  void greet(FrogDock d) {
    if (!visible || dock != d || gesture == FrogGesture.depart) return;
    final now = _now(), last = _lastHello;
    if (last != null && now - last < const Duration(seconds: 8)) return;
    _lastHello = now;
    _clearReaction();
    _life?.cancel();
    _life = null;
    _occupied = true;
    gesture = const [
      FrogGesture.salute,
      FrogGesture.peek,
      FrogGesture.happy
    ][_hellos++ % 3];
    performance++;
    _notify();
    final id = _ticket;
    _expire = Timer(const Duration(milliseconds: 1100), () {
      if (id == _ticket && visible) _resume();
    });
  }

  void hideForTenMinutes() {
    final d = dock, dir = _director;
    if (!visible || dir == null || d == null) return;
    dir.hush();
    _clearReaction();
    _stopLife();
    hushed = true;
    gesture = FrogGesture.idle;
    _tracker.reset();
    _last = null;
    _candidate = null;
    _notify();
    _unhush?.cancel();
    _restore(d, dir, _epoch);
  }

  void invokeInvitation() {
    final c = invitation;
    if (!visible || c == null) return;
    _resume();
    try {
      c.activate();
    } catch (_) {/* The diary remains usable. */}
  }

  @override
  void dispose() {
    _disposed = true;
    interrupt();
    super.dispose();
  }
}

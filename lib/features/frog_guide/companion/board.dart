import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show LayerLink;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' show Size;
import '../../../core/models/frog_presence.dart';
import 'behavior.dart';
import 'diary_signals.dart';
import 'events.dart';

/// One safe, pre-allocated patch of *header*, never a diary record or label.
class FrogDock {
  FrogDock(this.place, this.usable, this.openMenu);
  final FrogPlace place;
  final bool Function() usable;
  final void Function() openMenu;
  final link = LayerLink();
  Size size = Size.zero;
}

/// One session-owned ensemble. Hide > deliberate choice > fresh cue > idle.
/// No queue, background polling, references to AppController or global state.
class FrogBoard extends ChangeNotifier {
  final _tracker = FrogEventTracker();
  FrogDock? dock;
  FrogDirector? _director;
  FrogObservation? _last;
  int _lastPulse = 0;
  FrogLifeOptions options = const FrogLifeOptions();
  bool accessible = false, hushed = true, _disposed = false, _deferred = false;
  bool _manual = false;
  int _epoch = 0, _ticket = 0, performance = 0;
  Timer? _dwell, _expire, _unhush, _returnIdle;
  FrogLine? line;
  FrogGesture gesture = FrogGesture.idle;
  FrogEvent? _candidate;
  bool get visible => !_disposed && !hushed && dock?.usable() == true;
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

  /// Synchronous revocation, including during a frozen frame.
  void interrupt() {
    _epoch++;
    _ticket++;
    _dwell?.cancel();
    _expire?.cancel();
    _unhush?.cancel();
    _returnIdle?.cancel();
    _tracker.reset();
    _candidate = null;
    _last = null;
    _manual = false;
    dock = null;
    line = null;
    hushed = true;
    gesture = FrogGesture.idle;
    _director?.unwatch(interrupt);
    _director = null;
    _notify();
  }

  void geometryChanged() => _notify();
  void detach(FrogDock d) {
    if (identical(dock, d)) interrupt();
  }

  void engage(FrogDock d, FrogDirector director, FrogObservation? obs,
      FrogLifeOptions mode, bool readingA11y,
      {int pulse = 0}) {
    if (_disposed || !d.usable()) return;
    final changed = !identical(dock, d) || _director != director;
    if (changed) {
      interrupt();
      dock = d;
      _director = director;
      director.watch(interrupt);
      options = mode;
      accessible = readingA11y;
      _restore(d, director, _epoch);
    }
    final prefsChanged = options != mode,
        a11yChanged = accessible != readingA11y;
    options = mode;
    accessible = readingA11y;
    if (prefsChanged) {
      if (mode.quiet) {
        _ticket++;
        _dwell?.cancel();
        _expire?.cancel();
        _returnIdle?.cancel();
        line = null;
        _candidate = null;
        _manual = false;
        gesture = FrogGesture.idle;
        _tracker.reset();
        _last = null;
      }
      _notify();
    }
    if (a11yChanged) {
      if (accessible) {
        _expire?.cancel();
      } else if (line != null) {
        _armExpiry(_ticket);
      }
    }
    final freshPulse = pulse != _lastPulse;
    _lastPulse = pulse;
    if (!changed && _last == obs && !prefsChanged && !freshPulse) return;
    _last = obs;
    if (obs != null && !mode.quiet) {
      final e = _tracker.observe(obs);
      if ((e != _candidate ||
              (freshPulse &&
                  e.cue == FrogCue.chapterCompleted &&
                  director.eligible(e.cue))) &&
          !_manual) {
        _candidate = e;
        if (!hushed) _schedule(e);
      }
    }
  }

  Future<void> _restore(FrogDock d, FrogDirector director, int epoch) async {
    final left = await director.remainingHush();
    bool live() => !_disposed && _epoch == epoch && dock == d && d.usable();
    if (!live()) return;
    void ready() {
      if (!live()) return;
      hushed = false;
      performance++;
      _notify();
      final e = _candidate;
      if (e != null && !options.quiet && !_manual) _schedule(e);
    }

    if (left > Duration.zero) {
      hushed = true;
      _unhush = Timer(left, ready);
    } else {
      ready();
    }
  }

  void _schedule(FrogEvent e) {
    _dwell?.cancel();
    _expire?.cancel();
    _returnIdle?.cancel();
    line = null;
    gesture = FrogGesture.idle;
    final id = ++_ticket, dir = _director;
    _notify();
    if (dir == null || !dir.eligible(e.cue)) return;
    bool live() =>
        visible &&
        id == _ticket &&
        e == _candidate &&
        !_manual &&
        !options.quiet;
    final delay = e.cue == FrogCue.waiting || e.cue == FrogCue.unavailable
        ? dir.timing.slowDwell
        : dir.timing.dwell;
    _dwell = Timer(delay, () async {
      if (!live()) return;
      final next = await dir.choose(e, live);
      if (!live() || next == null) return;
      line = next;
      gesture = next.gesture;
      performance++;
      _notify();
      _armExpiry(id);
      _settleEmotion(id);
    });
  }

  void _settleEmotion(int id) {
    if (!const {
      FrogGesture.happy,
      FrogGesture.sad,
      FrogGesture.surprised,
      FrogGesture.happyHop
    }.contains(gesture)) return;
    _returnIdle = Timer(
        Duration(milliseconds: gesture == FrogGesture.happyHop ? 1850 : 1100),
        () {
      if (!_disposed && id == _ticket && visible) {
        gesture = FrogGesture.idle;
        performance++;
        _notify();
      }
    });
  }

  void _armExpiry(int id) {
    _expire?.cancel();
    if (accessible || _director == null) return;
    _expire = Timer(_director!.timing.visible, () {
      if (!_disposed && id == _ticket) {
        line = null;
        _manual = false;
        gesture = FrogGesture.idle;
        performance++;
        _notify();
      }
    });
  }

  void manual(FrogDock d, FrogGesture pose) {
    if (!visible || dock != d) return;
    _dwell?.cancel();
    _expire?.cancel();
    _returnIdle?.cancel();
    _manual = true;
    line = null;
    final id = ++_ticket;
    gesture = pose;
    performance++;
    _notify();
    // Bound a manually requested activity too; never play music or start work.
    final duration = switch (pose) {
      FrogGesture.happy => const Duration(milliseconds: 1100),
      FrogGesture.hop => const Duration(milliseconds: 900),
      _ => const Duration(seconds: 10)
    };
    _expire = Timer(duration, () {
      if (!_disposed && id == _ticket && dock == d) {
        _manual = false;
        gesture = FrogGesture.idle;
        performance++;
        _notify();
      }
    });
  }

  void hideForTenMinutes() {
    final d = dock, dir = _director;
    if (!visible || dir == null || d == null) return;
    dir.hush();
    _ticket++;
    _dwell?.cancel();
    _expire?.cancel();
    _returnIdle?.cancel();
    _unhush?.cancel();
    line = null;
    _manual = false;
    hushed = true;
    gesture = FrogGesture.idle;
    _tracker.reset();
    _last = null;
    _candidate = null;
    _notify();
    final e = _epoch;
    _unhush = Timer(dir.timing.dismissal, () {
      if (!_disposed && _epoch == e && dock == d && d.usable()) {
        hushed = false;
        performance++;
        _notify();
      }
    });
  }

  void invokeInvitation() {
    final c = invitation;
    if (!visible || c == null) return;
    _expire?.cancel();
    _returnIdle?.cancel();
    line = null;
    gesture = FrogGesture.idle;
    performance++;
    _notify();
    try {
      c.activate();
    } catch (_) {/* Optional feature; keep diary usable. */}
  }

  @override
  void dispose() {
    _disposed = true;
    interrupt();
    super.dispose();
  }
}

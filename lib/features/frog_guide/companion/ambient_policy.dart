import 'dart:math';

import 'events.dart';

enum FrogAmbientPresence { present, departing, away, returning }

/// Closed, read-only presentation decision; no arbitrary UI or account data.
class FrogAmbientDecision {
  const FrogAmbientDecision(this.presence, this.gesture, this.nextCheck);
  final FrogAmbientPresence presence;
  final FrogGesture gesture;

  /// Earliest useful next decision. The owner uses at most one cancellable
  /// timer and rechecks the full lifecycle/dock/hush conditions before it runs.
  final Duration nextCheck;
  bool get visible => presence != FrogAmbientPresence.away;
}

/// Pure, bounded state for autonomous *silent* activity. This owns no timers,
/// subscriptions, Flutter widgets, preferences, files, identity or media APIs.
/// An update never queues multiple transitions after a late wake-up.
class FrogAmbientPolicy {
  FrogAmbientPolicy({Duration Function()? now, Random? random})
      : _now = now ?? _monotonic(),
        _random = random ?? Random();

  final Duration Function() _now;
  final Random _random;
  static const _turnDebounce = Duration(milliseconds: 600);
  static const _ephemeralExpiry = Duration(seconds: 3);
  static const _expressiveGap = Duration(seconds: 90);
  static const _sameSpecial = Duration(minutes: 3);
  static const _turnPose = Duration(milliseconds: 1400);
  static const _transit = Duration(milliseconds: 900);
  FrogAmbientPresence _presence = FrogAmbientPresence.present;
  FrogGesture _gesture = FrogGesture.idle;
  Duration? _lastAt, _deadline, _leaveAt, _quietBeforeSpecial;
  bool? _landscape, _stableLandscape;
  Duration? _pendingTurn;
  Duration? _lastTurn, _lastExpressive;
  bool _special = false;

  static Duration Function() _monotonic() {
    final s = Stopwatch()..start();
    return () => s.elapsed;
  }

  Duration _seconds(int minimum, int extra) =>
      Duration(seconds: minimum + _random.nextInt(extra + 1));

  /// No off-screen progression. Ordinary safe tab changes should instead call
  /// update, preserving the quiet activity and remaining time. Cooldowns
  /// survive a pause, so a series of route changes cannot manufacture gestures.
  void pause() {
    _presence = FrogAmbientPresence.present;
    _gesture = FrogGesture.idle;
    _lastAt = _deadline = _leaveAt = _quietBeforeSpecial = null;
    _landscape = _stableLandscape = null;
    _pendingTurn = null;
    _special = false;
  }

  /// Forget only environmental observations when moving immediately between
  /// safe foreground perches in the same host. Quiet rhythm is preserved, but
  /// a media/rotation pose is not carried to the new screen. The first
  /// orientation measurement there is a new baseline. Real revocations must
  /// use pause() instead.
  void forgetEnvironment() {
    _landscape = _stableLandscape = null;
    _pendingTurn = null;
    if (_special ||
        _gesture == FrogGesture.music ||
        _gesture == FrogGesture.read) {
      _special = false;
      _gesture = FrogGesture.idle;
      _deadline = _quietBeforeSpecial ?? _deadline;
    }
    _quietBeforeSpecial = null;
  }

  bool _cooled(Duration at, Duration? last, Duration gap) =>
      last == null || at - last >= gap;

  bool _canExpress(Duration at) =>
      _presence == FrogAmbientPresence.present &&
      !_special &&
      _cooled(at, _lastExpressive, _expressiveGap);

  void _start(Duration at, bool landscape, bool lively) {
    _presence = FrogAmbientPresence.present;
    _gesture = FrogGesture.idle;
    _deadline = at + (lively ? _seconds(8, 10) : _seconds(90, 60));
    _leaveAt = at + _seconds(240, 120);
    _landscape =
        _stableLandscape = landscape; // first measurement is never a rotation
    _special = false;
    _quietBeforeSpecial = null;
  }

  void _quietActivity(Duration at, bool reading, bool lively) {
    final poses = <FrogGesture>[
      FrogGesture.idle,
      FrogGesture.rest,
      if (lively) FrogGesture.hop,
      if (reading) FrogGesture.read,
    ]..removeWhere((g) => g == _gesture);
    _gesture = lively && _gesture != FrogGesture.hop
        ? FrogGesture.hop
        : poses[_random.nextInt(poses.length)];
    _deadline = at +
        (lively
            ? (_gesture == FrogGesture.hop ? _seconds(2, 3) : _seconds(6, 7))
            : _seconds(150, 90));
    _special = false;
    _quietBeforeSpecial = null;
  }

  /// Explicit UI action wakes the pet; sensor state is recomputed by update.
  void wake() {
    _presence = FrogAmbientPresence.present;
    _gesture = FrogGesture.idle;
    _deadline = null;
    _pendingTurn = null;
    _special = false;
    _quietBeforeSpecial = null;
  }

  void _playSpecial(Duration at, FrogGesture gesture, Duration duration) {
    _gesture = gesture;
    _special = true;
    _quietBeforeSpecial = _deadline;
    _deadline = at + duration;
    _lastExpressive = at;
    // At most one event wins; an older pending event is not played later.
    _pendingTurn = null;
  }

  FrogAmbientDecision update({
    required FrogPlace place,
    bool mediaActive = false,
    bool mediaReactions = false,
    bool landscape = false,
    bool lively = true,
    bool reading = false,
  }) {
    final at = _now(), previousAt = _lastAt;
    if (previousAt != null && at < previousAt) {
      // A test clock or platform clock reset cannot produce a burst. Preserve
      // cooldowns until time catches up, but drop the ambient episode.
      pause();
    }
    _lastAt = at;
    if (_deadline == null) _start(at, landscape, lively);
    final oldLandscape = _landscape;
    _landscape = landscape;
    if (oldLandscape == null) {
      _stableLandscape = landscape;
    } else if (oldLandscape != landscape) {
      if (landscape == _stableLandscape) {
        _pendingTurn = null; // bounce back before a stable measurement
      } else if (_canExpress(at) && _cooled(at, _lastTurn, _sameSpecial)) {
        _pendingTurn = at + _turnDebounce;
      } else {
        _stableLandscape = landscape; // accept silently while blocked
        _pendingTurn = null;
      }
    }
    final permittedMedia = mediaReactions && mediaActive;
    final realReading = reading && place == FrogPlace.reader;
    // A current, foreground playback level wins ambient activity, including
    // absence. It cannot be consumed by a cooldown or a short reaction.
    if (permittedMedia) {
      if (_gesture != FrogGesture.music) _quietBeforeSpecial = _deadline;
      _presence = FrogAmbientPresence.present;
      _gesture = FrogGesture.music;
      _special = false;
      _pendingTurn = null;
      _stableLandscape = landscape;
      _deadline = at + const Duration(seconds: 4);
      return const FrogAmbientDecision(
        FrogAmbientPresence.present,
        FrogGesture.music,
        Duration(seconds: 4),
      );
    }
    if (realReading) {
      if (_gesture != FrogGesture.read) _quietBeforeSpecial = _deadline;
      _presence = FrogAmbientPresence.present;
      _gesture = FrogGesture.read;
      _special = false;
      _pendingTurn = null;
      _stableLandscape = landscape;
      _deadline = at + const Duration(seconds: 4);
      return const FrogAmbientDecision(
        FrogAmbientPresence.present,
        FrogGesture.read,
        Duration(seconds: 4),
      );
    }
    if (_gesture == FrogGesture.music ||
        (_gesture == FrogGesture.read && !realReading)) {
      _start(at, landscape, lively);
    }
    final pendingTurn = _pendingTurn;
    if (pendingTurn != null && at - pendingTurn > _ephemeralExpiry) {
      _pendingTurn = null;
      _stableLandscape = landscape;
    }

    final deadline = _deadline!;
    switch (_presence) {
      case FrogAmbientPresence.departing:
        if (at >= deadline) {
          _presence = FrogAmbientPresence.away;
          _gesture = FrogGesture.idle;
          _deadline = at + _seconds(35, 40);
        }
      case FrogAmbientPresence.away:
        if (at >= deadline) {
          _presence = FrogAmbientPresence.returning;
          _gesture = FrogGesture.arrive;
          _deadline = at + _transit;
        }
      case FrogAmbientPresence.returning:
        if (at >= deadline) {
          _start(at, landscape, lively);
        }
      case FrogAmbientPresence.present:
        if (_special && at >= deadline) {
          _quietActivity(at, realReading, lively);
        } else if (!_special) {
          final turn = _pendingTurn;
          if (turn != null &&
              at >= turn &&
              _canExpress(at) &&
              _cooled(at, _lastTurn, _sameSpecial)) {
            _lastTurn = at;
            _stableLandscape = landscape;
            // Small, bounded pose: not an orientation-driven jump.
            _playSpecial(
              at,
              landscape ? FrogGesture.surprised : FrogGesture.stretch,
              _turnPose,
            );
          } else if (at >= _leaveAt!) {
            _presence = FrogAmbientPresence.departing;
            _gesture = FrogGesture.depart;
            _deadline = at + _transit;
            _pendingTurn = null;
          } else if (at >= deadline) {
            _quietActivity(at, realReading, lively);
          }
        }
    }

    var due = _deadline!;
    if (_presence == FrogAmbientPresence.present && !_special) {
      for (final time in [_leaveAt, _pendingTurn]) {
        if (time != null && time < due) due = time;
      }
    }
    // Deadline at-or-before now can occur after a special gesture finished
    // just as an ordinary departure became due. Schedule one safe near-future
    // decision rather than a zero-delay loop.
    final wait = due - at;
    return FrogAmbientDecision(
      _presence,
      _gesture,
      wait > Duration.zero ? wait : const Duration(milliseconds: 250),
    );
  }
}

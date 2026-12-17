import 'package:flutter/material.dart';

/// App-wide deduplication of SnackBars.
///
/// A burst of taps (retry buttons, repeated failures, double taps) used to
/// enqueue an identical SnackBar over and over: the message stayed on screen
/// for minutes and every other, genuinely different message was delayed.
///
/// The rules are intentionally conservative:
///  * an identical SnackBar (same text + same action label + same optional
///    [dedupeKey]) that is still on screen is dropped, not queued;
///  * a different message is always shown, so no important feedback or
///    action is lost;
///  * SnackBars with an action are part of the signature, and callers that
///    need to distinguish several actions with the same label (for example
///    an "Undo" per lesson) pass a unique [dedupeKey];
///  * the window equals the SnackBar duration, so continuous spam produces
///    one visible SnackBar at a time instead of a growing queue.
class SnackBarDeduplicator {
  SnackBarDeduplicator({
    this.window = const Duration(seconds: 4),
    this.maxTracked = 64,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// How long a shown signature is considered "still on screen".
  final Duration window;

  /// Hard cap so a flood of unique messages cannot grow memory without bound.
  final int maxTracked;

  final DateTime Function() _clock;
  final Map<String, DateTime> _seen = {};

  /// Returns true when [signature] was not shown recently and records it.
  bool shouldShow(String signature, {Duration? window}) {
    final now = _clock();
    _seen.removeWhere((_, expiresAt) => !expiresAt.isAfter(now));
    if (_seen.containsKey(signature)) return false;
    if (_seen.length >= maxTracked) {
      String? oldestKey;
      DateTime? oldestExpiry;
      _seen.forEach((key, expiresAt) {
        if (oldestExpiry == null || expiresAt.isBefore(oldestExpiry!)) {
          oldestKey = key;
          oldestExpiry = expiresAt;
        }
      });
      if (oldestKey != null) _seen.remove(oldestKey);
    }
    _seen[signature] = now.add(window ?? this.window);
    return true;
  }

  /// Forgets every signature, e.g. after tests or a full app reset.
  void reset() => _seen.clear();

  /// Number of signatures still inside their window (diagnostics/tests).
  int get trackedCount => _seen.length;
}

/// Shared state for the whole app: one SnackBar policy, no per-screen copies.
final SnackBarDeduplicator appSnackBarDeduplicator = SnackBarDeduplicator();

const Duration _defaultSnackBarDuration = Duration(seconds: 4);
const Duration _dedupeTail = Duration(milliseconds: 200);

/// Stable identity of a SnackBar for [SnackBarDeduplicator].
///
/// Text content is compared by its plain text, the action by its label.
/// [dedupeKey] lets a caller separate actions that share text and label but
/// belong to different objects (one "Вернуть" per lesson).
String appSnackBarSignature(SnackBar snackBar, {String? dedupeKey}) {
  final content = snackBar.content;
  String message;
  if (content is Text) {
    message = content.data ?? content.textSpan?.toPlainText() ?? '';
  } else {
    message = content.toString();
  }
  final action = snackBar.action?.label ?? '';
  return '${dedupeKey ?? ''}\u0000$message\u0000$action';
}

/// Dedupe window derived from how long the SnackBar is actually visible.
Duration appSnackBarWindow(SnackBar snackBar) =>
    snackBar.duration + _dedupeTail;

/// Shows [snackBar] unless the same one is already on screen.
///
/// Returns true when the SnackBar was handed to the messenger.
bool showAppSnackBar(
  BuildContext context,
  SnackBar snackBar, {
  String? dedupeKey,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return false;
  return showAppSnackBarOn(messenger, snackBar, dedupeKey: dedupeKey);
}

/// Same as [showAppSnackBar] for a messenger captured before an `await`.
bool showAppSnackBarOn(
  ScaffoldMessengerState messenger,
  SnackBar snackBar, {
  String? dedupeKey,
}) {
  return _deliver(messenger, snackBar, dedupeKey, replace: false);
}

/// Replaces the current SnackBar, but only when [snackBar] is not a repeat.
///
/// Used where the previous code hid the current SnackBar before showing the
/// next one (progress -> result). Repeats no longer hide the visible message.
bool replaceAppSnackBar(
  BuildContext context,
  SnackBar snackBar, {
  String? dedupeKey,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return false;
  return replaceAppSnackBarOn(messenger, snackBar, dedupeKey: dedupeKey);
}

/// Same as [replaceAppSnackBar] for a captured messenger.
bool replaceAppSnackBarOn(
  ScaffoldMessengerState messenger,
  SnackBar snackBar, {
  String? dedupeKey,
}) {
  return _deliver(messenger, snackBar, dedupeKey, replace: true);
}

// Time alone cannot account for queued messages or a persistent Undo action.
final _pending = Expando<Set<String>>();

bool _deliver(
    ScaffoldMessengerState messenger, SnackBar snackBar, String? dedupeKey,
    {required bool replace}) {
  if (!messenger.mounted) return false;
  final signature = appSnackBarSignature(snackBar, dedupeKey: dedupeKey);
  final pending = _pending[messenger] ??= <String>{};
  if (pending.contains(signature)) return false;
  if (!appSnackBarDeduplicator.shouldShow(signature,
      window: appSnackBarWindow(snackBar))) {
    return false;
  }
  if (replace) messenger.hideCurrentSnackBar();
  final entry = messenger.showSnackBar(snackBar);
  pending.add(signature);
  entry.closed.then((_) => pending.remove(signature));
  return true;
}

/// Convenience for the common "plain text" SnackBar.
bool showAppMessage(
  BuildContext context,
  String message, {
  SnackBarAction? action,
  Duration? duration,
  String? dedupeKey,
}) =>
    showAppSnackBar(
      context,
      SnackBar(
        content: Text(message),
        action: action,
        duration: duration ?? _defaultSnackBarDuration,
      ),
      dedupeKey: dedupeKey,
    );

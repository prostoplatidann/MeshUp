import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart' show NavTabId;
import 'app_updater_service.dart' show AppUpdaterService;

enum DiagnosticEvent {
  appStarted,
  loggingEnabled,
  loginStarted,
  loginReady,
  loginFailed,
  syncStarted,
  syncFailed,
  syncFinished,
  logoutFinished,
  logoutFailed,
}

class AppDiagnostics extends ChangeNotifier {
  AppDiagnostics({Stream<Object?>? nativeEvents})
      : _nativeEvents = nativeEvents;

  static final instance = AppDiagnostics();
  static const _enabledKey = 'app_diagnostics_enabled';
  static const _entriesKey = 'app_diagnostics_entries';
  static const _entryLimit = 300;
  static const _native = EventChannel('meshup/diagnostics');
  static final _appFrame =
      RegExp(r'package:meshup_app/[a-zA-Z0-9_/-]{1,120}\.dart:\d+:\d+');
  static const _nativeEventsAllowed = {
    'update.apk.invalid',
    'update.apk.verified',
    'update.apk.installer_open',
    'update.apk.installer_error',
    'watch.rpk.prepare',
    'watch.rpk.invalid',
    'watch.rpk.installer_open',
    'watch.rpk.installer_error',
    'watch.bluetooth.no_device',
    'watch.bluetooth.permission_required',
    'watch.bluetooth.open',
    'watch.bluetooth.connected',
    'watch.bluetooth.reused',
    'watch.bluetooth.timeout',
    'watch.bluetooth.connect_error',
    'watch.bluetooth.le_connect_error',
    'watch.bluetooth.read_error',
    'watch.bluetooth.write_error',
    'watch.bluetooth.peer_closed',
    'watch.bluetooth.close_error',
    'watch.sync.send',
    'watch.sync.sent',
    'watch.sync.no_device',
    'watch.sync.invalid_payload',
    'watch.sync.unavailable',
    'watch.sync.permission',
    'watch.sync.signature',
    'watch.sync.ack',
    'watch.sync.direct_send',
    'watch.sync.direct_timeout',
    'watch.sync.direct_ack',
    'watch.sync.direct_error',
    'watch.sync.direct_written',
    'watch.sync.direct_unconfirmed',
    'watch.sync.error',
  };

  final Stream<Object?>? _nativeEvents;
  final Queue<String> _entries = Queue();
  SharedPreferences? _prefs;
  StreamSubscription<Object?>? _subscription;
  Future<void> _writes = Future.value();
  Timer? _flushTimer;
  bool _enabled = false;
  bool _notificationPending = false;
  bool _disposed = false;

  bool get enabled => _enabled;
  List<String> get entries => List.unmodifiable(_entries);

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(seconds: 2));
      final saved = prefs.getStringList(_entriesKey) ?? const [];
      _entries.addAll(saved
          .skip(saved.length > _entryLimit ? saved.length - _entryLimit : 0));
      _enabled = prefs.getBool(_enabledKey) ?? false;
      _prefs = prefs;
      if (_enabled) _listenToNative();
    } catch (_) {
      // Preferences can be temporarily unavailable during startup.
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    await _write((prefs) => prefs.setBool(_enabledKey, value));
    _enabled = value;
    if (value) {
      _listenToNative();
      record(DiagnosticEvent.loggingEnabled);
    } else {
      final subscription = _subscription;
      _subscription = null;
      await subscription?.cancel();
      await flush();
      notifyListeners();
    }
  }

  Future<void> clear() async {
    _entries.clear();
    notifyListeners();
    await flush();
  }

  Future<void> flush() {
    _flushTimer?.cancel();
    _flushTimer = null;
    final snapshot = entries;
    return _write((prefs) => prefs.setStringList(_entriesKey, snapshot));
  }

  Future<void> _write(Future<bool> Function(SharedPreferences) action) {
    final next = _writes.then((_) async {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      if (!await action(prefs)) throw StateError('Diagnostics write failed');
    });
    _writes = next.catchError((Object _) {});
    return next;
  }

  void _listenToNative() {
    if (_subscription != null) return;
    final stream = _nativeEvents ??
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android
            ? _native.receiveBroadcastStream()
            : null);
    _subscription = stream?.listen((event) {
      if (event is String && _nativeEventsAllowed.contains(event)) {
        _append(event);
      }
    }, onError: (Object _) => _append('native.diagnosticsUnavailable'));
  }

  void record(DiagnosticEvent event) {
    final includeVersion = event == DiagnosticEvent.appStarted ||
        event == DiagnosticEvent.loggingEnabled;
    _append(includeVersion
        ? '${event.name} ${AppUpdaterService.currentVersion}'
        : event.name);
  }
  void recordLifecycle(AppLifecycleState state) =>
      _append('app.lifecycle.${state.name}');
  void recordTab(NavTabId tab) => _append('navigation.tab.${tab.name}');
  void recordWebViewError(int code, {required bool signIn}) =>
      _append('webview.${signIn ? 'signIn' : 'diary'}.error $code');

  void recordError(StackTrace? stack, {required bool engine}) {
    if (!_enabled) return;
    final frames = stack == null
        ? ''
        : _appFrame
            .allMatches(stack.toString())
            .take(3)
            .map((match) => match[0])
            .join(' ');
    _append('error.${engine ? 'engine' : 'flutter'}'
        '${frames.isEmpty ? '' : ' $frames'}');
  }

  void _append(String message) {
    if (!_enabled) return;
    if (_entries.length == _entryLimit) _entries.removeFirst();
    _entries.add('${DateTime.now().toUtc().toIso8601String()}  $message');
    if (!_notificationPending) {
      _notificationPending = true;
      scheduleMicrotask(() {
        _notificationPending = false;
        if (!_disposed) notifyListeners();
      });
    }
    _flushTimer ??= Timer(const Duration(milliseconds: 400), () {
      unawaited(flush().catchError((Object _) {}));
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _enabled = false;
    _flushTimer?.cancel();
    unawaited(_subscription?.cancel() ?? Future<void>.value());
    super.dispose();
  }
}

class DiagnosticsNavigatorObserver extends NavigatorObserver {
  DiagnosticsNavigatorObserver(this._journal);

  final AppDiagnostics _journal;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _journal._append(
        route is PopupRoute ? 'navigation.popup.open' : 'navigation.page.open');
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _journal._append(route is PopupRoute
        ? 'navigation.popup.close'
        : 'navigation.page.close');
  }
}

class DiagnosticsHttpClient extends http.BaseClient {
  DiagnosticsHttpClient(this._inner, this._journal);

  final http.Client _inner;
  final AppDiagnostics _journal;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!_journal.enabled) return _inner.send(request);
    final stopwatch = Stopwatch()..start();
    final host = request.url.host;
    final service = switch (host) {
      'school.mos.ru' || 'uchebnik.mos.ru' => 'mesh',
      'api.github.com' ||
      'github.com' ||
      'raw.githubusercontent.com' =>
        'github',
      _ => 'other',
    };
    try {
      final response = await _inner.send(request);
      _journal._append(
          'http.$service ${response.statusCode} ${stopwatch.elapsedMilliseconds}ms');
      return response;
    } catch (_) {
      _journal
          ._append('http.$service failed ${stopwatch.elapsedMilliseconds}ms');
      rethrow;
    }
  }

  @override
  void close() => _inner.close();
}

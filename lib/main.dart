import 'dart:async';
import 'dart:convert';
import 'core/models/auth_session.dart';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'ui/studio/tab_destinations.dart';
import 'ui/studio/studio_surface.dart';
import 'package:flutter/services.dart';
import 'core/services/app_diagnostics.dart';
import 'core/services/platform_features.dart';
import 'core/theme/mesh_theme.dart';
import 'state/app_controller.dart';
import 'ui/screens/app_lock_screen.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/screens/home_shell.dart';

// A separate engine runs only the calendar export, never the app UI.
@pragma('vm:entry-point')
Future<void> watchBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('meshup/watch-job');
  String? payload;
  final client = http.Client();
  try {
    final raw = await channel.invokeMethod<String>('session');
    if (raw != null) {
      final session = AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      final result = await AppController.backgroundWatchSchedule(session, client);
      if (result != null) payload = jsonEncode(result);
    }
  } catch (_) {
    // Never log a session or diary response.
  } finally {
    client.close();
  }
  await channel.invokeMethod<void>('complete', payload);
}

void main() {
  final journal = AppDiagnostics.instance;
  http.runWithClient(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await journal.initialize();

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      journal.recordError(details.stack, engine: false);
      previousFlutterError?.call(details);
    };
    final previousPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      journal.recordError(stack, engine: true);
      return previousPlatformError?.call(error, stack) ?? false;
    };
    journal.record(DiagnosticEvent.appStarted);
    runApp(const MeshUpApp());
  }, () => DiagnosticsHttpClient(IOClient(), journal));
}

class MeshUpApp extends StatefulWidget {
  const MeshUpApp({super.key});

  @override
  State<MeshUpApp> createState() => _MeshUpAppState();
}

class _MeshUpAppState extends State<MeshUpApp> with WidgetsBindingObserver {
  var _homeKey = GlobalKey<HomeShellState>();
  String? _routeOwner;
  Object? _themeSettings;
  late ThemeData _theme;
  final AppController _ctrl = AppController();
  var _diagnosticRoutes = DiagnosticsNavigatorObserver(AppDiagnostics.instance);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ctrl.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final journal = AppDiagnostics.instance;
    journal.recordLifecycle(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (journal.enabled) unawaited(journal.flush().catchError((Object _) {}));
      _ctrl.handleLifecyclePaused();
    } else if (state == AppLifecycleState.resumed) {
      _ctrl.handleLifecycleResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final settings = _ctrl.settings;
        if (!identical(settings, _themeSettings)) {
          _theme = MeshTheme.buildTheme(settings);
          _themeSettings = settings;
        }
        final theme = _theme;
        final overlay = MeshTheme.overlayStyleFor(settings);
        SystemChrome.setSystemUIOverlayStyle(overlay);
        final locked = _ctrl.initialized && _ctrl.isAppLocked;

        final owner =
            _ctrl.isAuthenticated ? 'diary:${_ctrl.dayOrderOwner}' : 'sign-in';
        if (owner != _routeOwner) {
          _routeOwner = owner;
          _homeKey = GlobalKey<HomeShellState>();
          _diagnosticRoutes =
              DiagnosticsNavigatorObserver(AppDiagnostics.instance);
        }
        return MaterialApp(
          // Drop pushed pages/dialogs when the data owner changes. Rebuilding
          // only the home route would leave the old Navigator stack alive.
          key: ValueKey(owner),
          title: 'МЭШап',
          debugShowCheckedModeBanner: false,
          navigatorObservers: [_diagnosticRoutes],
          theme: theme,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final scale = settings.fontScale.clamp(0.85, 1.20);
            return ColoredBox(
              color: theme.scaffoldBackgroundColor,
              child: MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(scale)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Offstage(
                      offstage: locked,
                      child: ExcludeFocus(
                          excluding: locked,
                          child: TabDestinations(
                              open: (tab) =>
                                  _homeKey.currentState?.openDestination(tab),
                              child: StudioSurface(
                                  ctrl: _ctrl,
                                  child: child ?? const SizedBox.shrink()))),
                    ),
                    if (locked)
                      // Material controls (e.g. keypad tooltips) need an
                      // Overlay. Keep it separate from the hidden diary.
                      HeroControllerScope.none(
                        child: Navigator(
                          key: const ValueKey('app_lock_gate'),
                          onGenerateRoute: (_) => MaterialPageRoute<void>(
                            builder: (_) => AppLockScreen(ctrl: _ctrl),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
          home: _RootGate(ctrl: _ctrl, homeKey: _homeKey),
        );
      },
    );
  }
}

/// Stable root widget mounted permanently on Navigator's `/` route so the root
/// route is never replaced or emptied during WebView login transitions.
class _RootGate extends StatelessWidget {
  final AppController ctrl;

  final GlobalKey<HomeShellState> homeKey;
  const _RootGate({required this.ctrl, required this.homeKey});

  @override
  Widget build(BuildContext context) {
    if (ctrl.signOut != SignOutState.idle) {
      final failed = ctrl.signOut == SignOutState.failed;
      return Scaffold(
          body: SafeArea(
              child: Center(
                  child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!failed) const CircularProgressIndicator(),
          Text(
              failed
                  ? 'Android не подтвердил удаление данных. Дневник закрыт.'
                  : 'Удаляем данные входа и офлайн-снимок…',
              textAlign: TextAlign.center),
          if (failed)
            FilledButton(
                onPressed: ctrl.logout,
                child: const Text('Повторить удаление')),
        ]),
      ))));
    }
    if (!ctrl.initialized) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset(
                  'assets/icons/icon128.png',
                  width: 72,
                  height: 72,
                ),
              ),
              const SizedBox(height: 16),
              const CircularProgressIndicator(strokeWidth: 2.5),
            ],
          ),
        ),
      );
    }

    if (ctrl.isAuthenticated) {
      return HomeShell(
        key: homeKey,
        ctrl: ctrl,
      );
    }
    if (isIosDemoOnly) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('МЭШап', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 12),
                  const Text(
                    'В этой сборке iOS доступен демодневник.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: ctrl.enterDemoMode,
                    child: const Text('Открыть демодневник'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return AuthScreen(
      key: const ValueKey('auth_screen'),
      ctrl: ctrl,
    );
  }
}

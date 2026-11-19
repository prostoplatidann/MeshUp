import 'package:flutter/material.dart';
import 'ui/studio/tab_destinations.dart';
import 'package:flutter/services.dart';
import 'core/theme/mesh_theme.dart';
import 'state/app_controller.dart';
import 'ui/screens/app_lock_screen.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/screens/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MeshUpApp());
}

class MeshUpApp extends StatefulWidget {
  const MeshUpApp({super.key});

  @override
  State<MeshUpApp> createState() => _MeshUpAppState();
}

class _MeshUpAppState extends State<MeshUpApp> with WidgetsBindingObserver {
  final _homeKey = GlobalKey<HomeShellState>();
  final AppController _ctrl = AppController();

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
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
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
        final theme = MeshTheme.buildTheme(settings);
        final overlay = MeshTheme.overlayStyleFor(settings);
        SystemChrome.setSystemUIOverlayStyle(overlay);
        final locked = _ctrl.initialized && _ctrl.isAppLocked;

        return MaterialApp(
          title: 'МЭШап',
          debugShowCheckedModeBanner: false,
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
                      child: TabDestinations(open:(tab)=>_homeKey.currentState?.openDestination(tab),child: child ?? const SizedBox.shrink()),
                    ),
                    if (locked)
                      AppLockScreen(
                        key: const ValueKey('app_lock_gate'),
                        ctrl: _ctrl,
                      ),
                  ],
                ),
              ),
            );
          },
          home: _RootGate(ctrl: _ctrl, homeKey:_homeKey),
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
    return AuthScreen(
      key: const ValueKey('auth_screen'),
      ctrl: ctrl,
    );
  }
}

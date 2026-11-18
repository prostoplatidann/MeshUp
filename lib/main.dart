import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/theme/mesh_theme.dart';
import 'state/app_controller.dart';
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

class _MeshUpAppState extends State<MeshUpApp> {
  final AppController _ctrl = AppController();

  @override
  void initState() {
    super.initState();
    _ctrl.init();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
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
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: _RootGate(ctrl: _ctrl),
        );
      },
    );
  }
}

/// Stable root widget mounted permanently on Navigator's `/` route so the root
/// route is never replaced or emptied during WebView login transitions.
class _RootGate extends StatelessWidget {
  final AppController ctrl;

  const _RootGate({required this.ctrl});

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
        key: const ValueKey('home_shell'),
        ctrl: ctrl,
      );
    }
    return AuthScreen(
      key: const ValueKey('auth_screen'),
      ctrl: ctrl,
    );
  }
}

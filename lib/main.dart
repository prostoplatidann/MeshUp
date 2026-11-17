import 'package:flutter/material.dart';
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
        final theme = MeshTheme.buildTheme(_ctrl.settings);
        return MaterialApp(
          title: 'МЭШап',
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: !_ctrl.initialized
              ? Scaffold(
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
                )
              : (_ctrl.isAuthenticated
                  ? HomeShell(ctrl: _ctrl)
                  : AuthScreen(ctrl: _ctrl)),
        );
      },
    );
  }
}

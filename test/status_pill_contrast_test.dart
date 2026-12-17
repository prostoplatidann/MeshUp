import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/settings_screen.dart';

class _MemoryStorage extends SettingsService {
  @override
  Future<void> saveSession(AuthSession? session) async {}

  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

double _contrast(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

Future<void> _expectSyncPillContrast(
  WidgetTester tester,
  ThemePresetId preset,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 820);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  final settings = AppSettings(themePreset: preset);
  final c = AppController(storage: _MemoryStorage());
  await c.enterDemoMode();
  await tester.pumpWidget(MaterialApp(
    theme: MeshTheme.buildTheme(settings),
    home: ListenableBuilder(
      listenable: c,
      builder: (context, _) => SettingsScreen(ctrl: c),
    ),
  ));
  await tester.pumpAndSettle();

  final label = find.textContaining('Данные обновлены:');
  expect(label, findsOneWidget);
  final text = tester.widget<Text>(label);
  final fg = text.style?.color;
  expect(fg, isNotNull);

  final container = tester.widget<Container>(
    find
        .ancestor(of: label, matching: find.byType(Container))
        .first,
  );
  final deco = container.decoration as BoxDecoration;
  final overlay = deco.color;
  expect(overlay, isNotNull);
  final cardColor = MeshTheme.blockFillFor(settings);
  final effectiveBg = Color.alphaBlend(overlay!, cardColor);
  final ratio = _contrast(fg!, effectiveBg);
  expect(
    ratio,
    greaterThanOrEqualTo(4.5),
    reason: 'profile sync pill contrast for $preset was $ratio',
  );
  expect(tester.takeException(), isNull);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('profile sync pill stays readable in light theme', (t) async {
    await _expectSyncPillContrast(t, ThemePresetId.light);
  });

  testWidgets('profile sync pill stays readable in warm dark theme',
      (t) async {
    await _expectSyncPillContrast(t, ThemePresetId.coal);
  });
}

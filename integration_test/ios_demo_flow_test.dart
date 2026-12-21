import 'dart:io' show Platform;

import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:meshup_app/main.dart' as app;
import 'package:meshup_app/ui/screens/auth_screen.dart';
import 'package:meshup_app/ui/screens/home_shell.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('fresh iOS install enters the demo diary without live sign-in',
      (tester) async {
    app.main();
    final openDemo = find.text('Открыть демодневник');
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(finder, findsOneWidget);
    }

    await waitFor(openDemo);
    expect(find.byType(AuthScreen), findsNothing);
    await tester.tap(openDemo);
    await waitFor(find.byType(HomeShell));
    await waitFor(find.byKey(const ValueKey('tab_schedule')));
    expect(find.byType(AuthScreen), findsNothing);
  }, skip: !Platform.isIOS);
}

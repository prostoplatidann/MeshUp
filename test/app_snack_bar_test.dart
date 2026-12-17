import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/utils/app_snack_bar.dart';

void main() {
  group('SnackBarDeduplicator', () {
    late DateTime now;
    late SnackBarDeduplicator dedupe;

    setUp(() {
      now = DateTime(2026, 12, 17, 12);
      dedupe = SnackBarDeduplicator(clock: () => now);
    });

    test('1000 identical repeats in a burst show once', () {
      var shown = 0;
      for (var i = 0; i < 1000; i++) {
        if (dedupe.shouldShow('same')) shown++;
      }
      expect(shown, 1);
      expect(dedupe.trackedCount, 1);
    });

    test('1000 identical repeats spread over the window show once', () {
      var shown = 0;
      for (var i = 0; i < 1000; i++) {
        if (dedupe.shouldShow('same')) shown++;
        now = now.add(const Duration(milliseconds: 3));
      }
      // 1000 * 3 ms = 3 s < 4 s window, so the first bar is still active.
      expect(shown, 1);
    });

    test('the same message is allowed again after the window', () {
      expect(dedupe.shouldShow('same'), isTrue);
      now = now.add(const Duration(seconds: 3, milliseconds: 999));
      expect(dedupe.shouldShow('same'), isFalse);
      now = now.add(const Duration(milliseconds: 2));
      expect(dedupe.shouldShow('same'), isTrue);
    });

    test('1000 different messages are all shown', () {
      final shown = <int>[];
      for (var i = 0; i < 1000; i++) {
        if (dedupe.shouldShow('msg-$i')) shown.add(i);
      }
      expect(shown.length, 1000);
      expect(shown.first, 0);
      expect(shown.last, 999);
    });

    test('different messages interleaved with spam are never lost', () {
      expect(dedupe.shouldShow('A'), isTrue);
      for (var i = 0; i < 500; i++) {
        expect(dedupe.shouldShow('A'), isFalse);
      }
      expect(dedupe.shouldShow('B'), isTrue);
      for (var i = 0; i < 500; i++) {
        expect(dedupe.shouldShow('B'), isFalse);
      }
      expect(dedupe.shouldShow('C'), isTrue);
      expect(dedupe.shouldShow('A'), isFalse);
      expect(dedupe.trackedCount, 3);
    });

    test('per-call window override is honoured', () {
      expect(dedupe.shouldShow('short', window: const Duration(seconds: 1)),
          isTrue);
      now = now.add(const Duration(seconds: 2));
      expect(dedupe.shouldShow('short'), isTrue);
    });

    test('tracking stays bounded under a flood of unique messages', () {
      final dedupe = SnackBarDeduplicator(clock: () => now, maxTracked: 8);
      for (var i = 0; i < 1000; i++) {
        dedupe.shouldShow('unique-$i');
      }
      expect(dedupe.trackedCount, lessThanOrEqualTo(8));
    });

    test('reset forgets seen signatures', () {
      expect(dedupe.shouldShow('same'), isTrue);
      expect(dedupe.shouldShow('same'), isFalse);
      dedupe.reset();
      expect(dedupe.shouldShow('same'), isTrue);
    });
  });

  group('appSnackBarSignature', () {
    SnackBar bar(String text, {String? actionLabel}) => SnackBar(
          content: Text(text),
          action: actionLabel == null
              ? null
              : SnackBarAction(label: actionLabel, onPressed: () {}),
        );

    test('identical text and action share a signature', () {
      expect(
        appSnackBarSignature(bar('Ошибка', actionLabel: 'Повторить')),
        appSnackBarSignature(bar('Ошибка', actionLabel: 'Повторить')),
      );
    });

    test('different messages have different signatures', () {
      expect(
        appSnackBarSignature(bar('Первое')),
        isNot(appSnackBarSignature(bar('Второе'))),
      );
    });

    test('same text with and without an action is not merged', () {
      expect(
        appSnackBarSignature(bar('Сохранено')),
        isNot(appSnackBarSignature(bar('Сохранено', actionLabel: 'Открыть'))),
      );
    });

    test('same text with different action labels is not merged', () {
      expect(
        appSnackBarSignature(bar('Готово', actionLabel: 'Открыть')),
        isNot(appSnackBarSignature(bar('Готово', actionLabel: 'Вернуть'))),
      );
    });

    test('dedupeKey separates equal Undo bars for different objects', () {
      final first = appSnackBarSignature(
        bar('Скрыто: Алгебра', actionLabel: 'Вернуть'),
        dedupeKey: 'hide-after-school:lesson-1',
      );
      final second = appSnackBarSignature(
        bar('Скрыто: Алгебра', actionLabel: 'Вернуть'),
        dedupeKey: 'hide-after-school:lesson-2',
      );
      expect(first, isNot(second));
    });

    test('window follows the SnackBar duration', () {
      final short = const SnackBar(
        content: Text('x'),
        duration: Duration(seconds: 2),
      );
      final plain = const SnackBar(content: Text('x'));
      expect(appSnackBarWindow(short), const Duration(milliseconds: 2200));
      expect(appSnackBarWindow(plain), const Duration(milliseconds: 4200));
    });
  });

  group('showAppSnackBar in the widget tree', () {
    late ScaffoldMessengerState messenger;

    Widget host() => MaterialApp(
          home: Scaffold(
            body: Builder(builder: (context) {
              messenger = ScaffoldMessenger.of(context);
              return const SizedBox.shrink();
            }),
          ),
        );

    Future<void> drainSnackBars(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      }
    }

    Future<void> pumpUntilVisible(WidgetTester tester, String text) async {
      for (var i = 0; i < 40 && find.text(text).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    setUp(() {
      appSnackBarDeduplicator.reset();
    });

    testWidgets('1000 identical calls leave exactly one SnackBar',
        (tester) async {
      await tester.pumpWidget(host());
      var accepted = 0;
      for (var i = 0; i < 1000; i++) {
        if (showAppSnackBarOn(
          messenger,
          const SnackBar(content: Text('Не удалось сохранить')),
        )) {
          accepted++;
        }
      }
      await tester.pump();
      expect(accepted, 1);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Не удалось сохранить'), findsOneWidget);
      await drainSnackBars(tester);
    });

    testWidgets('different messages are all delivered in order',
        (tester) async {
      await tester.pumpWidget(host());
      expect(
        showAppSnackBarOn(messenger, const SnackBar(content: Text('Первое'))),
        isTrue,
      );
      expect(
        showAppSnackBarOn(messenger, const SnackBar(content: Text('Второе'))),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(find.text('Первое'), findsOneWidget);
      expect(find.text('Второе'), findsNothing);

      await pumpUntilVisible(tester, 'Второе');
      expect(find.text('Второе'), findsOneWidget);
      await drainSnackBars(tester);
    });

    testWidgets('Undo survives 1000 repeats and fires once', (tester) async {
      await tester.pumpWidget(host());
      var undone = 0;
      for (var i = 0; i < 1000; i++) {
        showAppSnackBarOn(
          messenger,
          SnackBar(
            content: const Text('Скрыто: Алгебра'),
            action: SnackBarAction(
              label: 'Вернуть',
              onPressed: () => undone++,
            ),
          ),
          dedupeKey: 'hide-after-school:lesson-1',
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.widgetWithText(SnackBarAction, 'Вернуть'), findsOneWidget);
      await tester.tap(find.text('Вернуть'));
      await tester.pump();
      expect(undone, 1);
      await drainSnackBars(tester);
    });

    testWidgets('same text with a different action is not suppressed',
        (tester) async {
      await tester.pumpWidget(host());
      expect(
        showAppSnackBarOn(
          messenger,
          SnackBar(
            content: const Text('Сохранено'),
            action: SnackBarAction(label: 'Открыть', onPressed: () {}),
          ),
        ),
        isTrue,
      );
      expect(
        showAppSnackBarOn(
          messenger,
          const SnackBar(content: Text('Сохранено')),
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(find.text('Сохранено'), findsOneWidget);
      expect(find.text('Открыть'), findsOneWidget);
      await drainSnackBars(tester);
    });

    testWidgets('replaceAppSnackBar keeps a repeated message visible',
        (tester) async {
      await tester.pumpWidget(host());
      expect(
        replaceAppSnackBarOn(
          messenger,
          const SnackBar(content: Text('Не удалось открыть ссылку.')),
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(find.text('Не удалось открыть ссылку.'), findsOneWidget);

      expect(
        replaceAppSnackBarOn(
          messenger,
          const SnackBar(content: Text('Не удалось открыть ссылку.')),
        ),
        isFalse,
      );
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Не удалось открыть ссылку.'), findsOneWidget);

      expect(
        replaceAppSnackBarOn(
          messenger,
          const SnackBar(content: Text('Другая ошибка')),
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(find.text('Другая ошибка'), findsOneWidget);
      await drainSnackBars(tester);
    });

    testWidgets('showAppSnackBar works through BuildContext', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(builder: (context) {
            ctx = context;
            return const SizedBox.shrink();
          }),
        ),
      ));
      var accepted = 0;
      for (var i = 0; i < 1000; i++) {
        if (showAppMessage(ctx, 'Повтор')) accepted++;
      }
      await tester.pump();
      expect(accepted, 1);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Повтор'), findsOneWidget);
      await drainSnackBars(tester);
    });
  });
}

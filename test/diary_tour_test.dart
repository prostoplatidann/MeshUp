import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/ui/screens/diary_guide.dart';

void main() {
  for (final reduced in [true, false]) {
    testWidgets('Diary tour with reduced motion = $reduced', (tester) async {
      var finished = false;
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: AlertDialog(
                  scrollable: true,
                  content: DiaryTour(onFinish: () => finished = true)))));
      if (!reduced) {
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 650));
        await tester.pumpAndSettle();
        expect(find.text('Оценки'), findsOneWidget);
        await tester.tap(find.byTooltip('Пауза'));
        await tester.tap(find.byTooltip('Назад'));
      }
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(find.text('Расписание'), findsOneWidget);
      for (int i = 0; i < 6; i++) {
        await tester.tap(find.text('Далее'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Готово'));
      expect(finished, isTrue);
    });
  }
}

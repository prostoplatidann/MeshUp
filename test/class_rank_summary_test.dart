import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/native_section.dart';
import 'package:meshup_app/ui/widgets/class_rank_tiles.dart';

void main() {
  testWidgets('class rank compares marks on the same five-point scale',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ClassRankSummary(SectionRecord(
          'Место в классе',
          value: 3,
          facts: {
            'Изменение': '+2',
            'Мой средний балл': '4,5',
            'Средний по классу': '4.0',
          },
        )),
      ),
    ));
    expect(find.text('3 место'), findsOneWidget);
    expect(find.text('На 2 поз. выше'), findsOneWidget);
    expect(
      tester.widgetList<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      ).map((indicator) => indicator.value),
      [0.9, 0.8],
    );
  });
}

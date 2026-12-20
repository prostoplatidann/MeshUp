import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/services/home_widgets.dart';

void main() {
  test('weighted widget chart groups by day and ignores virtual marks', () {
    final points = widgetAverages(const [
      MarkItem(date: '2026-12-03', rawValue: '5', numericValue: 5, weight: 3),
      MarkItem(date: '2026-12-01', rawValue: '3', numericValue: 3),
      MarkItem(date: '2026-12-03', rawValue: '4', numericValue: 4, weight: 2),
      MarkItem(
          date: '2026-12-04', rawValue: '4', numericValue: 4, isVirtual: true),
      MarkItem(date: '2026-12-05', rawValue: 'Зачёт'),
    ]);

    expect(points.map((p) => p.day), ['2026-12-01', '2026-12-03']);
    expect(points.first.value, 3);
    expect(points.last.value, closeTo(26 / 6, 0.0001));
  });

  test('conditional captions use the last observed change and real threshold',
      () {
    const points = [
      WidgetAverage('2026-12-01', 4),
      WidgetAverage('2026-12-03', 4.5)
    ];
    const rising = HomeWidgetConfig(
      title: 'Средний балл',
      rule: WidgetRule.rising,
      whenTrue: 'stonks',
      whenFalse: 'not stonks',
    );
    expect(rising.caption(points), 'stonks');
    expect(rising.caption(points.reversed.toList()), 'not stonks');
    expect(rising.caption([points.last]), 'Средний балл');

    const threshold = HomeWidgetConfig(
        rule: WidgetRule.atLeast, threshold: 4.5, whenTrue: 'Цель достигнута');
    expect(threshold.caption(points), 'Цель достигнута');
  });
}

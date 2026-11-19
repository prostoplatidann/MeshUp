import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/interaction_style.dart';
import 'package:meshup_app/ui/studio/studio_block.dart';

void main() {
  test(
      'same subject or action, different instances and dates, last matching rule wins',
      () {
    const first = DisplayTarget('p/a/title', 'p/physics/title', '2026-11-18');
    const next = DisplayTarget('p/b/title', 'p/physics/title', '2026-11-23');
    const later = DisplayTarget('p/c/title', 'p/physics/title', '2026-11-30');
    const other = DisplayTarget('p/d/title', 'p/math/title', '2026-11-24');
    final now = DateTime(2026, 11, 18);
    final day = RuleWindow.forTarget(DisplayPeriod.day, first.day, now),
        week = RuleWindow.forTarget(DisplayPeriod.nextWeek, first.day, now);
    expect((week.from, week.to), ('2026-11-23', '2026-11-29'));
    final style = const InteractionStyle()
        .setRule(
            first, const RuleWindow(DisplayPeriod.always), DisplayEffect.label,
            label: 'Физ.', showOriginal: false)
        .setRule(first, day, DisplayEffect.color, color: 0xff001122)
        .setRule(first, week, DisplayEffect.label, label: 'Физика на неделе')
        .setRule(first, week, DisplayEffect.label, label: 'Механика');
    final saved = InteractionStyle.fromJson(style.toJson());
    expect(saved.rules.length, 3);
    expect(saved.resolve(next, DisplayEffect.label)?.label, 'Механика');
    expect(saved.resolve(later, DisplayEffect.label)?.label, 'Физ.');
    expect(saved.resolve(other, DisplayEffect.label), null);
    expect(saved.resolve(first, DisplayEffect.label)?.showOriginal, false);
    expect(saved.resolve(next, DisplayEffect.color), null);
    expect(saved.resolve(first, DisplayEffect.color)?.color, 0xff001122);
    const btn = DisplayTarget('p/day/btn', 'p/action/attach', '2026-11-18');
    final once = saved.setRule(
        btn, const RuleWindow(DisplayPeriod.occurrence), DisplayEffect.label,
        label: 'Файл');
    expect(
        once.resolve(
            const DisplayTarget('p/other/btn', 'p/action/attach', '2026-11-18'),
            DisplayEffect.label),
        isNull);
    expect(
        once
            .setRule(first, week, DisplayEffect.label)
            .resolve(next, DisplayEffect.label)
            ?.label,
        'Физ.');
  });
  test(
      'contrast preserves readable ink; import ignores invalid dates and control characters',
      () {
    expect(readableOn(Colors.white, Colors.white), Colors.black);
    expect(readableOn(Colors.white, Colors.black), Colors.white);
    expect(DisplayRule.cleanLabel('A\u202eB'), isNull);
    expect(
        DisplayRule.parse({
          'selector': 'ok',
          'effect': 'label',
          'period': 'day',
          'from': '2026-02-31',
          'to': '2026-02-31',
          'label': 'A'
        }),
        isNull);
  });
}

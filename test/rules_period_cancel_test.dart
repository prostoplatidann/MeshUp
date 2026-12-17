import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/rules_registry_screen.dart';

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

void main() {
  testWidgets('cancelling range picker restores dropdown and saves old window',
      (w) async {
    final c = AppController(storage: _Memory());
    await c.updateSettings(c.settings.copyWith(
        interactions: const InteractionStyle().setRule(
            const DisplayTarget('schedule/lesson-abc/bg',
                'schedule/lesson-abc/bg', '2026-11-19',
                alternatives: {'schedule/all/bg': 'Все блоки расписания'}),
            const RuleWindow(DisplayPeriod.day, '2026-11-19', '2026-11-19'),
            DisplayEffect.color,
            color: 0xff3e61c4,
            family: 'schedule/lesson-abc/bg')));
    await w.pumpWidget(MaterialApp(home: RulesRegistryScreen(ctrl: c)));
    await w.pumpAndSettle();

    await w.tap(find.text('Фон блока · Расписание'));
    await w.pumpAndSettle();
    DisplayPeriod? shownPeriod() => w
        .state<FormFieldState<DisplayPeriod>>(
            find.byType(DropdownButtonFormField<DisplayPeriod>))
        .value;
    expect(shownPeriod(), DisplayPeriod.day);

    await w.tap(find.byType(DropdownButtonFormField<DisplayPeriod>));
    await w.pumpAndSettle();
    await w.tap(find.text('Похожие за период…').last);
    await w.pumpAndSettle();
    expect(find.byType(DateRangePickerDialog), findsOneWidget);
    await w.tap(find.byType(CloseButton));
    await w.pumpAndSettle();

    expect(shownPeriod(), DisplayPeriod.day);
    await w.tap(find.widgetWithText(FilledButton, 'Сохранить'));
    await w.pumpAndSettle();
    final saved = c.settings.interactions.rules.single;
    expect(saved.window.period, DisplayPeriod.day);
    expect(saved.window.from, '2026-11-19');
    expect(saved.window.to, '2026-11-19');
  });
}

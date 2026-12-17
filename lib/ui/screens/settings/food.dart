part of '../settings_screen.dart';

// ============================================================================
// 5. FOOD SETTINGS PAGE (exported for direct access from SchoolScreen)
// ============================================================================

class FoodSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const FoodSettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final f = s.food;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Питание «МЭШ Еда»',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: SwitchListTile(
                  title: const Text('Показывать меню в переменах'),
                  subtitle: const Text(
                    'Добавляет комплексы столовой прямо между уроками в расписании',
                  ),
                  value: f.enabled,
                  onChanged: (v) => ctrl.updateSettings(
                    s.copyWith(food: f.copyWith(enabled: v)),
                  ),
                ),
              ),
              if (f.enabled) ...[
                const _GroupCaption('НОМЕРА ПЕРЕМЕН'),
                Card(
                  child: Column(
                    children: [
                      _BreakStepperRow(
                        label: 'Завтрак',
                        value: f.breakfastBreak,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(food: f.copyWith(breakfastBreak: v)),
                        ),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      _BreakStepperRow(
                        label: 'Обед',
                        value: f.lunchBreak,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(food: f.copyWith(lunchBreak: v)),
                        ),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      _BreakStepperRow(
                        label: 'Полдник',
                        value: f.snackBreak,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(food: f.copyWith(snackBreak: v)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  'Полное меню на любой день, а также баланс и дневной лимит '
                  'карты «Москвёнок» всегда доступны во вкладке «Школа».',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

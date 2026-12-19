part of '../settings_screen.dart';

// ============================================================================
// 4. MARKS & VIRTUAL CALCULATOR SETTINGS PAGE
// ============================================================================

class MarksSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const MarksSettingsPage({super.key, required this.ctrl});

  static const List<MarkItem> _sampleMarks = [
    MarkItem(rawValue: '5', numericValue: 5, weight: 2),
    MarkItem(rawValue: '4', numericValue: 4, weight: 1),
    MarkItem(rawValue: '3', numericValue: 3, weight: 1),
    MarkItem(rawValue: '2', numericValue: 2, weight: 3, isExam: true),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Оценки и калькулятор',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Live preview card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Как выглядят оценки',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          ..._sampleMarks.map(
                            (m) => Padding(
                              padding: const EdgeInsets.only(right: 7),
                              child: MarkTileBadge(
                                mark: m,
                                settings: s,
                                size: 38,
                              ),
                            ),
                          ),
                          const Spacer(),
                          AveragePillBadge(
                            average: 4.62,
                            colorizeAverages: s.colorizeAverages,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const _GroupCaption('ВНЕШНИЙ ВИД ОЦЕНОК'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Цветная подсветка оценок'),
                      subtitle: const Text(
                        'Выключите для спокойных однотонных плиток как в «Дневнике МЭШ»',
                      ),
                      value: s.colorizeMarks,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(colorizeMarks: v)),
                    ),
                    if (s.colorizeMarks)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Нажми на оценку, чтобы выбрать фон'),
                            Wrap(
                              children: [
                                for (var grade = 5; grade >= 1; grade--)
                                  Builder(builder: (context) {
                                    final key = grade.toString();
                                    final mark = MarkItem(
                                        rawValue: key, numericValue: grade);
                                    return IconButton(
                                      tooltip: 'Фон оценки $key',
                                      iconSize: 36,
                                      padding: const EdgeInsets.all(6),
                                      icon: MarkTileBadge(
                                          mark: mark, settings: s, size: 36),
                                      onPressed: () async {
                                        final color = await showMeshColorPicker(
                                            context,
                                            initialColor: Color(
                                                s.markFills[key] ??
                                                    MeshTheme.styleForRealMark(
                                                            cs, mark,
                                                            colorizeMarks: true)
                                                        .foreground
                                                        .toARGB32()));
                                        if (color == null || !context.mounted)
                                          return;
                                        final current = ctrl.settings;
                                        await ctrl.updateSettings(
                                            current.copyWith(markFills: {
                                          ...current.markFills,
                                          key: color
                                              .withValues(alpha: 1)
                                              .toARGB32(),
                                        }));
                                      },
                                    );
                                  }),
                              ],
                            ),
                          ],
                        ),
                      ),
                    SwitchListTile(
                      title: const Text('Контур оценок'),
                      subtitle: const Text('У контрольных работ рамка толще'),
                      value: s.outlineMarks,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(outlineMarks: v)),
                    ),
                    if (s.outlineMarks)
                      ListTile(
                        title: const Text('Цвет контура'),
                        subtitle: Text(s.markOutlineColor == null
                            ? 'По контрасту с фоном'
                            : 'Свой цвет'),
                        leading: Icon(Icons.border_outer,
                            color: Color(
                                s.markOutlineColor ?? cs.onSurface.toARGB32())),
                        trailing: s.markOutlineColor == null
                            ? null
                            : IconButton(
                                tooltip: 'Подбирать автоматически',
                                icon: const Icon(Icons.refresh),
                                onPressed: () => ctrl.updateSettings(
                                    s.copyWith(clearMarkOutlineColor: true)),
                              ),
                        onTap: () async {
                          final color = await showMeshColorPicker(context,
                              initialColor: Color(s.markOutlineColor ??
                                  cs.onSurface.toARGB32()));
                          if (color == null || !context.mounted) return;
                          await ctrl.updateSettings(ctrl.settings.copyWith(
                              markOutlineColor:
                                  color.withValues(alpha: 1).toARGB32()));
                        },
                      ),
                    if (s.markFills.isNotEmpty ||
                        s.outlineMarks ||
                        s.markOutlineColor != null)
                      TextButton(
                        onPressed: () => ctrl.updateSettings(s.copyWith(
                            markFills: const {},
                            outlineMarks: false,
                            clearMarkOutlineColor: true)),
                        child: const Text('Сбросить заливки и контуры'),
                      ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Цветной средний балл'),
                      value: s.colorizeAverages,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(colorizeAverages: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Показывать общий средний балл'),
                      subtitle: const Text(
                        'Сводная карточка над списком предметов',
                      ),
                      value: s.showOverallGpa,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showOverallGpa: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Показывать средние баллы'),
                      subtitle: const Text(
                        'Средний балл рядом с каждым предметом и в подробностях',
                      ),
                      value: s.showSubjectAverages,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showSubjectAverages: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Показывать единичный вес (1)'),
                      subtitle: const Text(
                        'Подписывать индекс 1 в углу обычных оценок',
                      ),
                      value: s.showUnitWeight,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showUnitWeight: v)),
                    ),
                  ],
                ),
              ),

              const _GroupCaption('РАСЧЁТ И ВИРТУАЛЬНЫЕ ОЦЕНКИ'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Учитывать вес оценок'),
                      subtitle: const Text(
                        'Взвешенный средний балл по реальным весам МЭШ (×1–×5)',
                      ),
                      value: s.showWeightedGpa,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showWeightedGpa: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Калькулятор виртуальных оценок'),
                      subtitle: const Text(
                        'Позволяет примерить оценки +2…+5 с целыми весами ×1–×5',
                      ),
                      value: s.virtualMarksEnabled,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(virtualMarksEnabled: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Шкала прогресса до цели'),
                      subtitle: const Text(
                        'Подсказывает, сколько пятёрок не хватает по предмету',
                      ),
                      value: s.showGoalProgress,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showGoalProgress: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    ListTile(
                      title: const Text('Общая цель'),
                      subtitle: Text(
                          'Оценка ${s.overallGoal.grade} от ${s.targetGpa.toStringAsFixed(2)} · Для отдельного предмета нажмите на цель в его карточке.'),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () async {
                        final result = await showGoalEditorSheet(context,
                            title: 'Общая цель',
                            subtitle: 'Для предметов без своей цели',
                            initial: s.overallGoal);
                        final goal = result?.goal;
                        if (goal != null && context.mounted) {
                          await ctrl.updateSettings(ctrl.settings.copyWith(
                              overallGoalGrade: goal.grade,
                              targetGpa: goal.threshold));
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

part of '../settings_v15_pages.dart';

// ============================================================================
// 2. FINAL MARKS & ATTESTATION THRESHOLDS SETTINGS PAGE (Items #3 & #4)
// ============================================================================

class AttestationSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const AttestationSettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final subjects = List.of(ctrl.subjects)
          ..sort((a, b) => a.subjectName.compareTo(b.subjectName));

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Итоги и аттестация',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              const _SectionCap('ИТОГОВЫЕ (ТРИМЕСТРОВЫЕ) ОЦЕНКИ'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text(
                        'Показывать итоговую вместо среднего балла',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Когда учитель выставил оценку за триместр/полугодие — '
                        'справа от предмета отображается «✓ 5 итог.оценка». '
                        'В новом триместре — «нет оценок», затем снова средний балл.',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: s.preferFinalMarkInSubjectCard,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(preferFinalMarkInSubjectCard: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text(
                        'Оставлять средний балл мелкой подписью',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Писать «ср. 4.75» рядом с названием закрытого периода',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: s.showGpaSubtextWhenFinalPosted,
                      onChanged: s.preferFinalMarkInSubjectCard &&
                              s.showSubjectAverages
                          ? (v) => ctrl.updateSettings(
                                s.copyWith(showGpaSubtextWhenFinalPosted: v),
                              )
                          : null,
                    ),
                  ],
                ),
              ),

              const _SectionCap('СЧЁТЧИК ОЦЕНОК ДО АТТЕСТАЦИИ'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      title: const Text(
                        'Показывать, сколько оценок осталось до аттестации',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Индикатор в карточке предмета (скрывается после выставления итоговой)',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: s.showAttestationCounter,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showAttestationCounter: v),
                      ),
                    ),
                    if (s.showAttestationCounter) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Когда показывать плашку',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ChoiceChip(
                                  label: const Text('До нормы и запаса'),
                                  selected:
                                      s.attestationDisplayMode == 'deficit',
                                  onSelected: (_) => ctrl.updateSettings(
                                    s.copyWith(
                                      attestationDisplayMode: 'deficit',
                                    ),
                                  ),
                                ),
                                ChoiceChip(
                                  label: const Text('Только до минимума'),
                                  selected:
                                      s.attestationDisplayMode == 'min_only',
                                  onSelected: (_) => ctrl.updateSettings(
                                    s.copyWith(
                                      attestationDisplayMode: 'min_only',
                                    ),
                                  ),
                                ),
                                ChoiceChip(
                                  label: const Text('Всегда'),
                                  selected:
                                      s.attestationDisplayMode == 'always',
                                  onSelected: (_) => ctrl.updateSettings(
                                    s.copyWith(
                                      attestationDisplayMode: 'always',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      SwitchListTile(
                        title: const Text(
                          'Учитывать количество часов в неделю по расписанию',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          '1 ч в 2 нед. → мин. 2 (лучше 3), 1 ч/нед. → 3 и т. д.',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: s.attestationAutoByWorkload,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(attestationAutoByWorkload: v),
                        ),
                      ),
                      Divider(height: 1, color: cs.outlineVariant),
                      _NormStepperTile(
                        title: 'Базовая норма по умолчанию',
                        subtitle: 'Если часы по расписанию ещё не определены',
                        value: s.attestationDefaultMin,
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(attestationDefaultMin: v),
                        ),
                      ),
                      if (s.attestationAutoByWorkload) ...[
                        Divider(height: 1, color: cs.outlineVariant),
                        _NormStepperTile(
                          title: '1 час раз в 2 недели',
                          subtitle:
                              'Мин. ${s.attestationBiweeklyMin}, рекомендуемо ${(s.attestationBiweeklyMin + 1).clamp(1, 10)}',
                          value: s.attestationBiweeklyMin,
                          onChanged: (v) => ctrl.updateSettings(
                            s.copyWith(attestationBiweeklyMin: v),
                          ),
                        ),
                        Divider(height: 1, color: cs.outlineVariant),
                        _NormStepperTile(
                          title: '1 час в неделю',
                          value: s.attestationOneHourMin,
                          onChanged: (v) => ctrl.updateSettings(
                            s.copyWith(attestationOneHourMin: v),
                          ),
                        ),
                        Divider(height: 1, color: cs.outlineVariant),
                        _NormStepperTile(
                          title: '2 часа в неделю',
                          value: s.attestationTwoHoursMin,
                          onChanged: (v) => ctrl.updateSettings(
                            s.copyWith(attestationTwoHoursMin: v),
                          ),
                        ),
                        Divider(height: 1, color: cs.outlineVariant),
                        _NormStepperTile(
                          title: '3 и более часов в неделю',
                          value: s.attestationThreePlusMin,
                          onChanged: (v) => ctrl.updateSettings(
                            s.copyWith(attestationThreePlusMin: v),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),

              if (subjects.isNotEmpty) ...[
                Row(
                  children: [
                    const Expanded(
                      child: _SectionCap('ИНДИВИДУАЛЬНАЯ НОРМА ПО ПРЕДМЕТАМ'),
                    ),
                    if (s.subjectAttestationOverrides.isNotEmpty)
                      TextButton(
                        onPressed: ctrl.clearAllAttestationOverrides,
                        child: const Text('Сбросить все'),
                      ),
                  ],
                ),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: List.generate(subjects.length, (i) {
                      final subj = subjects[i];
                      final override =
                          s.attestationOverrideFor(subj.subjectName);
                      final hours = ctrl.estimateWeeklyHours(subj.subjectName);
                      final eval = s.evaluateAttestation(
                        subjectName: subj.subjectName,
                        gradedMarksCount: 0,
                        weeklyHours: hours,
                      );
                      return Column(
                        children: [
                          if (i > 0)
                            Divider(height: 1, color: cs.outlineVariant),
                          ListTile(
                            dense: true,
                            title: Text(
                              subj.subjectName,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              override != null
                                  ? 'Задано вручную: мин. $override'
                                  : 'Авто: мин. ${eval.minRequired}${eval.workloadHint.isNotEmpty ? ' (${eval.workloadHint})' : ''}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: override != null
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => editSubjectNorm(
                                context, subj.subjectName, ctrl),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _NormStepperTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final int value;
  final ValueChanged<int> onChanged;

  const _NormStepperTile({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      title: Text(
        title,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
            onPressed: value > 1 ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 24,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
            onPressed: value < 10 ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

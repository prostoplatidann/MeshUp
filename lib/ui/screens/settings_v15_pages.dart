import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/pinned_material.dart';
import '../../core/services/native_bridge.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import '../widgets/pinned_materials_widgets.dart';
import 'school_screen.dart';

class _SectionCap extends StatelessWidget {
  final String text;

  const _SectionCap(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// ============================================================================
// 1. BLOCK FILL COLOR & BORDER / «TODAY» HIGHLIGHT CUSTOMIZATION (Item #2)
// ============================================================================

class BlockStylingSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const BlockStylingSettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final palette = MeshTheme.paletteFor(s);
        final isDark = palette.brightness == Brightness.dark;
        final fillSwatches = isDark
            ? MeshTheme.darkBlockFillSwatches
            : MeshTheme.lightBlockFillSwatches;
        final activeFrame = MeshTheme.todayBorderFor(s);
        final isBorderless =
            s.customBlockBorderColor == AppSettings.borderlessSentinel;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Блоки и обводка',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    ctrl.updateSettings(s.resetBlockStyleDefaults()),
                child: const Text('Сбросить'),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              // Live preview of Today vs Yesterday blocks
              const _SectionCap('ПРЕДПРОСМОТР БЛОКОВ'),
              Card(
                shape: MeshTheme.blockShape(s, highlighted: true),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '18 НОЯБРЯ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: s.highlightTodayBlocks
                                  ? activeFrame
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'сегодня',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: s.highlightTodayBlocks
                                  ? activeFrame
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Divider(height: 1, color: cs.outlineVariant),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Алгебра',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Оценки за сегодня и задания на сегодня',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: MeshTheme.markFive.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Text(
                              '5',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: MeshTheme.markFive,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                shape: MeshTheme.blockShape(s, highlighted: false),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Text(
                        '17 НОЯБРЯ',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Обычный блок (без рамки «Сегодня»)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Text(
                        'вчера',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Today highlight frame
              const _SectionCap('РАМКА АКТУАЛЬНЫХ БЛОКОВ («СЕГОДНЯ»)'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      title: const Text(
                        'Обводить оценки и задания за сегодня',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Выделяет рамкой блок «сегодня» в Оценках, Заданиях и текущий урок',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: s.highlightTodayBlocks,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(highlightTodayBlocks: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text(
                        'Также обводить блок заданий «на завтра»',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: const Text(
                        'Подсвечивает домашние задания со сроком сдачи завтра',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: s.highlightTomorrowHomework,
                      onChanged: s.highlightTodayBlocks
                          ? (v) => ctrl.updateSettings(
                                s.copyWith(highlightTomorrowHomework: v),
                              )
                          : null,
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Цвет акцентной рамки',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: MeshTheme.todayBorderSwatches.map((c) {
                              final argb = c.toARGB32();
                              final selected = activeFrame.toARGB32() == argb;
                              return _ColorDot(
                                color: c,
                                selected: selected,
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(todayBlockBorderColor: argb),
                                ),
                              );
                            }).toList(),
                          ),
                          if (s.todayBlockBorderColor != null) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: () => ctrl.updateSettings(
                                s.copyWith(clearTodayBlockBorderColor: true),
                              ),
                              child: const Text('По умолчанию (МЭШ лавандовый)'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Block background color
              const _SectionCap('ЦВЕТ ФОНА БЛОКОВ'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text('Из темы (${palette.label})'),
                            selected: s.customBlockColor == null,
                            onSelected: (_) => ctrl.updateSettings(
                              s.copyWith(clearCustomBlockColor: true),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: fillSwatches.map((c) {
                          final argb = c.toARGB32();
                          final selected = s.customBlockColor == argb;
                          return _ColorDot(
                            color: c,
                            selected: selected,
                            showRing: true,
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(customBlockColor: argb),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),

              // Regular block border color & thickness
              const _SectionCap('ОБЫЧНАЯ ОБВОДКА И ТОЛЩИНА'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('По умолчанию'),
                            selected: s.customBlockBorderColor == null,
                            onSelected: (_) => ctrl.updateSettings(
                              s.copyWith(clearCustomBlockBorderColor: true),
                            ),
                          ),
                          ChoiceChip(
                            label: const Text('Без обводки'),
                            selected: isBorderless,
                            onSelected: (_) => ctrl.updateSettings(
                              s.copyWith(
                                customBlockBorderColor:
                                    AppSettings.borderlessSentinel,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: MeshTheme.blockBorderSwatches.map((c) {
                          final argb = c.toARGB32();
                          final selected = s.customBlockBorderColor == argb;
                          return _ColorDot(
                            color: c,
                            selected: selected,
                            showRing: true,
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(customBlockBorderColor: argb),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Толщина обводки',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [1.0, 1.5, 2.0, 2.5].map((w) {
                          final selected = (s.blockBorderWidth - w).abs() < 0.1;
                          return ChoiceChip(
                            label: Text('${w.toStringAsFixed(1)} пкс'),
                            selected: selected,
                            onSelected: (_) => ctrl.updateSettings(
                              s.copyWith(blockBorderWidth: w),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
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

class _ColorDot extends StatelessWidget {
  final Color color;
  final bool selected;
  final bool showRing;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.selected,
    this.showRing = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lum = color.computeLuminance();
    final checkColor = lum > 0.55 ? Colors.black87 : Colors.white;
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? cs.primary
                : (showRing ? cs.onSurface.withValues(alpha: 0.28) : Colors.transparent),
            width: selected ? 2.6 : 1.0,
          ),
        ),
        child: selected
            ? Icon(Icons.check_rounded, size: 18, color: checkColor)
            : null,
      ),
    );
  }
}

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
                      onChanged: s.preferFinalMarkInSubjectCard
                          ? (v) => ctrl.updateSettings(
                                s.copyWith(showGpaSubtextWhenFinalPosted: v),
                              )
                          : null,
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text(
                        'Плашка «Итоговые оценки» во вкладке «Оценки»',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      value: s.showFinalMarksBanner,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showFinalMarksBanner: v),
                      ),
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
                            trailing: DropdownButton<int?>(
                              value: override,
                              underline: const SizedBox.shrink(),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('Авто'),
                                ),
                                for (var n = 1; n <= 8; n++)
                                  DropdownMenuItem<int?>(
                                    value: n,
                                    child: Text('$n оц.'),
                                  ),
                              ],
                              onChanged: (v) =>
                                  ctrl.setSubjectAttestationOverride(
                                subj.subjectName,
                                v,
                              ),
                            ),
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

// ============================================================================
// 3. SUBJECT PINNED FILES MANAGER PAGE (Item #1)
// ============================================================================

class PinnedMaterialsManagerPage extends StatelessWidget {
  final AppController ctrl;

  const PinnedMaterialsManagerPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final all = ctrl.pinnedMaterials;
        final grouped = <String, List<PinnedMaterial>>{};
        for (final item in all) {
          grouped.putIfAbsent(item.subjectName, () => []).add(item);
        }
        final subjectNames = grouped.keys.toList()..sort();

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Закреплённые файлы',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile(
                  title: const Text(
                    'Показывать «Закреплённые файлы» в карточках',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: const Text(
                    'Выпадающий список методических файлов только для текущего предмета '
                    '(в шторке деталей урока доступен всегда)',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: s.showPinnedFilesOnCard,
                  onChanged: (v) => ctrl.updateSettings(
                    s.copyWith(showPinnedFilesOnCard: v),
                  ),
                ),
              ),
              if (all.isEmpty) ...[
                const SizedBox(height: 40),
                Icon(
                  Icons.push_pin_outlined,
                  size: 48,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.55),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Пока нет закреплённых файлов',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Нажмите на иконку булавки рядом с любым файлом урока или ДЗ '
                    '(например, PDF-учебником по Алгебре) — он появится на всех '
                    'будущих уроках именно этого предмета.',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ),
              ] else ...[
                for (final subj in subjectNames) ...[
                  _SectionCap(subj.toUpperCase()),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: List.generate(grouped[subj]!.length, (i) {
                        final m = grouped[subj]![i];
                        final dateStr = m.sourceDateIso.isNotEmpty
                            ? MeshDateUtils.formatDayMonthShort(m.sourceDateIso)
                            : '';
                        return Column(
                          children: [
                            if (i > 0)
                              Divider(height: 1, color: cs.outlineVariant),
                            ListTile(
                              onTap: () => openPinnedMaterialWithFeedback(
                                context,
                                ctrl,
                                m,
                              ),
                              leading: Container(
                                width: 38,
                                height: 38,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  m.extensionBadge,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                              title: Text(
                                m.title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  if (dateStr.isNotEmpty) 'Урок от $dateStr',
                                  if (m.hasOfflineCopy) 'Офлайн-копия сохранена',
                                ].join(' · '),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Переименовать',
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => promptRenamePinnedMaterial(
                                      context,
                                      ctrl,
                                      m,
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Открепить',
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 19,
                                      color: cs.error,
                                    ),
                                    onPressed: () => ctrl.unpinMaterial(m.id),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// 4. OPTIONAL MESH SUBSYSTEMS HUB — ALL DISABLED BY DEFAULT (Item #7)
// ============================================================================

class OptionalMeshExtrasPage extends StatelessWidget {
  final AppController ctrl;

  const OptionalMeshExtrasPage({super.key, required this.ctrl});

  static const List<SchoolTileId> _studyOptionalTiles = [
    SchoolTileId.finalMarks,
    SchoolTileId.classRating,
    SchoolTileId.meshLibrary,
    SchoolTileId.testAndExams,
    SchoolTileId.projectWorks,
    SchoolTileId.academicDebts,
    SchoolTileId.subjectPrograms,
    SchoolTileId.bookFund,
  ];

  static const List<SchoolTileId> _lifeOptionalTiles = [
    SchoolTileId.attendance,
    SchoolTileId.studentPortfolio,
    SchoolTileId.gamification,
    SchoolTileId.schoolNews,
    SchoolTileId.schoolEvents,
    SchoolTileId.yearCalendar,
    SchoolTileId.meshHelp,
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;
        final activeCount = s.enabledOptionalMeshCount;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Доп. разделы МЭШ',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            actions: [
              if (activeCount > 0)
                TextButton(
                  onPressed: ctrl.disableAllOptionalMeshFeatures,
                  child: const Text('Выкл. всё'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        color: cs.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Все второстепенные функции МЭШ (электронные тетради, '
                          'рейтинг, посещаемость, портфолио, геймификация, книжный фонд, '
                          'новости и др.) по умолчанию выключены, чтобы не захламлять дневник. '
                          'Включайте только то, что нужно лично вам.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.38,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const _SectionCap('БЫСТРЫЕ ПЛАШКИ В ОЦЕНКАХ, ЗАДАНИЯХ И РАСПИСАНИИ'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: List.generate(MeshExtraShortcut.all.length, (i) {
                    final item = MeshExtraShortcut.all[i];
                    final enabled = s.isMeshExtraEnabled(item.id);
                    return Column(
                      children: [
                        if (i > 0)
                          Divider(height: 1, color: cs.outlineVariant),
                        SwitchListTile(
                          title: Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            item.subtitle,
                            style: const TextStyle(fontSize: 12),
                          ),
                          value: enabled,
                          onChanged: (v) =>
                              ctrl.setMeshExtraEnabled(item.id, v),
                        ),
                      ],
                    );
                  }),
                ),
              ),

              const _SectionCap('УЧЁБА И МАТЕРИАЛЫ (ПЛИТКИ ВО ВКЛАДКЕ «ШКОЛА»)'),
              _buildSchoolExtraGroup(context, _studyOptionalTiles),

              const _SectionCap('ШКОЛЬНАЯ ЖИЗНЬ, ПОРТФОЛИО И ГЕЙМИФИКАЦИЯ'),
              _buildSchoolExtraGroup(context, _lifeOptionalTiles),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSchoolExtraGroup(
    BuildContext context,
    List<SchoolTileId> tiles,
  ) {
    final cs = Theme.of(context).colorScheme;
    final activeTiles = ctrl.activeSchoolTiles;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: List.generate(tiles.length, (i) {
          final tile = tiles[i];
          final on = activeTiles.contains(tile);
          return Column(
            children: [
              if (i > 0) Divider(height: 1, color: cs.outlineVariant),
              ListTile(
                leading: Icon(
                  iconForSchoolTile(tile),
                  size: 21,
                  color: on ? cs.primary : cs.onSurfaceVariant,
                ),
                title: Text(
                  tile.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  tile.subtitle,
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Открыть сейчас',
                      icon: Icon(
                        Icons.open_in_new_rounded,
                        size: 17,
                        color: cs.onSurfaceVariant,
                      ),
                      onPressed: () {
                        if (tile == SchoolTileId.finalMarks) {
                          showFinalMarksSummarySheet(context, ctrl);
                        } else if (tile.meshWebUrl != null) {
                          openMeshSectionUrl(
                            context,
                            ctrl,
                            title: tile.title,
                            url: tile.meshWebUrl!,
                          );
                        }
                      },
                    ),
                    Switch(
                      value: on,
                      onChanged: (v) => ctrl.setSchoolTileEnabled(tile, v),
                    ),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

// ============================================================================
// 5. EXPORT & IMPORT SETTINGS TO/FROM JSON FILE (Item #5)
// ============================================================================

class SettingsBackupPage extends StatefulWidget {
  final AppController ctrl;

  const SettingsBackupPage({super.key, required this.ctrl});

  @override
  State<SettingsBackupPage> createState() => _SettingsBackupPageState();
}

class _SettingsBackupPageState extends State<SettingsBackupPage> {
  bool _includeEvents = true;
  bool _includeOlympiads = true;
  bool _includePinned = true;
  bool _busy = false;
  String? _lastStatus;

  Future<void> _export({required bool shareAfter}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _lastStatus = null;
    });
    try {
      final res = await widget.ctrl.exportSettingsToFile(
        includeEvents: _includeEvents,
        includeOlympiads: _includeOlympiads,
        includePinned: _includePinned,
        shareAfter: shareAfter,
      );
      if (!mounted) return;
      final msg = 'Сохранено в ${res.displayPath}';
      setState(() => _lastStatus = msg);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка экспорта: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFromFile() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await NativeBridge.pickTextFile();
      if (picked == null || !mounted) return;

      final bundle = SettingsBackupBundle.parse(picked.content);
      if (!mounted) return;

      var mergeLists = true;
      final hasAnyList = (bundle.customEvents?.isNotEmpty ?? false) ||
          (bundle.trackedOlympiads?.isNotEmpty ?? false) ||
          (bundle.pinnedMaterials?.isNotEmpty ?? false);

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) {
            final cs = Theme.of(ctx).colorScheme;
            final paletteLabel =
                MeshTheme.paletteFor(bundle.settings).label;
            return AlertDialog(
              title: const Text('Импортировать настройки?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Файл: ${picked.name}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      'Тема: $paletteLabel',
                      'Вкладок: ${bundle.settings.navTabs.length}',
                      'Плиток «Школы»: ${bundle.settings.schoolTiles.length}',
                      if (bundle.customEvents != null)
                        'Событий: ${bundle.customEvents!.length}',
                      if (bundle.trackedOlympiads != null)
                        'Олимпиад: ${bundle.trackedOlympiads!.length}',
                      if (bundle.pinnedMaterials != null)
                        'Закреплённых файлов: ${bundle.pinnedMaterials!.length}',
                    ].join('\n'),
                    style:
                        TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                  if (hasAnyList) ...[
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Объединить с текущими списками',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        mergeLists
                            ? 'Сохранит уже добавленные события и файлы'
                            : 'Полностью заменит списки данными из файла',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      value: mergeLists,
                      onChanged: (v) => setDlg(() => mergeLists = v),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Применить'),
                ),
              ],
            );
          },
        ),
      );

      if (confirmed != true || !mounted) return;
      await widget.ctrl.applySettingsBackup(bundle, mergeLists: mergeLists);
      if (!mounted) return;
      final msg = 'Настройки успешно восстановлены из «${picked.name}»';
      setState(() => _lastStatus = msg);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Неверный файл: ${e.message}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка импорта: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Экспорт и импорт',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
        children: [
          const _SectionCap('ЭКСПОРТ НАСТРОЕК В ФАЙЛ'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                  child: Text(
                    'Сохраняет тему, цвета и обводку блоков, нижнюю панель, '
                    'плитки «Школы», нормы аттестации, правила имён файлов и '
                    'выбранные списки в JSON-файл.',
                    style: TextStyle(
                      fontSize: 12.8,
                      height: 1.38,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                CheckboxListTile(
                  dense: true,
                  title: Text(
                    'Личные события (${ctrl.customEvents.length})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  value: _includeEvents,
                  onChanged: (v) => setState(() => _includeEvents = v ?? true),
                ),
                CheckboxListTile(
                  dense: true,
                  title: Text(
                    'Отслеживаемые олимпиады (${ctrl.trackedOlympiads.length})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  value: _includeOlympiads,
                  onChanged: (v) =>
                      setState(() => _includeOlympiads = v ?? true),
                ),
                CheckboxListTile(
                  dense: true,
                  title: Text(
                    'Список закреплённых файлов (${ctrl.pinnedMaterials.length})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  value: _includePinned,
                  onChanged: (v) => setState(() => _includePinned = v ?? true),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton.icon(
                        onPressed:
                            _busy ? null : () => _export(shareAfter: false),
                        icon: const Icon(Icons.save_alt_rounded, size: 19),
                        label: const Text('Сохранить в Загрузки/МЭШап'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed:
                            _busy ? null : () => _export(shareAfter: true),
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: const Text('Экспортировать и поделиться'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const _SectionCap('ИМПОРТ НАСТРОЕК ИЗ ФАЙЛА'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Выберите ранее сохранённый файл MEShUp-settings-*.json. '
                    'Перед применением приложение покажет его содержимое.',
                    style: TextStyle(
                      fontSize: 12.8,
                      height: 1.38,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _importFromFile,
                    icon: const Icon(Icons.file_open_outlined, size: 19),
                    label: const Text('Выбрать файл настроек (.json)'),
                  ),
                ],
              ),
            ),
          ),

          if (_lastStatus != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MeshTheme.markFive.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: MeshTheme.markFive.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                    color: MeshTheme.markFive,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lastStatus!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Безопасность: токен входа mos.ru, cookies, ПИН-код и личные '
                  'оценки никогда не попадают в файл экспорта — им безопасно делиться.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

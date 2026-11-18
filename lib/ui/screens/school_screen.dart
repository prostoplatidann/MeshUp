import 'package:flutter/material.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import 'olympiads_screen.dart';

/// 4th bottom-navigation tab («Школа») matching the official «Дневник МЭШ» app:
/// Moskvenok balance & daily limit, full daily school food menu, school info, and study groups/sections.
class SchoolScreen extends StatelessWidget {
  final AppController ctrl;
  final VoidCallback onOpenSettings;

  const SchoolScreen({
    super.key,
    required this.ctrl,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = ctrl.settings;
    final child = ctrl.activeChild;
    final bal = ctrl.mealBalance;
    final selected = ctrl.selectedDate;
    final iso = MeshDateUtils.toIsoDate(selected);
    final meals = ctrl.mealsForDate(iso);
    final food = s.food;
    final pad = s.compactCards ? 12.0 : 15.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Школа',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ctrl.refreshAll(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
          children: [
            // Official «Дневник МЭШ» dual Moskvenok stat cards: БАЛАНС | ЛИМИТ В БУФЕТЕ
            const _SchoolSectionLabel('ПИТАНИЕ И БАЛАНС «МОСКВЁНОК»'),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: 'БАЛАНС',
                    value: bal != null
                        ? '${bal.balanceRub.toStringAsFixed(bal.balanceRub % 1 == 0 ? 0 : 2)} ₽'
                        : '—',
                    sublabel: bal != null && bal.cardId.isNotEmpty
                        ? 'Л/с ${bal.cardId}'
                        : 'Лицевой счёт',
                    accent: MeshTheme.markFive,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    label: 'ЛИМИТ В БУФЕТЕ',
                    value: bal?.dailyLimitRub != null
                        ? '${bal!.dailyLimitRub!.toStringAsFixed(0)} ₽'
                        : 'Не задан',
                    sublabel: 'В день',
                    accent: cs.primary,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _SchoolSectionLabel(
                    'МЕНЮ НА ${MeshDateUtils.dayMonthGenitive(selected).toUpperCase()}',
                    bottomPadding: 0,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left_rounded, size: 20),
                  onPressed: () =>
                      ctrl.selectDate(selected.subtract(const Duration(days: 1))),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded, size: 20),
                  onPressed: () =>
                      ctrl.selectDate(selected.add(const Duration(days: 1))),
                ),
              ],
            ),
            const SizedBox(height: 6),

            if (meals.isEmpty)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Row(
                    children: [
                      Icon(
                        Icons.restaurant_menu_rounded,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'На выбранную дату комплексы питания не опубликованы',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...meals.map(
                (cx) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _MealComplexCard(
                    complex: cx,
                    breakBadge: _breakLabelFor(cx.kind, food.enabled,
                        food.breakfastBreak, food.lunchBreak, food.snackBreak),
                    padding: pad,
                  ),
                ),
              ),

            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onOpenSettings,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: Text(
                  food.enabled
                      ? 'Настроить перемены для питания (сейчас: завтрак — ${food.breakfastBreak}, обед — ${food.lunchBreak})'
                      : 'Включить показ питания в переменах расписания',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),

            // Olympiads (ВсОШ, МОШ, результаты, награды и личный трекер с уведомлениями)
            const SizedBox(height: 10),
            const _SchoolSectionLabel('ОЛИМПИАДЫ'),
            _OlympiadsHubCard(ctrl: ctrl, padding: pad),

            // School & class information
            if (child != null &&
                (child.schoolName.isNotEmpty ||
                    child.className.isNotEmpty ||
                    s.schoolStaffUrl.trim().isNotEmpty)) ...[
              const SizedBox(height: 10),
              const _SchoolSectionLabel('ОБРАЗОВАТЕЛЬНАЯ ОРГАНИЗАЦИЯ'),
              Card(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.account_balance_rounded,
                              color: cs.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  child.schoolName.isNotEmpty
                                      ? child.schoolName
                                      : 'Школа МЭШ',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  [
                                    if (child.className.isNotEmpty)
                                      'Класс ${child.className}',
                                    if (child.schoolCounty.isNotEmpty)
                                      child.schoolCounty,
                                  ].join(' · '),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (child.schoolPrincipal.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Директор: ${child.schoolPrincipal}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (child.schoolPhone.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Телефон: ${child.schoolPhone}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (s.schoolStaffUrl.trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => launchExternalUrl(
                            context,
                            s.schoolStaffUrl.trim(),
                          ),
                          icon: const Icon(Icons.people_outline_rounded, size: 18),
                          label: const Text('Педагогический состав школы'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            // Extra-curricular sections & groups
            if (child != null && child.sections.isNotEmpty) ...[
              const SizedBox(height: 16),
              const _SchoolSectionLabel('КРУЖКИ И СЕКЦИИ'),
              Card(
                child: Column(
                  children: List.generate(child.sections.length, (i) {
                    final sec = child.sections[i];
                    return Column(
                      children: [
                        if (i > 0) Divider(height: 1, color: cs.outlineVariant),
                        ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.auto_awesome_outlined,
                            size: 19,
                            color: cs.primary,
                          ),
                          title: Text(
                            sec.name,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ],

            if (child != null && child.groups.isNotEmpty) ...[
              const SizedBox(height: 16),
              const _SchoolSectionLabel('УЧЕБНЫЕ ПОДГРУППЫ'),
              Card(
                child: Padding(
                  padding: EdgeInsets.all(pad),
                  child: Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: child.groups
                        .map(
                          (g) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: cs.outline),
                            ),
                            child: Text(
                              g.name,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String? _breakLabelFor(
    String kind,
    bool enabled,
    int bf,
    int ln,
    int sn,
  ) {
    if (!enabled) return null;
    if (kind == 'breakfast' && bf > 0) return '$bf-я перемена';
    if (kind == 'lunch' && ln > 0) return '$ln-я перемена';
    if (kind == 'snack' && sn > 0) return '$sn-я перемена';
    return null;
  }
}

class _SchoolSectionLabel extends StatelessWidget {
  final String text;
  final double bottomPadding;

  const _SchoolSectionLabel(this.text, {this.bottomPadding = 8});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4, 0, 4, bottomPadding),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 0.7,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String sublabel;
  final Color accent;

  const _StatCard({
    required this.label,
    required this.value,
    required this.sublabel,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w800,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: value == '—' || value == 'Не задан'
                    ? cs.onSurfaceVariant
                    : accent,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              sublabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _MealComplexCard extends StatelessWidget {
  final MealComplex complex;
  final String? breakBadge;
  final double padding;

  const _MealComplexCard({
    required this.complex,
    this.breakBadge,
    required this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.restaurant_rounded,
                  size: 18,
                  color: MeshTheme.markFive,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    complex.kindTitle,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (breakBadge != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      breakBadge!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (complex.priceRub > 0)
                  Text(
                    '${complex.priceRub.toStringAsFixed(complex.priceRub % 1 == 0 ? 0 : 2)} ₽',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: MeshTheme.markFive,
                    ),
                  ),
              ],
            ),
            if (complex.calories > 0) ...[
              const SizedBox(height: 3),
              Text(
                '${complex.name} · ${complex.calories} ккал',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 10),
            ...complex.dishes.map(
              (d) => Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('• ', style: TextStyle(color: cs.onSurfaceVariant)),
                    Expanded(
                      child: Text(
                        d.name,
                        style: const TextStyle(fontSize: 13.5, height: 1.3),
                      ),
                    ),
                    if (d.displayWeight.isNotEmpty || d.calories > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          [
                            if (d.displayWeight.isNotEmpty) d.displayWeight,
                            if (d.calories > 0) '${d.calories} ккал',
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OlympiadsHubCard extends StatelessWidget {
  final AppController ctrl;
  final double padding;

  const _OlympiadsHubCard({
    required this.ctrl,
    required this.padding,
  });

  void _openTab(BuildContext context, int tab) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OlympiadsScreen(ctrl: ctrl, initialTab: tab),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final snap = ctrl.olympiads;
    final now = DateTime.now();
    final ongoing = snap.ongoingContests(now: now);
    final upcoming = snap.upcomingContests(now: now);
    final tracked = ctrl.activeTrackedOlympiads;
    final results = snap.buildUnifiedResults(now: now);
    final pendingCount = results.where((r) => r.isPendingReview).length;
    final diplomas = snap.diplomaCount;

    final summaryParts = <String>[
      if (ongoing.isNotEmpty) 'Идёт сейчас: ${ongoing.length}',
      if (tracked.isNotEmpty) 'Отслеживаю: ${tracked.length}',
      if (results.isNotEmpty) 'Результаты: ${results.length}',
      if (diplomas > 0) MeshDateUtils.pluralAwards(diplomas),
    ];

    String? previewLine;
    Color previewColor = cs.primary;
    if (ongoing.isNotEmpty) {
      previewLine = 'Уже идёт: ${ongoing.first.contestName}';
      previewColor = MeshTheme.markFive;
    } else if (tracked.isNotEmpty) {
      final first = tracked.first;
      final when = first.countdownLabel(now: now);
      previewLine = '${when.isNotEmpty ? '$when: ' : ''}${first.title}';
    } else if (upcoming.isNotEmpty) {
      final first = upcoming.first;
      final range = first.dateRangeLabel;
      previewLine =
          'Ближайшая${range.isNotEmpty ? ' ($range)' : ''}: ${first.contestName}';
    } else if (pendingCount > 0) {
      previewLine =
          'На проверке: ${results.firstWhere((r) => r.isPendingReview).title}';
      previewColor = MeshTheme.markThree;
    }

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openTab(context, 0),
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.emoji_events_rounded,
                      color: cs.primary,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Олимпиады и результаты',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          summaryParts.isNotEmpty
                              ? summaryParts.join(' · ')
                              : 'ВсОШ, МОШ, баллы по турам, награды и свои напоминания',
                          style: TextStyle(
                            fontSize: 12.2,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
              if (previewLine != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
                  decoration: BoxDecoration(
                    color: previewColor.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: previewColor.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Text(
                    previewLine,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _HubShortcutChip(
                    icon: Icons.event_available_rounded,
                    label: 'Актуальные',
                    onTap: () => _openTab(context, 0),
                  ),
                  _HubShortcutChip(
                    icon: Icons.leaderboard_outlined,
                    label: results.isNotEmpty
                        ? 'Результаты (${results.length})'
                        : 'Результаты',
                    onTap: () => _openTab(context, 1),
                  ),
                  if (diplomas > 0)
                    _HubShortcutChip(
                      icon: Icons.workspace_premium_outlined,
                      label: 'Награды ($diplomas)',
                      onTap: () => _openTab(context, 2),
                    ),
                  _HubShortcutChip(
                    icon: Icons.add_alert_outlined,
                    label: '+ Своя',
                    onTap: () => showTrackedOlympiadEditorSheet(context, ctrl),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HubShortcutChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _HubShortcutChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9.5, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cs.outline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14.5, color: cs.primary),
              const SizedBox(width: 5),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import '../../features/frog_guide/target.dart';
import 'package:flutter/foundation.dart' show listEquals;
import '../../features/olympiad_library/library_screen.dart' show openOlympiadLibrary;
import 'shortcut_placement_editor.dart';
import 'package:flutter/material.dart';
import '../studio/studio_host.dart';
import '../studio/studio_block.dart';
import '../studio/studio_pick.dart';
import 'native_sections.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import '../widgets/cdz_browser_sheet.dart';
import 'olympiads_screen.dart';

enum _SchoolTone {
  amber(0xff994900, 0xffffbf63),
  mint(0xff006957, 0xff67e4bd),
  violet(0xff6542b0, 0xffc7a6ff),
  blue(0xff205cb0, 0xff8fc2ff);

  const _SchoolTone(this.light, this.dark);
  final int light, dark;
  Color ink(ColorScheme cs) =>
      Color(cs.brightness == Brightness.dark ? dark : light);
  Color fill(ColorScheme cs, [double opacity = .09]) =>
      Color.alphaBlend(ink(cs).withValues(alpha: opacity), cs.surface);
}

IconData iconForSchoolTile(SchoolTileId tile) {
  switch (tile) {
    case SchoolTileId.nutritionToday:
      return Icons.restaurant_rounded;
    case SchoolTileId.importantToday:
      return Icons.notifications_active_outlined;
    case SchoolTileId.quickAccess:
      return Icons.bolt_rounded;
    case SchoolTileId.moskvenokBalance:
      return Icons.account_balance_wallet_outlined;
    case SchoolTileId.foodMenu:
      return Icons.restaurant_menu_rounded;
    case SchoolTileId.olympiads:
      return Icons.emoji_events_rounded;
    case SchoolTileId.schoolInfo:
      return Icons.account_balance_rounded;
    case SchoolTileId.sections:
      return Icons.auto_awesome_outlined;
    case SchoolTileId.subgroups:
      return Icons.groups_2_outlined;
    case SchoolTileId.classRating:
      return Icons.leaderboard_rounded;
    case SchoolTileId.finalMarks:
      return Icons.verified_outlined;
    case SchoolTileId.testAndExams:
      return Icons.fact_check_outlined;
    case SchoolTileId.projectWorks:
      return Icons.workspaces_outline;
    case SchoolTileId.academicDebts:
      return Icons.warning_amber_rounded;
    case SchoolTileId.subjectPrograms:
      return Icons.menu_book_rounded;
    case SchoolTileId.bookFund:
      return Icons.collections_bookmark_outlined;
    case SchoolTileId.studentPortfolio:
      return Icons.folder_special_outlined;
    case SchoolTileId.gamification:
      return Icons.sports_esports_outlined;
    case SchoolTileId.schoolNews:
      return Icons.newspaper_rounded;
    case SchoolTileId.schoolEvents:
      return Icons.celebration_outlined;
    case SchoolTileId.yearCalendar:
      return Icons.date_range_rounded;
    case SchoolTileId.meshHelp:
      return Icons.help_outline_rounded;
  }
}

/// Interactive bottom sheet to reorder, hide, and add tiles on the «Школа» tab.
Future<void> showSchoolTilesCustomizerSheet(
  BuildContext context,
  AppController ctrl,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => ListenableBuilder(
      listenable: ctrl,
      builder: (ctx, _) {
        final cs = Theme.of(ctx).colorScheme;
        final active = ctrl.activeSchoolTiles;
        final hiddenSchool = SchoolTileId.values
            .where((t) => !t.isOptionalMeshExtra && !active.contains(t))
            .toList();
        final hiddenExtras = SchoolTileId.values
            .where((t) => t.isOptionalMeshExtra && !active.contains(t))
            .toList();

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.84,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Настроить Школу',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: cs.outline),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: ctrl.resetSchoolTiles,
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('Сбросить к минимуму'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'АКТИВНЫЕ БЛОКИ (ПЕРЕТАЩИТЕ ЗА ЗНАЧОК ≡)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (active.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            'Все блоки скрыты. Добавьте нужные разделы ниже.',
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: ReorderableListView.builder(
                          shrinkWrap: true,
                          buildDefaultDragHandles: false,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: active.length,
                          onReorder: ctrl.reorderSchoolTiles,
                          itemBuilder: (_, i) {
                            final tile = active[i];
                            return ListTile(
                              key: ValueKey('active_${tile.name}'),
                              dense: true,
                              leading: Icon(
                                iconForSchoolTile(tile),
                                size: 20,
                                color: cs.primary,
                              ),
                              title: Text(
                                tile.title,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                tile.isOptionalMeshExtra
                                    ? 'Доп. раздел МЭШ · ${tile.subtitle}'
                                    : tile.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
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
                                    tooltip: tile.isOptionalMeshExtra
                                        ? 'Настроить размещение'
                                        : 'Скрыть блок',
                                    icon: Icon(
                                      Icons.remove_circle_outline_rounded,
                                      size: 19,
                                      color: cs.error,
                                    ),
                                    onPressed: () => tile.isOptionalMeshExtra
                                        ? chooseShortcutPlacement(ctx, ctrl, tile)
                                        : ctrl.setSchoolTileEnabled(tile, false),
                                  ),
                                  ReorderableDragStartListener(
                                    index: i,
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: Icon(
                                        Icons.drag_handle_rounded,
                                        size: 20,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    if (hiddenSchool.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Text(
                        'БЛОКИ ШКОЛЫ',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: List.generate(hiddenSchool.length, (i) {
                            final tile = hiddenSchool[i];
                            return Column(
                              children: [
                                if (i > 0)
                                  Divider(height: 1, color: cs.outlineVariant),
                                ListTile(
                                  dense: true,
                                  leading: Icon(
                                    iconForSchoolTile(tile),
                                    size: 20,
                                    color: cs.onSurfaceVariant,
                                  ),
                                  title: Text(
                                    tile.title,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    tile.subtitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Добавить блок',
                                    icon: Icon(
                                      Icons.add_circle_outline_rounded,
                                      color: cs.primary,
                                    ),
                                    onPressed: () =>
                                        ctrl.setSchoolTileEnabled(tile, true),
                                  ),
                                ),
                              ],
                            );
                          }),
                        ),
                      ),
                    ],
                    if (hiddenExtras.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Text(
                        'ДОПОЛНИТЕЛЬНЫЕ РАЗДЕЛЫ МЭШ (ПО УМОЛЧАНИЮ ВЫКЛ.)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: List.generate(hiddenExtras.length, (i) {
                            final tile = hiddenExtras[i];
                            return Column(
                              children: [
                                if (i > 0)
                                  Divider(height: 1, color: cs.outlineVariant),
                                ListTile(
                                  onTap: () =>
                                      openNativeSection(ctx, ctrl, tile),
                                  dense: true,
                                  leading: Icon(
                                    iconForSchoolTile(tile),
                                    size: 20,
                                    color: cs.onSurfaceVariant,
                                  ),
                                  title: Text(
                                    tile.title,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    tile.subtitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Выбрать размещение',
                                    icon: Icon(
                                      Icons.add_circle_outline_rounded,
                                      color: cs.primary,
                                    ),
                                    onPressed: () =>
                                        chooseShortcutPlacement(ctx, ctrl, tile),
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
              ),
            ],
          ),
        );
      },
    ),
  );
}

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
    final food = s.food;
    final pad = s.compactCards ? 12.0 : 15.0;

    final tiles = ctrl.activeSchoolTiles;
    final tileWidgets = <Widget>[
      if (listEquals(tiles, AppSettings.defaultSchoolTiles))
        _OlympiadsHubCard(ctrl: ctrl, padding: pad),
    ];

    for (final tile in tiles) {
      final built = _buildTileSection(
        context,
        tile: tile,
        cs: cs,
        s: s,
        child: child,
        bal: bal,
        food: food,
        pad: pad,
      );
      if (built != null) {
        if (tileWidgets.isNotEmpty) {
          tileWidgets.add(const SizedBox(height: 16));
        }
        tileWidgets.add(built);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: ChromeTitle(ctrl, 'school', 'Школа',
            style: const TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Настроить Школу',
            icon: const Icon(Icons.dashboard_customize_outlined),
            onPressed: () => showSchoolTilesCustomizerSheet(context, ctrl),
          ),
          IconButton(
            tooltip: 'Обновить',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
          ),
        ],
      ),
      body: StudioHost(ctrl:ctrl,area:'school',child:RefreshIndicator(
        onRefresh: () => ctrl.refreshAll(),
        child: FrogScrollRail('school.',builder:(scroll)=>ListView(controller:scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
          children: [
            if (tileWidgets.isEmpty) ...[
              const SizedBox(height: 56),
              Icon(
                Icons.dashboard_customize_outlined,
                size: 48,
                color: cs.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 12),
              const Text(
                'Во вкладке «Школа» нет активных плиток',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: FilledButton.tonalIcon(
                  onPressed: () =>
                      showSchoolTilesCustomizerSheet(context, ctrl),
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('Настроить Школу'),
                ),
              ),
            ] else
              ...tileWidgets,
            NativeWebFallbackFooter(
                ctrl: ctrl,
                url: 'https://school.mos.ru/diary/school/about-school')
          ],
        )),
      )),
    );
  }

  Widget _foodMenu(FoodSettings food, double pad) {
    final selected = ctrl.selectedDate;
    final iso = MeshDateUtils.toIsoDate(selected);
    final meals = ctrl.mealsForDate(iso);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              onPressed: () => ctrl
                  .selectDate(selected.subtract(const Duration(days: 1))),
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
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('На этот день меню пока нет.'),
            ),
          ),
        ...meals.map(
          (cx) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _MealComplexCard(
              complex: cx,
              breakBadge: _breakLabelFor(
                cx.kind,
                food.enabled,
                food.breakfastBreak,
                food.lunchBreak,
                food.snackBreak,
              ),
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
      ],
    );
  }

  Widget? _buildTileSection(
    BuildContext context, {
    required SchoolTileId tile,
    required ColorScheme cs,
    required AppSettings s,
    required ChildAccount? child,
    required MealBalance? bal,
    required FoodSettings food,
    required double pad,
  }) {
    switch (tile) {
      case SchoolTileId.nutritionToday:
        return _buildNutritionToday(context, cs, bal, food, pad);
      case SchoolTileId.importantToday:
        return _buildImportantToday(context, cs, pad);
      case SchoolTileId.quickAccess:
        return _buildQuickAccess(context, cs, child, s, pad);
      case SchoolTileId.moskvenokBalance:
        if (bal == null) return null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SchoolSectionLabel('ПИТАНИЕ И БАЛАНС «МОСКВЁНОК»'),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: 'БАЛАНС',
                    value:
                        '${bal.balanceRub.toStringAsFixed(bal.balanceRub % 1 == 0 ? 0 : 2)} ₽',
                    sublabel: bal.cardId.isNotEmpty
                        ? 'Л/с ${bal.cardId}'
                        : 'Лицевой счёт',
                    accent: MeshTheme.markFive,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    label: 'ЛИМИТ В БУФЕТЕ',
                    value: bal.dailyLimitRub != null
                        ? '${bal.dailyLimitRub!.toStringAsFixed(0)} ₽'
                        : 'Не задан',
                    sublabel: 'В день',
                    accent: cs.primary,
                  ),
                ),
              ],
            ),
          ],
        );

      case SchoolTileId.foodMenu:
        return ListenableBuilder(
          listenable: ctrl.dateChanges,
          builder: (context, _) => _foodMenu(food, pad),
        );

      case SchoolTileId.olympiads:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SchoolSectionLabel('ОЛИМПИАДЫ'),
            _OlympiadsHubCard(ctrl: ctrl, padding: pad),
          ],
        );

      case SchoolTileId.schoolInfo:
        if (child == null ||
            (child.schoolName.isEmpty &&
                child.className.isEmpty &&
                s.schoolStaffUrl.trim().isEmpty)) {
          return null;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SchoolSectionLabel('ОБРАЗОВАТЕЛЬНАЯ ОРГАНИЗАЦИЯ'),
            StudioBlock(
              id: 'school-information',
              label: 'Образовательная организация',
              role: 'schoolTile',
              builder: (bg) => Card(
                color: bg,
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
                                StudioText(
                                  'name',
                                  child.schoolName.isNotEmpty
                                      ? child.schoolName
                                      : 'Школа МЭШ',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                StudioText(
                                  'details',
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
                        StudioText(
                          'principal',
                          'Директор: ${child.schoolPrincipal}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (child.schoolPhone.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        StudioText(
                          'phone',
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
                          icon: const Icon(
                            Icons.people_outline_rounded,
                            size: 18,
                          ),
                          label: const StudioText(
                            'staff',
                            'Педагогический состав школы',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        );

      case SchoolTileId.sections:
        if (child == null || child.sections.isEmpty) return null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SchoolSectionLabel('КРУЖКИ И СЕКЦИИ'),
            StudioBlock(
              id: 'student-sections',
              label: 'Кружки и секции',
              role: 'schoolTile',
              builder: (bg) => Card(
                color: bg,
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
                          title: StudioText(
                            'section-${InteractionStyle.elementKey(sec.name)}',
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
            ),
          ],
        );

      case SchoolTileId.subgroups:
        if (child == null || child.groups.isEmpty) return null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SchoolSectionLabel('УЧЕБНЫЕ ПОДГРУППЫ'),
            StudioBlock(
              id: 'student-subgroups',
              label: 'Учебные подгруппы',
              role: 'schoolTile',
              builder: (bg) => Card(
                color: bg,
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
                            child: StudioText(
                              'group-${InteractionStyle.elementKey(g.name)}',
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
            ),
          ],
        );

      default:
        final url = tile.meshWebUrl;
        if (url == null) return null;
        return StudioBlock(id:tile.name,role:'shortcut',label:tile.title,open:()=>openNativeSection(context,ctrl,tile),builder:(bg)=>Card(color:bg,
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding:
                EdgeInsets.symmetric(horizontal: pad, vertical: 4),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                iconForSchoolTile(tile),
                color: cs.primary,
                size: 20,
              ),
            ),
            title: StudioText('title',
              tile.title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            subtitle: StudioText('subtitle',
              tile.subtitle,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            trailing:
                Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
            onTap: () => openNativeSection(context, ctrl, tile),
          ),
        ));
    }
  }

  String _formatRub(double value) =>
      '${value.toStringAsFixed(value % 1 == 0 ? 0 : 2)} ₽';

  void _openOlympiads(BuildContext context, {int initialTab = 0}) {
    FrogScope.act(context,'olympiads.open');
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings:const RouteSettings(name:FrogRoutes.olympiads),
        builder: (_) => OlympiadsScreen(ctrl: ctrl, initialTab: initialTab),
      ),
    );
  }

  Widget? _buildNutritionToday(
    BuildContext context,
    ColorScheme cs,
    MealBalance? bal,
    FoodSettings food,
    double pad,
  ) {
    final today = MeshDateUtils.dateOnly(DateTime.now());
    final iso = MeshDateUtils.toIsoDate(today);
    final meals = ctrl.mealsForDate(iso);
    if (bal == null && meals.isEmpty) return null;

    final balanceText = bal == null ? null : _formatRub(bal.balanceRub);
    final limit = bal?.dailyLimitRub;
    void open() => _showNutritionDetailsSheet(
      context,
      date: today,
      bal: bal,
      meals: meals,
      food: food,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SchoolSectionLabel('ПИТАНИЕ СЕГОДНЯ'),
        StudioBlock(
          id: 'nutrition-today',
          label: 'Питание сегодня',
          role: 'schoolTile',
          open: open,
          builder: (bg) => Card(
            color: bg ?? _SchoolTone.mint.fill(cs),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: open,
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
                            color: _SchoolTone.mint.fill(cs, .19),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.restaurant_rounded,
                            color: _SchoolTone.mint.ink(cs),
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: bal != null
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    StudioText(
                                      'balance-label',
                                      'Баланс «Москвёнок»',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    StudioText(
                                      'balance',
                                      balanceText!,
                                      style: const TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w800,
                                        color: MeshTheme.markFive,
                                      ),
                                    ),
                                    if (limit != null)
                                      StudioText(
                                        'limit',
                                        'Дневной лимит ${_formatRub(limit)}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const StudioText(
                                      'menu-label',
                                      'Меню на сегодня',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    StudioText(
                                      'date',
                                      MeshDateUtils.dayMonthGenitive(today),
                                      style: TextStyle(
                                        fontSize: 12,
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
                    if (meals.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      StudioText(
                        'meals',
                        meals
                            .map(
                              (meal) => meal.priceRub > 0
                                  ? '${meal.kindTitle} ${_formatRub(meal.priceRub)}'
                                  : meal.kindTitle,
                            )
                            .join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showNutritionDetailsSheet(
    BuildContext context, {
    required DateTime date,
    required MealBalance? bal,
    required List<MealComplex> meals,
    required FoodSettings food,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final pad = ctrl.settings.compactCards ? 12.0 : 15.0;
        final dateLabel = MeshDateUtils.dayMonthGenitive(date);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.82,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Питание на $dateLabel',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Закрыть',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: cs.outline),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                  children: [
                    if (bal != null) ...[
                      Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              label: 'БАЛАНС',
                              value: _formatRub(bal.balanceRub),
                              sublabel: bal.cardId.isNotEmpty
                                  ? 'Л/с ${bal.cardId}'
                                  : 'Лицевой счёт',
                              accent: MeshTheme.markFive,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatCard(
                              label: 'ЛИМИТ В БУФЕТЕ',
                              value: bal.dailyLimitRub != null
                                  ? _formatRub(bal.dailyLimitRub!)
                                  : 'Не задан',
                              sublabel: 'В день',
                              accent: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (meals.isEmpty)
                      Card(
                        child: Padding(
                          padding: EdgeInsets.all(pad),
                          child: Text(
                            'На эту дату комплексы питания не опубликованы',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      ...meals.map(
                        (cx) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _MealComplexCard(
                            complex: cx,
                            breakBadge: _breakLabelFor(
                              cx.kind,
                              food.enabled,
                              food.breakfastBreak,
                              food.lunchBreak,
                              food.snackBreak,
                            ),
                            padding: pad,
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          onOpenSettings();
                        },
                        icon: const Icon(Icons.tune_rounded, size: 16),
                        label: const Text('Настроить перемены питания'),
                      ),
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

  Widget? _buildImportantToday(
    BuildContext context,
    ColorScheme cs,
    double pad,
  ) {
    final now = DateTime.now();
    final snap = ctrl.olympiads;
    final ongoing = snap.ongoingContests(now: now);
    final tracked = ctrl.activeTrackedOlympiads;
    final scores = snap.buildUnifiedResults(now: now);
    final early = scores
        .where((r) => r.score != null && r.meshResult?.finalResult == false)
        .firstOrNull;
    final pending = scores
        .where((r) => r.isPendingReview && r.score == null)
        .toList();
    final upcoming = snap.upcomingContests(now: now);

    final lines = <({IconData icon, String text, Color color})>[];
    if (early != null) {
      lines.add((
        icon: Icons.assessment_outlined,
        text: 'Предварительно · ${early.scoreLabel} · ${early.title}',
        color: cs.primary,
      ));
    }
    if (ongoing.isNotEmpty) {
      lines.add((
        icon: Icons.play_circle_outline_rounded,
        text: 'Идёт сейчас: ${ongoing.first.contestName}',
        color: MeshTheme.markFive,
      ));
    }
    if (lines.length < 2 && tracked.isNotEmpty) {
      final first = tracked.first;
      final when = first.countdownLabel(now: now);
      lines.add((
        icon: Icons.event_available_rounded,
        text: [if (when.isNotEmpty) when, first.title].join(': '),
        color: cs.primary,
      ));
    }
    if (lines.length < 2 && pending.isNotEmpty) {
      lines.add((
        icon: Icons.hourglass_top_rounded,
        text: 'На проверке: ${pending.first.title}',
        color: MeshTheme.markThree,
      ));
    }
    if (lines.isEmpty && upcoming.isNotEmpty) {
      lines.add((
        icon: Icons.emoji_events_rounded,
        text: 'Ближайшая олимпиада: ${upcoming.first.contestName}',
        color: cs.primary,
      ));
    }
    if (lines.isEmpty) return null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SchoolSectionLabel('ВАЖНОЕ'),
        StudioBlock(
          id: 'important-today',
          label: 'Важное',
          role: 'schoolTile',
          open: () => _openOlympiads(context),
          builder: (bg) => Card(
            color: bg ?? _SchoolTone.violet.fill(cs),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openOlympiads(context),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: pad,
                  vertical: pad * 0.75,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < lines.length; i++) ...[
                      if (i > 0) ...[
                        const SizedBox(height: 8),
                        Divider(height: 1, color: cs.outlineVariant),
                        const SizedBox(height: 8),
                      ],
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(lines[i].icon, size: 18, color: lines[i].color),
                          const SizedBox(width: 10),
                          Expanded(
                            child: StudioText(
                              'line-${lines[i].icon.codePoint}',
                              lines[i].text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget? _buildQuickAccess(
    BuildContext context,
    ColorScheme cs,
    ChildAccount? child,
    AppSettings s,
    double pad,
  ) {
    final rows = <Widget>[
      if (!listEquals(ctrl.activeSchoolTiles, AppSettings.defaultSchoolTiles) &&
          !ctrl.activeSchoolTiles.contains(SchoolTileId.olympiads))
        FrogTarget('school.olympiads', child: _QuickAccessRow(
          icon: Icons.emoji_events_rounded,
          title: 'Олимпиады',
          subtitle: 'Каталог, результаты и трекер',
          onTap: () => _openOlympiads(context),
        )),
    ];

    final hasSchoolInfo =
        child != null &&
        [
          child.schoolName,
          child.className,
          child.schoolPhone,
          child.schoolPrincipal,
          s.schoolStaffUrl,
        ].any((value) => value.trim().isNotEmpty);
    if (hasSchoolInfo) {
      final c = child;
      final parts = <String>[
        if (c.schoolName.trim().isNotEmpty) c.schoolName.trim(),
        if (c.className.trim().isNotEmpty) 'Класс ${c.className.trim()}',
        if (c.schoolPhone.trim().isNotEmpty) c.schoolPhone.trim(),
      ];
      rows.add(
        _QuickAccessRow(
          icon: Icons.account_balance_rounded,
          title: 'О школе',
          subtitle: parts.isNotEmpty
              ? parts.join(' · ')
              : 'Контакты и педагогический состав',
          onTap: () => _showSchoolInfoSheet(context, s, c),
        ),
      );
    }
    rows.add(
      _QuickAccessRow(
        icon: Icons.date_range_rounded,
        title: 'Календарь учебного года',
        subtitle: 'Каникулы, периоды и праздники',
        onTap: () =>
            openNativeSection(context, ctrl, SchoolTileId.yearCalendar),
      ),
    );
    if (rows.isEmpty) return null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SchoolSectionLabel('БЫСТРЫЙ ДОСТУП'),
        StudioBlock(
          id: 'quick-access',
          label: 'Быстрый доступ',
          role: 'schoolTile',
          builder: (bg) => Card(
            color: bg ?? _SchoolTone.blue.fill(cs),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: cs.outlineVariant),
                  rows[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showSchoolInfoSheet(
    BuildContext context,
    AppSettings s,
    ChildAccount? child,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final staffUrl = s.schoolStaffUrl.trim();
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'О школе',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Закрыть',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (child != null) ...[
                Text(
                  child.schoolName.isNotEmpty
                      ? child.schoolName
                      : 'Школа МЭШ',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (child.className.isNotEmpty ||
                    child.schoolCounty.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (child.className.isNotEmpty)
                        'Класс ${child.className}',
                      if (child.schoolCounty.isNotEmpty) child.schoolCounty,
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
                if (child.schoolPrincipal.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Директор: ${child.schoolPrincipal}',
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
                if (child.schoolPhone.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Телефон: ${child.schoolPhone}',
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ] else
                Text(
                  'Данные о школе пока не загружены',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              if (staffUrl.isNotEmpty) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => launchExternalUrl(ctx, staffUrl),
                  icon: const Icon(Icons.people_outline_rounded, size: 18),
                  label: const Text('Педагогический состав школы'),
                ),
              ],
            ],
          ),
        );
      },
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
      child: StudioChromeText.auto(
        context,
        'school-section',
        text,
        groupLabel: 'Все заголовки разделов в Школе',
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

class _QuickAccessRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickAccessRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tone = icon == Icons.date_range_rounded
        ? _SchoolTone.violet
        : icon == Icons.emoji_events_rounded
        ? _SchoolTone.amber
        : _SchoolTone.blue;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: tone.fill(cs, .17),
        child: Icon(icon, size: 20, color: tone.ink(cs)),
      ),
      title: StudioText(
        'row-${InteractionStyle.elementKey(title)}-title',
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      subtitle: StudioText(
        'row-${InteractionStyle.elementKey(title)}-subtitle',
        subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
      onTap: onTap,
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
    return StudioBlock(
      id: 'stat-${InteractionStyle.elementKey(label)}',
      role: 'schoolStat',
      label: label,
      builder: (bg) => Card(
        color: bg,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StudioText(
                'label',
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 0.6,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              StudioText(
                'value',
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
              StudioText(
                'sublabel',
                sublabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
            ],
          ),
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
    return StudioBlock(
      id: 'meal-${InteractionStyle.elementKey(complex.id)}',
      role: 'meal',
      label: complex.kindTitle,
      builder: (bg) => Card(
        color: bg,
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
                    child: StudioText(
                      'title',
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
                      child: StudioText(
                        'break',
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
                    StudioText(
                      'price',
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
                StudioText(
                  'calories',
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
                        child: StudioText(
                          'dish-${InteractionStyle.elementKey('${d.category}/${d.name}')}-name',
                          d.name,
                          style: const TextStyle(fontSize: 13.5, height: 1.3),
                        ),
                      ),
                      if (d.displayWeight.isNotEmpty || d.calories > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: StudioText(
                            'dish-${InteractionStyle.elementKey('${d.category}/${d.name}')}-portion',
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
      ),
    );
  }
}

class _OlympiadsHubCard extends StatelessWidget {
  final AppController ctrl;
  final double padding;

  const _OlympiadsHubCard({required this.ctrl, required this.padding});

  void _openTab(BuildContext context, int tab) {
    FrogScope.act(context,'olympiads.open');
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings:const RouteSettings(name:FrogRoutes.olympiads),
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
      if (upcoming.isNotEmpty) 'Скоро: ${upcoming.length}',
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

    return StudioBlock(
      id: 'olympiads-hub',
      role: 'olympiads',
      label: 'Олимпиады и результаты',
      open: () => _openTab(context, 0),
      builder: (bg) => Card(
        color: bg ?? (_SchoolTone.amber.fill(cs)),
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
                    FrogTarget('school.olympiads', child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _SchoolTone.amber.fill(cs, .19),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.emoji_events_rounded,
                        color: _SchoolTone.amber.ink(cs),
                        size: 21,
                      ),
                    )),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const StudioText(
                            'title',
                            'Олимпиады и результаты',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          StudioText(
                            'summary',
                            summaryParts.isNotEmpty ? summaryParts.join(' · ') : 'ВсОШ, МОШ, баллы по турам, награды и свои напоминания',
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7.5,
                    ),
                    decoration: BoxDecoration(
                      color: previewColor.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: previewColor.withValues(alpha: 0.28),
                      ),
                    ),
                    child: StudioText(
                      'preview',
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
                      id: 'catalogue',
                      icon: Icons.search_rounded,
                      label: 'Каталог',
                      onTap: () => openOlympiadLibrary(context, ctrl),
                    ),
                    _HubShortcutChip(
                      id: 'results',
                      icon: Icons.leaderboard_outlined,
                      label: results.isNotEmpty
                          ? 'Результаты (${results.length})'
                          : 'Результаты',
                      onTap: () => _openTab(context, 1),
                    ),
                    _HubShortcutChip(
                      id: 'add',
                      icon: Icons.add_alert_outlined,
                      label: 'Добавить',
                      onTap: () =>
                          showTrackedOlympiadEditorSheet(context, ctrl),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HubShortcutChip extends StatelessWidget {
  final String id;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _HubShortcutChip({
    required this.id,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tone = icon == Icons.search_rounded
        ? _SchoolTone.blue
        : icon == Icons.leaderboard_outlined
        ? _SchoolTone.violet
        : _SchoolTone.mint;
    return StudioBlock(
      id: 'olympiads-hub-$id',
      role: 'olympiadsShortcut',
      label: label,
      open: onTap,
      builder: (bg) => Material(
        color: bg ?? (tone.fill(cs, .13)),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9.5, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tone.ink(cs).withValues(alpha: .25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14.5, color: tone.ink(cs)),
                const SizedBox(width: 5),
                StudioText(
                  'label',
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
      ),
    );
  }
}

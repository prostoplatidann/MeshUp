import '../../features/frog_guide/target.dart';
import '../../features/frog_guide/companion/events.dart';
import '../../features/frog_guide/companion/lane.dart';
import '../../features/local_reader/reader.dart';
import 'diary_guide.dart';
import '../widgets/section_fade.dart';
import '../studio/studio_pick.dart';
import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/services/app_diagnostics.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import 'custom_events_screen.dart';
import 'homeworks_screen.dart';
import 'marks_screen.dart';
import 'schedule_screen.dart';
import 'school_screen.dart';
import 'settings_screen.dart';

/// Shared metadata for every customizable bottom navigation tab.
({String label, String description, IconData icon, IconData selectedIcon})
    navTabMeta(NavTabId id) {
  switch (id) {
    case NavTabId.schedule:
      return (
        label: 'Расписание',
        description: 'Уроки, перемены, внеурочные и личные события',
        icon: Icons.calendar_today_outlined,
        selectedIcon: Icons.calendar_today_rounded,
      );
    case NavTabId.homeworks:
      return (
        label: 'Задания',
        description: 'Актуальные ДЗ на сегодня и вперёд, ЦДЗ и файлы',
        icon: Icons.assignment_outlined,
        selectedIcon: Icons.assignment_rounded,
      );
    case NavTabId.marks:
      return (
        label: 'Оценки',
        description: 'Предметы, средний балл, цель и виртуальный калькулятор',
        icon: Icons.star_border_rounded,
        selectedIcon: Icons.star_rounded,
      );
    case NavTabId.events:
      return (
        label: 'События',
        description: 'Свои кружки, репетиторы, расписание и напоминания',
        icon: Icons.event_note_outlined,
        selectedIcon: Icons.event_note_rounded,
      );
    case NavTabId.school:
      return (
        label: 'Школа',
        description: 'Олимпиады, календарь и питание',
        icon: Icons.school_outlined,
        selectedIcon: Icons.school_rounded,
      );
    case NavTabId.reader:
      return (
        label: 'Читалка',
        description: 'Русская классика, свои книги, закладки и чтение офлайн',
        icon: Icons.auto_stories_outlined,
        selectedIcon: Icons.auto_stories_rounded,
      );
    case NavTabId.profile:
      return (
        label: 'Профиль',
        description: 'Ученик, кастомизация, код-пароль и все настройки',
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
      );
  }
}

/// Dynamic navigation shell matching «Дневник МЭШ» by default and fully
/// customizable by the user (add, remove, and reorder bottom tabs).
class HomeShell extends StatefulWidget {
  final AppController ctrl;

  const HomeShell({super.key, required this.ctrl});

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  NavTabId _activeTab = NavTabId.schedule;
  int _tabPulse = 0;
  int _nextTabPulse = 0;

  bool _checkedGuide = false;

  void openDestination(NavTabId target) {
    Navigator.of(context).popUntil((r)=>r.isFirst);
    _openTabOrPush(target);
  }

  void _openTabOrPush(NavTabId target) {
    final tabs = widget.ctrl.activeNavTabs;
    FrogScope.act(context,'navigation.${target.name}');
    if (tabs.contains(target)) {
      if (_activeTab != target) {
        AppDiagnostics.instance.recordTab(target);
        setState(() { _activeTab = target; _tabPulse = ++_nextTabPulse; });
      }
      return;
    }
    // Tab was removed from bottom bar by user — open cleanly as a pushed screen
    AppDiagnostics.instance.recordTab(target);
    final openedPulse = ++_nextTabPulse;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: FrogRoutes.tabRoute(target.name)),
        builder: (_) => ListenableBuilder(listenable: widget.ctrl,
          builder: (context,_)=>FrogArea(
            visible: true, tabPulse: openedPulse,
            child: _frogTab(target, embedded: false))),
      ),
    );
  }

  Widget _frogTab(NavTabId id, {bool embedded = true}) {
    final screen = _buildScreenFor(id, embedded: embedded);
    // The local reader owns its own catalog/reading surface, never two actors.
    if (id == NavTabId.reader) return screen;
    final place = switch(id) {
      NavTabId.schedule => FrogPlace.schedule,
      NavTabId.marks => FrogPlace.grades,
      NavTabId.homeworks => FrogPlace.homework,
      NavTabId.events => FrogPlace.events,
      NavTabId.school => FrogPlace.school,
      NavTabId.profile => FrogPlace.profile,
      NavTabId.reader => FrogPlace.reader,
    };
    final hasNoHeader = const {NavTabId.events, NavTabId.school,
      NavTabId.profile}.contains(id);
    return FrogRoamingBody(
      ctrl: widget.ctrl, place: place,
      atTop: const {NavTabId.marks, NavTabId.events,
        NavTabId.profile}.contains(id),
      ownCaption: hasNoHeader, staticFallback: hasNoHeader, child: screen,
    );
  }

  Widget _buildScreenFor(NavTabId id, {bool embedded = true}) {
    final ctrl = widget.ctrl;
    switch (id) {
      case NavTabId.schedule:
        return ScheduleScreen(
          key: const ValueKey('tab_schedule'),
          ctrl: ctrl,
          onOpenProfile: () => _openTabOrPush(NavTabId.profile),
          onOpenSchoolFood: () => _openTabOrPush(NavTabId.school),
        );
      case NavTabId.homeworks:
        return HomeworksScreen(
          key: const ValueKey('tab_homeworks'),
          ctrl: ctrl,
        );
      case NavTabId.marks:
        return MarksScreen(
          key: const ValueKey('tab_marks'),
          ctrl: ctrl,
          onOpenSettings: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MarksSettingsPage(ctrl: ctrl),
            ),
          ),
        );
      case NavTabId.events:
        return CustomEventsScreen(
          key: const ValueKey('tab_events'),
          ctrl: ctrl,
        );
      case NavTabId.school:
        return SchoolScreen(
          key: const ValueKey('tab_school'),
          ctrl: ctrl,
          onOpenSettings: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => FoodSettingsPage(ctrl: ctrl),
            ),
          ),
        );
      case NavTabId.reader:
        return LocalReaderLibrary(key: const ValueKey('tab_reader'), ctrl: ctrl, embedded: embedded);
      case NavTabId.profile:
        return SettingsScreen(
          key: const ValueKey('tab_profile'),
          ctrl: ctrl,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    if (!_checkedGuide && DiaryGuide.sessionAvailable(ctrl)) {
      _checkedGuide = true;
      if (DiaryGuide.available(ctrl)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) DiaryGuide.show(context, ctrl, automatic: true);
        });
      }
    }
    final tabs = ctrl.activeNavTabs;
    var selectedIdx = tabs.indexOf(_activeTab);
    if (selectedIdx < 0) {
      selectedIdx = 0;
      _activeTab = tabs.first;
    }

    final pendingHw = ctrl.pendingHomeworksCount;
    final syncedAt = ctrl.lastSyncedAt;

    return Scaffold(
      body: Column(
        children: [
          if (ctrl.authExpiredNotice)
            SafeArea(
              bottom: false,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: cs.error.withValues(alpha: 0.14),
                  border: Border(
                    bottom: BorderSide(color: cs.error.withValues(alpha: 0.3)),
                  ),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.lock_clock_rounded, size: 18, color: cs.error),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Сессия mos.ru истекла — выполните вход заново',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: cs.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => ctrl.logout(),
                      child: const Text('Войти'),
                    ),
                  ],
                ),
              ),
            )
          else if (ctrl.settings.showsBadge(DiaryBadge.offline) &&
              ctrl.isOfflineBanner)
            SafeArea(
              bottom: false,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: MeshTheme.markThree.withValues(alpha: 0.14),
                  border: Border(
                    bottom: BorderSide(
                      color: MeshTheme.markThree.withValues(alpha: 0.35),
                    ),
                  ),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.cloud_off_rounded,
                      size: 18,
                      color: MeshTheme.markThree,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Без интернета · офлайн-режим',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            syncedAt != null
                                ? 'Данные актуальны на ${MeshDateUtils.formatActualAsOf(syncedAt)}'
                                : 'Показаны сохранённые на устройстве данные',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (ctrl.isLoading)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else if (_activeTab == NavTabId.events)
                      // The other tabs already expose refresh in their app bar.
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        onPressed: () => ctrl.refreshAll(),
                        child: const Text(
                          'Обновить',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: SectionFade(section:_activeTab,child:IndexedStack(
              index: selectedIdx,
              children: [for(final tab in tabs) FrogArea(key:ValueKey(tab),
                visible:tab==_activeTab, tabPulse: _tabPulse,
                child:_frogTab(tab))],
            )),
          ),
        ],
      ),
      bottomNavigationBar: _bottomBar(context, ctrl, cs, tabs, selectedIdx, pendingHw),
    );
  }

  /// Bottom navigation with paintable/renamable captions (StudioChromeText):
  /// the same rules as diary blocks apply to the app chrome. Visual style
  /// follows the NavigationBar theme so the look stays familiar.
  Widget _bottomBar(BuildContext context, AppController ctrl, ColorScheme cs,
      List<NavTabId> tabs, int selectedIdx, int pendingHw) {
    final theme = NavigationBarTheme.of(context);
    final height = (theme.height ?? 66.0).toDouble();
    final bg = theme.backgroundColor ?? cs.surface;
    final indicator =
        theme.indicatorColor ?? cs.secondaryContainer.withValues(alpha: 0.35);
    TextStyle labelStyle(bool selected) =>
        theme.labelTextStyle?.resolve({if (selected) WidgetState.selected}) ??
            TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? cs.primary : cs.onSurfaceVariant,
            );
    IconThemeData iconStyle(bool selected) =>
        theme.iconTheme?.resolve({if (selected) WidgetState.selected}) ??
            IconThemeData(
              size: 22,
              color: selected ? cs.onSecondaryContainer : cs.onSurfaceVariant,
            );
    final showAllLabels = ctrl.settings.showNavLabels;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: cs.outlineVariant, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              for (final (i, id) in tabs.indexed)
                Expanded(child: Builder(builder: (context) {
                  final meta = navTabMeta(id);
                  final selected = i == selectedIdx;
                  final badged = id == NavTabId.homeworks &&
                      ctrl.settings.showsBadge(DiaryBadge.homeworkCount);
                  return FrogTarget('navigation.${id.name}', child: InkWell(
                    onTap: () {
                      if (_activeTab != id) {
                        AppDiagnostics.instance.recordTab(id);
                        setState(() { _activeTab = id; _tabPulse = ++_nextTabPulse; });
                      }
                      FrogScope.act(context,'navigation.${id.name}');
                    },
                    onLongPress: () => showChromeMenu(
                        context,
                        ctrl,
                        StudioChromeText.elementFor(
                            'nav', 'tab.${id.name}', meta.label,
                            allLabel: 'Все кнопки нижней панели'),
                        reorderLabel: 'Поменять вкладки местами',
                        onReorder: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    NavigationCustomizationPage(ctrl: ctrl)))),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(
                              horizontal: tabs.length > 5 ? 7 : 16, vertical: 4),
                          decoration: BoxDecoration(
                            color: selected ? indicator : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: IconTheme(
                            data: iconStyle(selected),
                            child: badged
                                ? _badgedHwIcon(
                                    Icon(selected
                                        ? meta.selectedIcon
                                        : meta.icon,
                                        size: 22),
                                    pendingHw,
                                    cs)
                                : Icon(
                                    selected
                                        ? meta.selectedIcon
                                        : meta.icon,
                                    size: 22),
                          ),
                        ),
                        if (showAllLabels || selected) ...[
                          const SizedBox(height: 6),
                          StudioChromeText(
                            ctrl,
                            'nav',
                            'tab.${id.name}',
                            meta.label,
                            allLabel: 'Все кнопки нижней панели',
                            style: labelStyle(selected),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ));
                })),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badgedHwIcon(Widget icon, int count, ColorScheme cs) {
    if (count <= 0) return icon;
    return Badge(
      backgroundColor: cs.primary,
      textColor: cs.onPrimary,
      label: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
      ),
      child: icon,
    );
  }
}

import 'package:flutter/material.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../state/app_controller.dart';
import 'homeworks_screen.dart';
import 'marks_screen.dart';
import 'schedule_screen.dart';
import 'school_screen.dart';
import 'settings_screen.dart';

/// Main 5-tab navigation shell aligned with the official «Дневник МЭШ» mobile app:
/// 0: Расписание · 1: Задания · 2: Оценки · 3: Школа · 4: Профиль
class HomeShell extends StatefulWidget {
  final AppController ctrl;

  const HomeShell({super.key, required this.ctrl});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  void _goToTab(int idx) {
    if (idx < 0 || idx > 4 || idx == _tabIndex) return;
    setState(() => _tabIndex = idx);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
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
          else if (ctrl.isOfflineBanner)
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
                    else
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
            child: IndexedStack(
              index: _tabIndex,
              children: [
                ScheduleScreen(
                  ctrl: ctrl,
                  onOpenProfile: () => _goToTab(4),
                  onOpenSchoolFood: () => _goToTab(3),
                ),
                HomeworksScreen(ctrl: ctrl),
                MarksScreen(
                  ctrl: ctrl,
                  onOpenSettings: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MarksSettingsPage(ctrl: ctrl),
                    ),
                  ),
                ),
                SchoolScreen(
                  ctrl: ctrl,
                  onOpenSettings: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FoodSettingsPage(ctrl: ctrl),
                    ),
                  ),
                ),
                SettingsScreen(ctrl: ctrl),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: cs.outline, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: _goToTab,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.calendar_today_outlined),
              selectedIcon: Icon(Icons.calendar_today_rounded),
              label: 'Расписание',
            ),
            NavigationDestination(
              icon: _badgedHwIcon(
                const Icon(Icons.assignment_outlined),
                pendingHw,
                cs,
              ),
              selectedIcon: _badgedHwIcon(
                const Icon(Icons.assignment_rounded),
                pendingHw,
                cs,
              ),
              label: 'Задания',
            ),
            const NavigationDestination(
              icon: Icon(Icons.star_border_rounded),
              selectedIcon: Icon(Icons.star_rounded),
              label: 'Оценки',
            ),
            const NavigationDestination(
              icon: Icon(Icons.school_outlined),
              selectedIcon: Icon(Icons.school_rounded),
              label: 'Школа',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Профиль',
            ),
          ],
        ),
      ),
    );
  }

  Widget _badgedHwIcon(Widget icon, int count, ColorScheme cs) {
    if (count <= 0) return icon;
    return Badge(
      backgroundColor: cs.primary,
      textColor: Colors.white,
      label: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
      ),
      child: icon,
    );
  }
}

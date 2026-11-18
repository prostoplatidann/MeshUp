import 'package:flutter/material.dart';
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

    return Scaffold(
      body: Column(
        children: [
          if (ctrl.authExpiredNotice)
            SafeArea(
              bottom: false,
              child: Container(
                width: double.infinity,
                color: cs.error.withValues(alpha: 0.14),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.lock_clock_rounded, size: 18, color: cs.error),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Сессия mos.ru истекла — войдите заново',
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
                color: cs.surfaceContainerHigh,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Нет связи с МЭШ — показаны сохранённые данные',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: ctrl.isLoading ? null : () => ctrl.refreshAll(),
                      child: const Text('Обновить'),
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
                  onOpenSettings: () => _goToTab(4),
                ),
                SchoolScreen(
                  ctrl: ctrl,
                  onOpenSettings: () => _goToTab(4),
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

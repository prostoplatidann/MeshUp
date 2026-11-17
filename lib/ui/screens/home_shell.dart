import 'package:flutter/material.dart';
import '../../state/app_controller.dart';
import 'homeworks_screen.dart';
import 'marks_screen.dart';
import 'schedule_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  final AppController ctrl;

  const HomeShell({super.key, required this.ctrl});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;

    final pages = [
      ScheduleScreen(ctrl: ctrl),
      HomeworksScreen(ctrl: ctrl),
      MarksScreen(ctrl: ctrl),
      SettingsScreen(ctrl: ctrl),
    ];

    return Scaffold(
      body: Column(
        children: [
          if (ctrl.authExpiredNotice)
            Material(
              color: cs.error.withValues(alpha: 0.16),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 18, color: cs.error),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Сессия mos.ru истекла — обновите вход',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton(
                        onPressed: () => ctrl.logout(),
                        child: const Text('Войти'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (ctrl.isDemo || ctrl.isOfflineOrStale)
            Material(
              color: (ctrl.isDemo ? cs.primary : Colors.amber).withValues(alpha: 0.14),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        ctrl.isDemo ? Icons.visibility_outlined : Icons.cloud_off_rounded,
                        size: 16,
                        color: ctrl.isDemo ? cs.primary : Colors.amber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ctrl.isDemo
                              ? 'Демо-режим (тестовые данные МЭШап)'
                              : 'Офлайн-кэш: нет связи с school.mos.ru',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (ctrl.isDemo)
                        GestureDetector(
                          onTap: () => ctrl.logout(),
                          child: Text(
                            'Войти',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: cs.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: ctrl.authExpiredNotice || ctrl.isDemo || ctrl.isOfflineOrStale,
              child: IndexedStack(
                index: _tabIndex,
                children: pages,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            selectedIcon: Icon(Icons.calendar_today_rounded),
            label: 'Расписание',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment_rounded),
            label: 'ДЗ',
          ),
          NavigationDestination(
            icon: Icon(Icons.grade_outlined),
            selectedIcon: Icon(Icons.grade_rounded),
            label: 'Оценки',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'Настройки',
          ),
        ],
      ),
    );
  }
}

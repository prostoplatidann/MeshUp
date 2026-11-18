part of 'settings_screen.dart';

Future<void> _schoolPassSheet(BuildContext context, AppController ctrl) async {
  ctrl.refreshSchoolVisits();
  await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ListenableBuilder(
          listenable: ctrl,
          builder: (context, _) {
            final today = MeshDateUtils.toIsoDate(DateTime.now());
            return SizedBox(
                height: MediaQuery.sizeOf(context).height * .56,
                child: RefreshIndicator(
                    onRefresh: ctrl.refreshSchoolVisits,
                    child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        children: [
                          Text('Проходы в школу',
                              style: Theme.of(context).textTheme.titleLarge),
                          const Text('Москвёнок · за последние 7 дней'),
                          if (ctrl.loadingVisits)
                            const LinearProgressIndicator(),
                          if (ctrl.visitsError != null) Text(ctrl.visitsError!),
                          if (ctrl.visitsAsOf.isNotEmpty)
                            Text(
                                'Данные за ${MeshDateUtils.formatRuDate(ctrl.visitsAsOf)}'),
                          if (ctrl.visitsAsOf == today &&
                              !ctrl.visits.any((v) => v.day == today))
                            const ListTile(
                                leading: Icon(Icons.meeting_room_outlined),
                                title: Text('Сегодня проходов нет')),
                          for (final day
                              in ctrl.visits.map((v) => v.day).toSet()) ...[
                            Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: Text(
                                    MeshDateUtils.formatIsoDayHeader(day),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium)),
                            for (final v
                                in ctrl.visits.where((v) => v.day == day))
                              ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(v.exit.isEmpty
                                      ? Icons.login
                                      : Icons.swap_horiz),
                                  title: Text([
                                    if (v.entry.isNotEmpty) 'Вход ${v.entry}',
                                    if (v.exit.isNotEmpty) 'Выход ${v.exit}'
                                  ].join(' → ')),
                                  subtitle: Text([
                                    v.school,
                                    if (v.duration.isNotEmpty)
                                      'В школе: ${v.duration}'
                                  ].where((s) => s.isNotEmpty).join(' · ')))
                          ],
                        ])));
          }));
}

typedef _Toggle = ({String label, bool value, ValueChanged<bool> set});
List<_Toggle> _visibility(AppController c) {
  final s = c.settings;
  return [
    (
      label: 'Данные обновлены · время синхронизации',
      value: s.showProfileSyncPill,
      set: (v) => c.updateSettings(s.copyWith(showProfileSyncPill: v))
    ),
    (
      label: 'Проход в школу · зашёл и вышел',
      value: s.showProfileSchoolPassPill,
      set: (v) => c.updateSettings(s.copyWith(showProfileSchoolPassPill: v))
    ),
    (
      label: 'Скрывать плашку, если сегодня проходов нет',
      value: s.hideSchoolPassWhenEmpty,
      set: (v) => c.updateSettings(s.copyWith(hideSchoolPassWhenEmpty: v))
    ),
    (
      label: 'Роль в профиле · ученик / родитель',
      value: s.showProfileRolePill,
      set: (v) => c.updateSettings(s.copyWith(showProfileRolePill: v))
    ),
    (
      label: 'Класс в профиле',
      value: s.showProfileClassPill,
      set: (v) => c.updateSettings(s.copyWith(showProfileClassPill: v))
    ),
    (
      label: 'Название школы в профиле',
      value: s.showProfileSchoolName,
      set: (v) => c.updateSettings(s.copyWith(showProfileSchoolName: v))
    ),
    (
      label: 'Имя и класс в шапке расписания',
      value: s.showScheduleProfileHeader,
      set: (v) => c.updateSettings(s.copyWith(showScheduleProfileHeader: v))
    ),
    (
      label: 'Скрытые с панели разделы в профиле',
      value: s.showProfileHiddenTabs,
      set: (v) => c.updateSettings(s.copyWith(showProfileHiddenTabs: v))
    ),
    (
      label: 'Олимпиады · блок «Уже идёт»',
      value: s.showOlympiadLive,
      set: (v) => c.updateSettings(s.copyWith(showOlympiadLive: v))
    ),
    (
      label: 'Олимпиады · блок отслеживаемых',
      value: s.showOlympiadTracker,
      set: (v) => c.updateSettings(s.copyWith(showOlympiadTracker: v))
    ),
    (
      label: 'Олимпиады · блок предстоящих',
      value: s.showOlympiadUpcoming,
      set: (v) => c.updateSettings(s.copyWith(showOlympiadUpcoming: v))
    ),
    (
      label: 'Олимпиады · блок официальных документов',
      value: s.showOlympiadDocuments,
      set: (v) => c.updateSettings(s.copyWith(showOlympiadDocuments: v))
    ),
    for (final b in DiaryBadge.values)
      (
        label: b.label,
        value: s.showsBadge(b),
        set: (v) => c.updateSettings(c.settings.copyWith(hiddenBadges: [
              ...c.settings.hiddenBadges.where((old) => old != b),
              if (!v) b
            ]))
      ),
  ];
}

class _ProfileVisibility extends StatelessWidget {
  final AppController ctrl;
  const _ProfileVisibility(this.ctrl);
  @override
  Widget build(BuildContext context) => Card(
          child: ExpansionTile(
              leading: const Icon(Icons.visibility_outlined),
              title: const Text('Плашки и блоки'),
              subtitle: const Text('Профиль, расписание и олимпиады'),
              children: [
            for (final t in _visibility(ctrl))
              SwitchListTile(
                  title: Text(t.label), value: t.value, onChanged: t.set)
          ]));
}

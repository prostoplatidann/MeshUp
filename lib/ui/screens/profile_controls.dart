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

List<_Toggle> _searchToggles(AppController c) {
  final s = c.settings;
  return [
    ..._visibility(c),
    (
      label: 'Показывать ссылку на веб-версию МЭШ внизу экранов',
      value: s.showWebFallbackLink,
      set: (v) => c.updateSettings(s.copyWith(showWebFallbackLink: v))
    ),
    (
      label: 'Перемены между уроками',
      value: s.showBreaks,
      set: (v) => c.updateSettings(s.copyWith(showBreaks: v))
    ),
    (
      label: 'Таймер урока',
      value: s.showLessonTimer,
      set: (v) => c.updateSettings(s.copyWith(showLessonTimer: v))
    ),
    (
      label: 'Тема урока на карточке расписания',
      value: s.showLessonTopicOnCard,
      set: (v) => c.updateSettings(s.copyWith(showLessonTopicOnCard: v))
    ),
    (
      label: 'Домашнее задание на карточке урока',
      value: s.showHomeworkOnCard,
      set: (v) => c.updateSettings(s.copyWith(showHomeworkOnCard: v))
    ),
    (
      label: 'Закреплённые файлы на карточке урока',
      value: s.showPinnedFilesOnCard,
      set: (v) => c.updateSettings(s.copyWith(showPinnedFilesOnCard: v))
    ),
    (
      label: 'События МЭШ после уроков',
      value: s.showMeshExtraEvents,
      set: (v) => c.updateSettings(s.copyWith(showMeshExtraEvents: v))
    ),
    (
      label: 'Личные события в расписании',
      value: s.showCustomEventsInSchedule,
      set: (v) => c.updateSettings(s.copyWith(showCustomEventsInSchedule: v))
    ),
    (
      label: 'Показывать учителя',
      value: s.showTeacher,
      set: (v) => c.updateSettings(s.copyWith(showTeacher: v))
    ),
    (
      label: 'Кликабельные ссылки в домашних заданиях',
      value: s.directHomeworkLinks,
      set: (v) => c.updateSettings(s.copyWith(directHomeworkLinks: v))
    ),
    (
      label: 'Кнопки ЦДЗ',
      value: s.showCdzButtons,
      set: (v) => c.updateSettings(s.copyWith(showCdzButtons: v))
    ),
    (
      label: 'Результаты ЦДЗ',
      value: s.showCdzResults,
      set: (v) => c.updateSettings(s.copyWith(showCdzResults: v))
    ),
    (
      label: 'Открывать ЦДЗ во встроенном браузере',
      value: s.openCdzInApp,
      set: (v) => c.updateSettings(s.copyWith(openCdzInApp: v))
    ),
    (
      label: 'Подписи вкладок нижней панели',
      value: s.showNavLabels,
      set: (v) => c.updateSettings(s.copyWith(showNavLabels: v))
    ),
    (
      label: 'Рамка Сегодня',
      value: s.highlightTodayBlocks,
      set: (v) => c.updateSettings(s.copyWith(highlightTodayBlocks: v))
    ),
    (
      label: 'Рамка Завтра',
      value: s.highlightTomorrowHomework,
      set: (v) => c.updateSettings(s.copyWith(highlightTomorrowHomework: v))
    ),
    (
      label: 'Цветные оценки',
      value: s.colorizeMarks,
      set: (v) => c.updateSettings(s.copyWith(colorizeMarks: v))
    ),
    (
      label: 'Цветные средние баллы',
      value: s.colorizeAverages,
      set: (v) => c.updateSettings(s.copyWith(colorizeAverages: v))
    ),
    (
      label: 'Показывать вес ×1',
      value: s.showUnitWeight,
      set: (v) => c.updateSettings(s.copyWith(showUnitWeight: v))
    ),
    (
      label: 'Компактные карточки',
      value: s.compactCards,
      set: (v) => c.updateSettings(s.copyWith(compactCards: v))
    ),
    (
      label: 'Взвешенный средний балл',
      value: s.showWeightedGpa,
      set: (v) => c.updateSettings(s.copyWith(showWeightedGpa: v))
    ),
    (
      label: 'Прогресс цели по оценкам',
      value: s.showGoalProgress,
      set: (v) => c.updateSettings(s.copyWith(showGoalProgress: v))
    ),
    (
      label: 'Калькулятор виртуальных оценок',
      value: s.virtualMarksEnabled,
      set: (v) => c.updateSettings(s.copyWith(virtualMarksEnabled: v))
    ),
    (
      label: 'Итоговая оценка на карточке предмета',
      value: s.preferFinalMarkInSubjectCard,
      set: (v) => c.updateSettings(s.copyWith(preferFinalMarkInSubjectCard: v))
    ),
    (
      label: 'Средний балл под итоговой оценкой',
      value: s.showGpaSubtextWhenFinalPosted,
      set: (v) => c.updateSettings(s.copyWith(showGpaSubtextWhenFinalPosted: v))
    ),
    (
      label: 'Блок итоговых оценок',
      value: s.showFinalMarksBanner,
      set: (v) => c.updateSettings(s.copyWith(showFinalMarksBanner: v))
    ),
    (
      label: 'Счётчик оценок до аттестации',
      value: s.showAttestationCounter,
      set: (v) => c.updateSettings(s.copyWith(showAttestationCounter: v))
    ),
    (
      label: 'Автоматическая норма оценок по нагрузке',
      value: s.attestationAutoByWorkload,
      set: (v) => c.updateSettings(s.copyWith(attestationAutoByWorkload: v))
    ),
    (
      label: 'Включить питание МЭШ Еда',
      value: s.food.enabled,
      set: (v) =>
          c.updateSettings(s.copyWith(food: s.food.copyWith(enabled: v)))
    ),
    (
      label: 'Локальные уведомления и напоминания',
      value: s.notificationsEnabled,
      set: (v) => c.updateSettings(s.copyWith(notificationsEnabled: v))
    ),
    (
      label: 'Скрывать экран в недавних приложениях',
      value: s.hideInRecents,
      set: (v) => c.updateSettings(s.copyWith(hideInRecents: v))
    ),
    (
      label: 'Автоматически проверять обновления',
      value: s.autoCheckUpdates,
      set: (v) => c.updateSettings(s.copyWith(autoCheckUpdates: v))
    ),
    for (final n in NavTabId.values.where((n) => n != NavTabId.profile))
      (
        label: 'Нижняя панель · ${navTabMeta(n).label}',
        value: s.navTabs.contains(n),
        set: (v) => c.setNavTabEnabled(n, v)
      ),
    for (final tile in SchoolTileId.values)
      (
        label: 'Школа · ${tile.title}',
        value: s.schoolTiles.contains(tile),
        set: (v) => c.setSchoolTileEnabled(tile, v)
      ),
    for (final x in MeshExtraShortcut.all)
      (
        label: x.title,
        value: s.isMeshExtraEnabled(x.id),
        set: (v) => c.setMeshExtraEnabled(x.id, v)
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

class _SettingsSearch extends StatefulWidget {
  final AppController ctrl;
  const _SettingsSearch(this.ctrl);
  @override
  State<_SettingsSearch> createState() => _SettingsSearchState();
}

class _SettingsSearchState extends State<_SettingsSearch> {
  final search = TextEditingController();
  String query = '';
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    String norm(String s) => s.toLowerCase().replaceAll('ё', 'е').trim();
    bool matches(String s) =>
        norm(query).split(RegExp(r'\s+')).every((w) => norm(s).contains(w));
    final pages = <String, Widget Function()>{
      'Оформление и темы · акцент шрифт масштаб размер скругление карточки':
          () => AppearanceSettingsPage(ctrl: c),
      'Блоки и обводка · цвет толщина рамки сегодня завтра фон': () =>
          BlockStylingSettingsPage(ctrl: c),
      'Нижняя панель · порядок вкладок плитки Школы пресеты': () =>
          NavigationCustomizationPage(ctrl: c),
      'Мои события · разрешение уведомлений время напоминания': () =>
          CustomEventsScreen(ctrl: c),
      'Расписание · формат имени учителя преподаватель ссылка на сайт педсостава скрытые события':
          () => ScheduleSettingsPage(ctrl: c),
      'Оценки · цель средний балл калькулятор': () =>
          MarksSettingsPage(ctrl: c),
      'Аттестация · минимальная норма нагрузка по предметам': () =>
          AttestationSettingsPage(ctrl: c),
      'Закреплённые файлы по предметам · кэш учебников': () =>
          PinnedMaterialsManagerPage(ctrl: c),
      'МЭШ Еда · включить питание меню завтрак обед полдник номер перемены':
          () => FoodSettingsPage(ctrl: c),
      'Скачивание файлов · конструктор шаблон имён разделитель дата оригинал':
          () => FilenameSettingsPage(ctrl: c),
      'Дополнительные разделы МЭШ · веб-версия': () =>
          OptionalMeshExtrasPage(ctrl: c),
      'Код-пароль ПИН биометрия отпечаток таймер автоблокировки': () =>
          AppLockSettingsPage(ctrl: c),
      'Экспорт и импорт · резервная копия настроек JSON': () =>
          SettingsBackupPage(ctrl: c),
      'Офлайн-кэш и данные · предзагрузка очистка': () =>
          OfflineCachePage(ctrl: c),
      'Безопасность сессии · скрыть в недавних скриншоты cookies': () =>
          SecuritySettingsPage(ctrl: c),
      'Аккаунт и учебный профиль · переключение ученика': () =>
          AccountDetailsPage(ctrl: c),
      'Обновления приложения · канал бета автообновление': () =>
          AppUpdatesPage(ctrl: c),
      'О приложении · версия': () => AboutMeshUpPage(ctrl: c),
    };
    final toggles = query.isEmpty
        ? const <_Toggle>[]
        : _searchToggles(c).where((t) => matches(t.label)).toList();
    final found = pages.entries.where((e) => matches(e.key));
    return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(children: [
          TextField(
              controller: search,
              onChanged: (s) => setState(() => query = s.trim()),
              decoration: InputDecoration(
                  labelText: 'Поиск по всем настройкам',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Очистить',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            search.clear();
                            setState(() => query = '');
                          }))),
          if (query.isNotEmpty)
            Card(
                child: Column(children: [
              for (final t in toggles)
                SwitchListTile(
                    title: Text(t.label), value: t.value, onChanged: t.set),
              for (final e in found)
                ListTile(
                    title: Text(e.key.split(' · ').first),
                    subtitle: Text(e.key.split(' · ').last),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => e.value()))),
              if (found.isEmpty && toggles.isEmpty)
                const ListTile(title: Text('Настройка не найдена'))
            ]))
        ]));
  }
}

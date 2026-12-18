part of '../settings_screen.dart';

// ============================================================================
// 3. SCHEDULE & CDZ SETTINGS PAGE
// ============================================================================

class ScheduleSettingsPage extends StatefulWidget {
  final AppController ctrl;

  const ScheduleSettingsPage({super.key, required this.ctrl});

  @override
  State<ScheduleSettingsPage> createState() => _ScheduleSettingsPageState();
}

class _ScheduleSettingsPageState extends State<ScheduleSettingsPage> {
  late final TextEditingController _staffUrlCtrl;

  @override
  void initState() {
    super.initState();
    _staffUrlCtrl =
        TextEditingController(text: widget.ctrl.settings.schoolStaffUrl);
  }

  @override
  void dispose() {
    _staffUrlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = ctrl.settings;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Расписание и ЦДЗ',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              const _GroupCaption('ЗАДАНИЯ', topPadding: 4),
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<HomeworkFilterLayout>(
                            decoration: const InputDecoration(
                                labelText: 'Фильтры заданий'),
                            initialValue: s.homeworkFilterLayout,
                            isExpanded: true,
                            items: [
                              for (final layout in HomeworkFilterLayout.values)
                                DropdownMenuItem(
                                    value: layout, child: Text(layout.label))
                            ],
                            onChanged: (v) {
                              if (v != null)
                                ctrl.updateSettings(ctrl.settings
                                    .copyWith(homeworkFilterLayout: v));
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(switch (s.homeworkFilterLayout) {
                            HomeworkFilterLayout.panel =>
                              'Плашки над списком: даты, ЦДЗ и статус выполнения.',
                            HomeworkFilterLayout.menu =>
                              'Те же пункты открываются значком фильтра вверху. Панели нет.',
                            HomeworkFilterLayout.hidden =>
                              'Только задания со сроком с сегодняшнего дня, в том числе выполненные. Без плашек и значка.',
                          }),
                        ],
                      ))),
              const _GroupCaption('КАРТОЧКА УРОКА', topPadding: 4),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Перемены между уроками'),
                      subtitle: const Text(
                        'Длительность и время перемен в ленте дня',
                      ),
                      value: s.showBreaks,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showBreaks: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Таймер текущего урока'),
                      subtitle: const Text(
                        'Плашка «Идёт урок» и обратный отсчёт до звонка',
                      ),
                      value: s.showLessonTimer,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showLessonTimer: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Домашнее задание в карточке'),
                      subtitle: const Text(
                        'Краткий текст ДЗ сразу под названием предмета',
                      ),
                      value: s.showHomeworkOnCard,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showHomeworkOnCard: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Тема урока в карточке'),
                      value: s.showLessonTopicOnCard,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showLessonTopicOnCard: v),
                      ),
                    ),
                  ],
                ),
              ),

              const _GroupCaption('СОБЫТИЯ ПОСЛЕ УРОКОВ'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Внеурочные события МЭШ'),
                      subtitle: const Text(
                        'Кружки, доп. образование, практикумы и школьные мероприятия',
                      ),
                      value: s.showMeshExtraEvents,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showMeshExtraEvents: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Мои события в расписании'),
                      subtitle: const Text(
                        'Показывать добавленные вручную занятия и секции на экране дня',
                      ),
                      value: s.showCustomEventsInSchedule,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(showCustomEventsInSchedule: v),
                      ),
                    ),
                    if (s.hiddenAfterSchoolKeys.isNotEmpty) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      ListTile(
                        leading: Icon(
                          Icons.restore_rounded,
                          color: cs.primary,
                        ),
                        title: Text(
                          'Вернуть скрытые события МЭШ (${s.hiddenAfterSchoolKeys.length})',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Восстановить все плашки, убранные кнопкой × в расписании',
                          style: TextStyle(fontSize: 12),
                        ),
                        onTap: () async {
                          await ctrl.restoreAllHiddenAfterSchoolLessons();
                          if (!context.mounted) return;
                          showAppSnackBar(context,
                            const SnackBar(
                              content:
                                  Text('Все скрытые события МЭШ возвращены'),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),

              const _GroupCaption('УЧИТЕЛЯ И ЗАМЕНЫ'),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      title: const Text('Показывать учителя и замены'),
                      subtitle: const Text(
                        'ФИО педагога и заметная плашка «Замена»',
                      ),
                      value: s.showTeacher,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showTeacher: v)),
                    ),
                    if (s.showTeacher) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _SelectChip(
                              label: 'Иванов Иван Иванович',
                              selected: s.teacherFormat == 'full',
                              onTap: () => ctrl.updateSettings(
                                s.copyWith(teacherFormat: 'full'),
                              ),
                            ),
                            _SelectChip(
                              label: 'Иванов И.И.',
                              selected: s.teacherFormat == 'short',
                              onTap: () => ctrl.updateSettings(
                                s.copyWith(teacherFormat: 'short'),
                              ),
                            ),
                            _SelectChip(
                              label: 'Только фамилия',
                              selected: s.teacherFormat == 'last',
                              onTap: () => ctrl.updateSettings(
                                s.copyWith(teacherFormat: 'last'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Divider(height: 1, color: cs.outlineVariant),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Сайт педагогов школы',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Открывается по нажатию на плашку замены учителя',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _staffUrlCtrl,
                            keyboardType: TextInputType.url,
                            onChanged: (val) => ctrl.updateSettings(
                              s.copyWith(schoolStaffUrl: val),
                            ),
                            decoration: InputDecoration(
                              hintText:
                                  'https://schXXXX.mskobr.ru/o-nas/pedagogicheskii-sostav',
                              border: const OutlineInputBorder(),
                              isDense: true,
                              suffixIcon: s.schoolStaffUrl.trim().isNotEmpty
                                  ? IconButton(
                                      tooltip: 'Проверить ссылку',
                                      icon: const Icon(
                                        Icons.open_in_new_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () => launchExternalUrl(
                                        context,
                                        s.schoolStaffUrl.trim(),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const _GroupCaption('ССЫЛКИ И ТЕСТЫ ЦДЗ'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Кликабельные ссылки в ДЗ'),
                      subtitle: const Text(
                        'Ссылки в тексте заданий открываются в одно касание',
                      ),
                      value: s.directHomeworkLinks,
                      onChanged: (v) => ctrl.updateSettings(
                        s.copyWith(directHomeworkLinks: v),
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Кнопки запуска ЦДЗ'),
                      subtitle: const Text(
                        'Прямой запуск тестов ЦДЗ из расписания и заданий',
                      ),
                      value: s.showCdzButtons,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showCdzButtons: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    ListTile(
                      title: const Text('Материалы к уроку'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('В расписании и заданиях. Тесты ЦДЗ и файлы останутся на месте.'),
                          DropdownButton<LessonMaterialMode>(
                            value: s.materialMode,
                            isExpanded: true,
                            items: [
                              for (final mode in LessonMaterialMode.values)
                                DropdownMenuItem(value: mode, child: Text(mode.label)),
                            ],
                            onChanged: !s.showCdzButtons ? null : (mode) {
                              if (mode != null) {
                                ctrl.updateSettings(s.copyWith(materialMode: mode));
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Баллы и проценты на кнопках ЦДЗ'),
                      subtitle: const Text(
                        'Подгружает лучший результат решённого теста',
                      ),
                      value: s.showCdzResults,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(showCdzResults: v)),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    SwitchListTile(
                      title: const Text('Открывать ЦДЗ внутри приложения'),
                      subtitle: const Text(
                        'Использует текущую сессию mos.ru без повторного входа',
                      ),
                      value: s.openCdzInApp,
                      onChanged: (v) =>
                          ctrl.updateSettings(s.copyWith(openCdzInApp: v)),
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
}

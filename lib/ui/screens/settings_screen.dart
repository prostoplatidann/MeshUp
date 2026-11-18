import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/models/mesh_models.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';
import '../widgets/mark_badge.dart';

class SettingsScreen extends StatefulWidget {
  final AppController ctrl;

  const SettingsScreen({super.key, required this.ctrl});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _staffUrlCtrl;

  static const Map<String, String> _tokenLabels = {
    'filename': 'Имя файла',
    'subject': 'Предмет',
    'teacher': 'Учитель',
    'date': 'Дата',
    'day': 'День месяца',
  };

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

  void _moveToken(FilenameConfig cfg, int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= cfg.tokens.length) return;
    final nextTokens = List<String>.from(cfg.tokens);
    final item = nextTokens.removeAt(index);
    nextTokens.insert(target, item);
    widget.ctrl.updateSettings(
      widget.ctrl.settings.copyWith(filename: cfg.copyWith(tokens: nextTokens)),
    );
  }

  void _toggleToken(FilenameConfig cfg, String token, bool enabled) {
    final nextMap = Map<String, bool>.from(cfg.enabled)..[token] = enabled;
    if (!nextMap.values.any((v) => v)) {
      nextMap['filename'] = true;
    }
    widget.ctrl.updateSettings(
      widget.ctrl.settings.copyWith(filename: cfg.copyWith(enabled: nextMap)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    final prof = ctrl.profile;
    final child = prof?.activeChild;

    final previewFilename = MeshUpFilenameFormatter.formatDownloadName(
      '10_лаб_упругость.pdf',
      const FilenameMeta(
        subject: 'Физика',
        teacher: 'Гуляева Татьяна Владимировна',
      ),
      s.filename,
    );

    const sampleMarks = [
      MarkItem(rawValue: '5', numericValue: 5, weight: 2),
      MarkItem(rawValue: '4', numericValue: 4, weight: 1),
      MarkItem(rawValue: '3', numericValue: 3, weight: 1),
      MarkItem(rawValue: '2', numericValue: 2, weight: 3, isExam: true),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Профиль и настройки',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 34),
        children: [
          // Profile card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          prof?.initials ?? 'М',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: cs.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              prof?.displayName ?? 'Ученик МЭШ',
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (child != null && child.className.isNotEmpty)
                                  child.className,
                                if (child != null &&
                                    child.schoolShortName.isNotEmpty)
                                  child.schoolShortName
                                else if (child != null &&
                                    child.schoolName.isNotEmpty)
                                  child.schoolName,
                                if (ctrl.isDemo) 'Демо-режим',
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
                  if (prof != null && prof.children.length > 1) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(prof.children.length, (idx) {
                        final ch = prof.children[idx];
                        return ChoiceChip(
                          label: Text(
                            ch.className.isNotEmpty
                                ? '${ch.shortName} (${ch.className})'
                                : ch.shortName,
                          ),
                          selected: idx == prof.selectedChildIndex,
                          onSelected: (_) => ctrl.selectChild(idx),
                        );
                      }),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: ctrl.logout,
                      icon: Icon(
                        ctrl.isDemo
                            ? Icons.login_rounded
                            : Icons.logout_rounded,
                        size: 18,
                      ),
                      label: Text(
                        ctrl.isDemo
                            ? 'Войти в аккаунт mos.ru'
                            : 'Выйти из аккаунта',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 1. INTERFACE & THEME CUSTOMIZATION
          const _SectionHeader('ИНТЕРФЕЙС И ТЕМА'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Тема оформления',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: MeshTheme.presets.values.map((p) {
                      final selected = s.themePreset == p.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => ctrl.updateSettings(
                          s.copyWith(
                            themePreset: p.id,
                            clearCustomAccent: true,
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: p.surface1,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected ? cs.primary : p.border,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 13,
                                height: 13,
                                decoration: BoxDecoration(
                                  color: p.defaultAccent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                p.label,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Text(
                        'Акцентный цвет',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const Spacer(),
                      if (s.customAccentColor != null)
                        InkWell(
                          onTap: () => ctrl.updateSettings(
                            s.copyWith(clearCustomAccent: true),
                          ),
                          child: Text(
                            'По умолчанию',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: MeshTheme.accentSwatches.map((color) {
                      final active =
                          MeshTheme.accentFor(s).toARGB32() == color.toARGB32();
                      return InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => ctrl.updateSettings(
                          s.copyWith(customAccentColor: color.toARGB32()),
                        ),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: active
                                ? Border.all(color: cs.onSurface, width: 2.5)
                                : null,
                          ),
                          child: active
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 17,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Размер текста',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _optionChip(
                        label: 'Мелкий',
                        selected: s.fontScale < 0.96,
                        onTap: () =>
                            ctrl.updateSettings(s.copyWith(fontScale: 0.92)),
                      ),
                      _optionChip(
                        label: 'Обычный',
                        selected: s.fontScale >= 0.96 && s.fontScale <= 1.04,
                        onTap: () =>
                            ctrl.updateSettings(s.copyWith(fontScale: 1.0)),
                      ),
                      _optionChip(
                        label: 'Крупный',
                        selected: s.fontScale > 1.04,
                        onTap: () =>
                            ctrl.updateSettings(s.copyWith(fontScale: 1.08)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Скругление карточек',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _optionChip(
                        label: 'Строгое',
                        selected: s.cardRadius <= 14,
                        onTap: () =>
                            ctrl.updateSettings(s.copyWith(cardRadius: 12.0)),
                      ),
                      _optionChip(
                        label: 'Стандартное',
                        selected: s.cardRadius > 14 && s.cardRadius < 21,
                        onTap: () =>
                            ctrl.updateSettings(s.copyWith(cardRadius: 18.0)),
                      ),
                      _optionChip(
                        label: 'Мягкое',
                        selected: s.cardRadius >= 21,
                        onTap: () =>
                            ctrl.updateSettings(s.copyWith(cardRadius: 24.0)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Компактные карточки'),
                  subtitle: const Text(
                    'Уменьшенные отступы — больше уроков и оценок на экране',
                  ),
                  value: s.compactCards,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(compactCards: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Подписи всех вкладок снизу'),
                  subtitle: const Text(
                    'Если выключено — подписана только активная вкладка',
                  ),
                  value: s.showNavLabels,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showNavLabels: v)),
                ),
              ],
            ),
          ),

          // 2. MARKS APPEARANCE & VIRTUAL CALCULATOR
          const _SectionHeader('ОЦЕНКИ И ВИРТУАЛЬНЫЙ КАЛЬКУЛЯТОР'),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Row(
                    children: [
                      Text(
                        'Предпросмотр:',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 10),
                      ...sampleMarks.map(
                        (m) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: MarkTileBadge(
                            mark: m,
                            settings: s,
                            size: 34,
                          ),
                        ),
                      ),
                      const Spacer(),
                      AveragePillBadge(
                        average: 4.62,
                        colorizeAverages: s.colorizeAverages,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 12),
                SwitchListTile(
                  title: const Text('Цветная подсветка реальных оценок'),
                  subtitle: const Text(
                    'Выключите для спокойных однотонных плиток как в «Дневнике МЭШ»',
                  ),
                  value: s.colorizeMarks,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(colorizeMarks: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Цветная подсветка среднего балла'),
                  value: s.colorizeAverages,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(colorizeAverages: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Учитывать вес оценок'),
                  subtitle: const Text('Взвешенный средний балл и индексы ×2–×5'),
                  value: s.showWeightedGpa,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showWeightedGpa: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Подписывать единичный вес (1)'),
                  subtitle: const Text(
                    'Показывать цифру 1 в углу обычных оценок',
                  ),
                  value: s.showUnitWeight,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showUnitWeight: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Виртуальные оценки'),
                  subtitle: const Text(
                    'Кнопка «+» для расчёта балла с весами ×1–×5',
                  ),
                  value: s.virtualMarksEnabled,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(virtualMarksEnabled: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Шкала прогресса до цели'),
                  subtitle: const Text(
                    'Показывать под предметом сколько пятёрок нужно до цели',
                  ),
                  value: s.showGoalProgress,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showGoalProgress: v)),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Целевой средний балл',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            s.targetGpa.toStringAsFixed(2),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: s.targetGpa.clamp(3.0, 5.0),
                        min: 3.0,
                        max: 5.0,
                        divisions: 20,
                        label: s.targetGpa.toStringAsFixed(2),
                        onChanged: (v) => ctrl.updateSettings(
                          s.copyWith(
                            targetGpa: (v * 100).round() / 100.0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 3. SCHEDULE & CDZ
          const _SectionHeader('РАСПИСАНИЕ И ЦДЗ'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Перемены между уроками'),
                  subtitle: const Text('Длительность и время перемен в ленте дня'),
                  value: s.showBreaks,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showBreaks: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Таймер текущего и ближайшего урока'),
                  subtitle: const Text(
                    'Плашка «Идёт урок» и обратный отсчёт в расписании',
                  ),
                  value: s.showLessonTimer,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showLessonTimer: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Домашнее задание в карточке урока'),
                  value: s.showHomeworkOnCard,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showHomeworkOnCard: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Тема урока в карточке расписания'),
                  value: s.showLessonTopicOnCard,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showLessonTopicOnCard: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Учитель и замены в карточке урока'),
                  value: s.showTeacher,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showTeacher: v)),
                ),
                if (s.showTeacher) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                    child: Row(
                      children: [
                        Text(
                          'Формат ФИО:',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _optionChip(
                                label: 'Полностью',
                                selected: s.teacherFormat == 'full',
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(teacherFormat: 'full'),
                                ),
                              ),
                              _optionChip(
                                label: 'Иванов И.И.',
                                selected: s.teacherFormat == 'short',
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(teacherFormat: 'short'),
                                ),
                              ),
                              _optionChip(
                                label: 'Фамилия',
                                selected: s.teacherFormat == 'last',
                                onTap: () => ctrl.updateSettings(
                                  s.copyWith(teacherFormat: 'last'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Прямые ссылки в тексте ДЗ'),
                  value: s.directHomeworkLinks,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(directHomeworkLinks: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Кнопки запуска ЦДЗ в расписании'),
                  value: s.showCdzButtons,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showCdzButtons: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Результаты ЦДЗ на кнопках'),
                  value: s.showCdzResults,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(showCdzResults: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Открывать ЦДЗ внутри приложения'),
                  subtitle: const Text(
                    'Использует текущую сессию mos.ru без повторного входа',
                  ),
                  value: s.openCdzInApp,
                  onChanged: (v) =>
                      ctrl.updateSettings(s.copyWith(openCdzInApp: v)),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: TextField(
                    controller: _staffUrlCtrl,
                    onChanged: (val) =>
                        ctrl.updateSettings(s.copyWith(schoolStaffUrl: val)),
                    decoration: const InputDecoration(
                      labelText: 'Страница педагогов сайта школы (для замен)',
                      hintText:
                          'https://schXXXX.mskobr.ru/o-nas/pedagogicheskii-sostav',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 4. FOOD IN BREAKS
          const _SectionHeader('МЭШ ЕДА В ПЕРЕМЕНАХ'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Показывать меню в переменах'),
                  value: s.food.enabled,
                  onChanged: (v) => ctrl.updateSettings(
                    s.copyWith(food: s.food.copyWith(enabled: v)),
                  ),
                ),
                if (s.food.enabled) ...[
                  const Divider(height: 1),
                  _BreakStepperRow(
                    label: 'Перемена для завтрака',
                    value: s.food.breakfastBreak,
                    onChanged: (v) => ctrl.updateSettings(
                      s.copyWith(food: s.food.copyWith(breakfastBreak: v)),
                    ),
                  ),
                  const Divider(height: 1),
                  _BreakStepperRow(
                    label: 'Перемена для обеда',
                    value: s.food.lunchBreak,
                    onChanged: (v) => ctrl.updateSettings(
                      s.copyWith(food: s.food.copyWith(lunchBreak: v)),
                    ),
                  ),
                  const Divider(height: 1),
                  _BreakStepperRow(
                    label: 'Перемена для полдника',
                    value: s.food.snackBreak,
                    onChanged: (v) => ctrl.updateSettings(
                      s.copyWith(food: s.food.copyWith(snackBreak: v)),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 5. FILENAME FORMATTER
          const _SectionHeader('ИМЕНА СКАЧИВАЕМЫХ ФАЙЛОВ'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Пример имени файла:',
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          previewFilename,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...List.generate(s.filename.tokens.length, (i) {
                    final tok = s.filename.tokens[i];
                    final on = s.filename.enabled[tok] == true;
                    return Row(
                      children: [
                        Checkbox(
                          visualDensity: VisualDensity.compact,
                          value: on,
                          onChanged: (v) =>
                              _toggleToken(s.filename, tok, v ?? false),
                        ),
                        Expanded(
                          child: Text(
                            _tokenLabels[tok] ?? tok,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.arrow_upward_rounded, size: 17),
                          onPressed:
                              i > 0 ? () => _moveToken(s.filename, i, -1) : null,
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon:
                              const Icon(Icons.arrow_downward_rounded, size: 17),
                          onPressed: i < s.filename.tokens.length - 1
                              ? () => _moveToken(s.filename, i, 1)
                              : null,
                        ),
                      ],
                    );
                  }),
                  const Divider(height: 16),
                  const Text(
                    'Разделитель',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final sep in const [' — ', ' - ', '_', ' '])
                        _optionChip(
                          label: sep == ' ' ? 'Пробел' : '«$sep»',
                          selected: s.filename.separator == sep,
                          onTap: () => ctrl.updateSettings(
                            s.copyWith(
                              filename: s.filename.copyWith(separator: sep),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Формат даты в файле',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _optionChip(
                        label: '17.11.2026',
                        selected: s.filename.dateFormat == 'ru',
                        onTap: () => ctrl.updateSettings(
                          s.copyWith(
                            filename: s.filename.copyWith(dateFormat: 'ru'),
                          ),
                        ),
                      ),
                      _optionChip(
                        label: '17.11',
                        selected: s.filename.dateFormat == 'short',
                        onTap: () => ctrl.updateSettings(
                          s.copyWith(
                            filename: s.filename.copyWith(dateFormat: 'short'),
                          ),
                        ),
                      ),
                      _optionChip(
                        label: '2026-11-17',
                        selected: s.filename.dateFormat == 'iso',
                        onTap: () => ctrl.updateSettings(
                          s.copyWith(
                            filename: s.filename.copyWith(dateFormat: 'iso'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),
          Center(
            child: TextButton.icon(
              onPressed: () {
                ctrl.resetInterfaceSettings();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Настройки интерфейса сброшены по умолчанию'),
                  ),
                );
              },
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Сбросить настройки интерфейса'),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'МЭШап для Android · v1.1.0',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _optionChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(
        title,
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

class _BreakStepperRow extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  const _BreakStepperRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value == 0 ? 'Выключено' : 'После $value-го урока',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_circle_outline_rounded),
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 28,
            child: Text(
              value == 0 ? '—' : '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_circle_outline_rounded),
            onPressed: value < 10 ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

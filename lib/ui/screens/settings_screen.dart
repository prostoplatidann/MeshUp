import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/theme/mesh_theme.dart';
import '../../core/utils/filename_formatter.dart';
import '../../state/app_controller.dart';

class SettingsScreen extends StatefulWidget {
  final AppController ctrl;

  const SettingsScreen({super.key, required this.ctrl});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _staffUrlCtrl;

  @override
  void initState() {
    super.initState();
    _staffUrlCtrl = TextEditingController(text: widget.ctrl.settings.schoolStaffUrl);
  }

  @override
  void dispose() {
    _staffUrlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.ctrl;
    final s = ctrl.settings;
    final prof = ctrl.profile;
    final child = prof?.activeChild;
    final bal = ctrl.mealBalance;

    final previewFilename = MeshUpFilenameFormatter.formatDownloadName(
      'Рабочий_лист_СПП.pdf',
      const FilenameMeta(
        subject: 'Русский язык',
        teacher: 'Ганабова Оксана Анатольевна',
      ),
      s.filename,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Настройки МЭШап',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 32),
        children: [
          // Profile & Moskvenok card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          'assets/icons/icon128.png',
                          width: 48,
                          height: 48,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              prof?.displayName.isNotEmpty == true
                                  ? prof!.displayName
                                  : 'Ученик МЭШ',
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (child?.className.isNotEmpty == true) child!.className,
                                if (child?.schoolName.isNotEmpty == true) child!.schoolName,
                                if (ctrl.isDemo) 'Демо-режим',
                              ].join(' · '),
                              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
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
                          label: Text('${ch.shortName} (${ch.className})'),
                          selected: idx == prof.selectedChildIndex,
                          onSelected: (_) => ctrl.selectChild(idx),
                        );
                      }),
                    ),
                  ],
                  if (bal != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.credit_card_rounded,
                            size: 18,
                            color: Color(0xFF10B981),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Москвёнок: ${bal.balanceRub.toStringAsFixed(2)} ₽',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          if (bal.dailyLimitRub != null)
                            Text(
                              'Лимит ${bal.dailyLimitRub!.toStringAsFixed(0)} ₽/д',
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => ctrl.logout(),
                          icon: Icon(
                            ctrl.isDemo ? Icons.login_rounded : Icons.logout_rounded,
                            size: 18,
                          ),
                          label: Text(
                            ctrl.isDemo ? 'Войти в настоящий аккаунт' : 'Выйти из аккаунта',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const _SectionHeader('ОФОРМЛЕНИЕ МЭШАП'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Тема приложения',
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
                          s.copyWith(themePreset: p.id, clearCustomAccent: true),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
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
                                width: 14,
                                height: 14,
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
                                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Акцентный цвет',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: MeshTheme.accentSwatches.map((color) {
                      final active = MeshTheme.accentFor(s).toARGB32() == color.toARGB32();
                      return InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => ctrl.updateSettings(
                          s.copyWith(customAccentColor: color.toARGB32()),
                        ),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: active ? Border.all(color: cs.onSurface, width: 3) : null,
                          ),
                          child: active
                              ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),

          const _SectionHeader('РАСПИСАНИЕ И ЦДЗ'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Учитель в карточке урока'),
                  value: s.showTeacher,
                  onChanged: (v) => ctrl.updateSettings(s.copyWith(showTeacher: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Полное ФИО учителя'),
                  subtitle: const Text('Если выключено — Иванов И.И.'),
                  value: s.teacherFullFormat,
                  onChanged: (v) => ctrl.updateSettings(s.copyWith(teacherFullFormat: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Кликабельные ссылки в ДЗ'),
                  value: s.directHomeworkLinks,
                  onChanged: (v) => ctrl.updateSettings(s.copyWith(directHomeworkLinks: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Кнопки ЦДЗ в расписании'),
                  value: s.showCdzButtons,
                  onChanged: (v) => ctrl.updateSettings(s.copyWith(showCdzButtons: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Результаты ЦДЗ на кнопках'),
                  value: s.showCdzResults,
                  onChanged: (v) => ctrl.updateSettings(s.copyWith(showCdzResults: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Открывать ЦДЗ внутри приложения'),
                  subtitle: const Text('Сохраняет вашу текущую сессию mos.ru без повторного входа'),
                  value: s.openCdzInApp,
                  onChanged: (v) => ctrl.updateSettings(s.copyWith(openCdzInApp: v)),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: TextField(
                    controller: _staffUrlCtrl,
                    onChanged: (val) => ctrl.updateSettings(s.copyWith(schoolStaffUrl: val)),
                    decoration: const InputDecoration(
                      labelText: 'Ссылка на раздел педагогов сайта школы',
                      hintText: 'https://schXXXX.mskobr.ru/o-nas/pedagogicheskii-sostav',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const _SectionHeader('МЭШ ЕДА В ПЕРЕМЕНАХ'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Показывать питание в переменах'),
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

          const _SectionHeader('ОЦЕНКИ И КАЛЬКУЛЯТОР'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Взвешенный средний балл'),
                  value: s.showWeightedGpa,
                  onChanged: (v) => ctrl.updateSettings(s.copyWith(showWeightedGpa: v)),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Калькулятор виртуальных оценок'),
                  value: s.virtualMarksEnabled,
                  onChanged: (v) => ctrl.updateSettings(s.copyWith(virtualMarksEnabled: v)),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Целевой средний балл',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [3.60, 4.50, 4.60, 4.75].map((t) {
                          return ChoiceChip(
                            label: Text(t.toStringAsFixed(2)),
                            selected: (s.targetGpa - t).abs() < 0.01,
                            onSelected: (_) => ctrl.updateSettings(s.copyWith(targetGpa: t)),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const _SectionHeader('КОНСТРУКТОР ИМЁН ФАЙЛОВ'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Пример итогового имени:',
                          style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          previewFilename,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...List.generate(s.filename.tokens.length, (idx) {
                    final tok = s.filename.tokens[idx];
                    final enabled = s.filename.enabled[tok] == true;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Checkbox(
                            value: enabled,
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) {
                              final nextEnabled = Map<String, bool>.from(s.filename.enabled);
                              nextEnabled[tok] = v ?? false;
                              ctrl.updateSettings(
                                s.copyWith(
                                  filename: s.filename.copyWith(enabled: nextEnabled),
                                ),
                              );
                            },
                          ),
                          Expanded(
                            child: Text(
                              _tokenLabel(tok),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                            onPressed: idx == 0
                                ? null
                                : () {
                                    final next = List<String>.from(s.filename.tokens);
                                    final tmp = next[idx - 1];
                                    next[idx - 1] = next[idx];
                                    next[idx] = tmp;
                                    ctrl.updateSettings(
                                      s.copyWith(filename: s.filename.copyWith(tokens: next)),
                                    );
                                  },
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                            onPressed: idx == s.filename.tokens.length - 1
                                ? null
                                : () {
                                    final next = List<String>.from(s.filename.tokens);
                                    final tmp = next[idx + 1];
                                    next[idx + 1] = next[idx];
                                    next[idx] = tmp;
                                    ctrl.updateSettings(
                                      s.copyWith(filename: s.filename.copyWith(tokens: next)),
                                    );
                                  },
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  const Text(
                    'Разделитель',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      (' — ', 'Тире ( — )'),
                      ('_', 'Подчёркивание (_)'),
                      (' ', 'Пробел'),
                    ].map((pair) {
                      return ChoiceChip(
                        label: Text(pair.$2),
                        selected: s.filename.separator == pair.$1,
                        onSelected: (_) => ctrl.updateSettings(
                          s.copyWith(
                            filename: s.filename.copyWith(separator: pair.$1),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Формат учителя и даты',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Иванов И.И.'),
                        selected: s.filename.teacherFormat == 'short',
                        onSelected: (_) => ctrl.updateSettings(
                          s.copyWith(filename: s.filename.copyWith(teacherFormat: 'short')),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Полное ФИО'),
                        selected: s.filename.teacherFormat == 'full',
                        onSelected: (_) => ctrl.updateSettings(
                          s.copyWith(filename: s.filename.copyWith(teacherFormat: 'full')),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('16.11.2026'),
                        selected: s.filename.dateFormat == 'ru',
                        onSelected: (_) => ctrl.updateSettings(
                          s.copyWith(filename: s.filename.copyWith(dateFormat: 'ru')),
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('2026-11-16'),
                        selected: s.filename.dateFormat == 'iso',
                        onSelected: (_) => ctrl.updateSettings(
                          s.copyWith(filename: s.filename.copyWith(dateFormat: 'iso')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _tokenLabel(String tok) {
    switch (tok) {
      case 'filename':
        return 'Исходное имя файла';
      case 'subject':
        return 'Предмет';
      case 'teacher':
        return 'Учитель';
      case 'date':
        return 'Полная дата';
      case 'day':
        return 'Число месяца';
      default:
        return tok;
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 18, 6, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 0.75,
          fontWeight: FontWeight.w800,
          color: cs.onSurfaceVariant,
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14.5))),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_circle_outline_rounded),
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 56,
            child: Text(
              value == 0 ? 'Выкл' : '№ $value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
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

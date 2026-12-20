import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/home_widgets.dart';
import '../../state/app_controller.dart';

class HomeWidgetsPage extends StatefulWidget {
  final AppController ctrl;
  const HomeWidgetsPage({super.key, required this.ctrl});

  @override
  State<HomeWidgetsPage> createState() => _HomeWidgetsPageState();
}

class _HomeWidgetsPageState extends State<HomeWidgetsPage> {
  final _title = TextEditingController();
  final _yes = TextEditingController();
  final _no = TextEditingController();
  final _threshold = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool? _enabled;
  bool _saving = false;
  int? _subject;
  WidgetRule _rule = WidgetRule.none;

  @override
  void initState() {
    super.initState();
    HomeWidgets.read().then((config) {
      if (!mounted) return;
      setState(() {
        _enabled = config.enabled;
        _subject = config.subject;
        _rule = config.rule;
        _title.text = config.title;
        _yes.text = config.whenTrue;
        _no.text = config.whenFalse;
        _threshold.text = config.threshold.toString();
      });
    });
  }

  @override
  void dispose() {
    for (final controller in [_title, _yes, _no, _threshold]) {
      controller.dispose();
    }
    super.dispose();
  }

  double? get _limit =>
      double.tryParse(_threshold.text.trim().replaceAll(',', '.'));

  Future<void> _save({String? pin}) async {
    if (_saving || _form.currentState?.validate() != true) return;
    if (pin == 'graph' &&
        !widget.ctrl.subjects.any((s) => s.subjectId == _subject)) {
      _message('Выбери предмет для графика.');
      return;
    }
    setState(() => _saving = true);
    try {
      await HomeWidgets.save(
        HomeWidgetConfig(
          enabled: _enabled == true,
          subject: _subject,
          title: _title.text.trim(),
          whenTrue: _yes.text.trim(),
          whenFalse: _no.text.trim(),
          rule: _rule,
          threshold: _limit ?? 4,
        ),
        widget.ctrl,
      );
      if (!mounted) return;
      if (pin == null) {
        _message('Настройки виджетов сохранены.');
      } else if (!await HomeWidgets.pin(pin) && mounted) {
        _message(
            'Удерживай свободное место на главном экране и выбери виджеты МЭШап.');
      }
    } on PlatformException {
      if (mounted) _message('Android не смог добавить виджет.');
    } on MissingPluginException {
      if (mounted) _message('В этой сборке виджеты недоступны.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ctrl,
        builder: (context, _) {
          final subjects = {
            for (final subject in widget.ctrl.subjects)
              subject.subjectId: subject.subjectName,
          };
          final protected = widget.ctrl.isPinEnabled;
          final enabled = _enabled == true && !protected;
          final thresholdRule =
              _rule == WidgetRule.atLeast || _rule == WidgetRule.below;
          return Scaffold(
            appBar: AppBar(title: const Text('Виджеты Android')),
            body: _enabled == null
                ? const Center(child: CircularProgressIndicator())
                : Form(
                    key: _form,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title:
                              const Text('Показывать данные на главном экране'),
                          subtitle: Text(protected
                              ? 'При включённом PIN-коде данные в виджетах скрыты.'
                              : 'Расписание и оценки видны всем, кто может открыть главный экран. Данные обновляются вместе с дневником.'),
                          value: enabled,
                          onChanged: protected || _saving
                              ? null
                              : (value) => setState(() => _enabled = value),
                        ),
                        const SizedBox(height: 12),
                        Text('Добавить виджет',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: enabled && !_saving
                                  ? () => _save(pin: 'schedule')
                                  : null,
                              icon: const Icon(Icons.calendar_today_outlined),
                              label: const Text('Расписание'),
                            ),
                            OutlinedButton.icon(
                              onPressed: enabled && !_saving
                                  ? () => _save(pin: 'marks')
                                  : null,
                              icon: const Icon(Icons.grade_outlined),
                              label: const Text('Оценки'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Text('График среднего балла',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<int>(
                          initialValue:
                              subjects.containsKey(_subject) ? _subject : null,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Предмет'),
                          items: [
                            for (final subject in subjects.entries)
                              DropdownMenuItem(
                                value: subject.key,
                                child: Text(subject.value,
                                    overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _subject = value),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _title,
                          maxLength: 80,
                          decoration: const InputDecoration(
                              labelText: 'Подпись над графиком'),
                        ),
                        DropdownButtonFormField<WidgetRule>(
                          initialValue: _rule,
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: 'Правило подписи'),
                          items: const [
                            DropdownMenuItem(
                                value: WidgetRule.none,
                                child: Text('Постоянная подпись')),
                            DropdownMenuItem(
                                value: WidgetRule.rising,
                                child: Text(
                                    'Балл вырос с предыдущего дня с оценками')),
                            DropdownMenuItem(
                                value: WidgetRule.atLeast,
                                child: Text('Балл не ниже порога')),
                            DropdownMenuItem(
                                value: WidgetRule.below,
                                child: Text('Балл ниже порога')),
                          ],
                          onChanged: (value) =>
                              setState(() => _rule = value ?? WidgetRule.none),
                        ),
                        if (thresholdRule) ...[
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _threshold,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                                labelText: 'Порог (от 2 до 5)'),
                            validator: (_) {
                              final limit = _limit;
                              if (limit == null ||
                                  !limit.isFinite ||
                                  limit < 2 ||
                                  limit > 5) {
                                return 'Введи число от 2 до 5';
                              }
                              return null;
                            },
                          ),
                        ],
                        if (_rule != WidgetRule.none) ...[
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _yes,
                            maxLength: 80,
                            decoration: const InputDecoration(
                                labelText: 'Если условие выполнено'),
                          ),
                          TextFormField(
                            controller: _no,
                            maxLength: 80,
                            decoration: const InputDecoration(
                                labelText: 'Если условие не выполнено'),
                          ),
                        ],
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: enabled && !_saving
                              ? () => _save(pin: 'graph')
                              : null,
                          icon: const Icon(Icons.show_chart_rounded),
                          label: const Text('Добавить график на главный экран'),
                        ),
                        FilledButton(
                          onPressed: _saving ? null : _save,
                          child: const Text('Сохранить настройки'),
                        ),
                      ],
                    ),
                  ),
          );
        },
      );
}

import 'package:flutter/material.dart';
import 'studio_pick.dart';
import '../../core/models/app_settings.dart';
import '../../state/app_controller.dart';
import '../screens/rules_registry_screen.dart';

class StudioSettings extends StatelessWidget {
  final AppController ctrl;
  const StudioSettings(this.ctrl, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final style = ctrl.settings.interactions;
        return Scaffold(
            appBar: AppBar(title: ChromeTitle(ctrl, 'studio', 'Жесты, цвета и подписи')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.rule_rounded),
                  title: const Text('Реестр правил'),
                  subtitle: Text(
                      'Просмотр и правка всех правил: ${style.bindings.length} жестов, ${style.colors.length + style.rules.where((r) => r.effect == DisplayEffect.color).length} цветов, ${style.rules.where((r) => r.effect == DisplayEffect.label).length} подписей'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => RulesRegistryScreen(ctrl: ctrl)))),
              const Text(
                  'Включите режим, затем перейдите в дневник. «Готово» завершает настройку; подписи, цвета и действия сохраняются.'),
              SwitchListTile(
                  title: const Text('Обучать жесты'),
                  subtitle: Text(
                      'Свайп → действие для экрана или блока. Назначено: ${style.bindings.length}'),
                  value: ctrl.studioMode == StudioMode.gestures,
                  onChanged: (v) => ctrl
                      .setStudioMode(v ? StudioMode.gestures : StudioMode.off)),
              SwitchListTile(
                  title: const Text('Выбирать цвета касанием'),
                  subtitle: Text(
                      'Карточки рейтинга, предметов и ярлыков: текст или фон. Изменено: ${style.colors.length + style.rules.where((r) => r.effect == DisplayEffect.color).length}'),
                  value: ctrl.studioMode == StudioMode.colors,
                  onChanged: (v) => ctrl
                      .setStudioMode(v ? StudioMode.colors : StudioMode.off)),
              SwitchListTile(
                  title: const Text('Менять подписи касанием'),
                  subtitle: const Text(
                      'Своё название на кнопке или у урока. Данные МЭШ останутся прежними.'),
                  value: ctrl.studioMode == StudioMode.labels,
                  onChanged: (v) => ctrl
                      .setStudioMode(v ? StudioMode.labels : StudioMode.off)),
              CheckboxListTile(
                  title: const Text('Автоматический баланс цветов'),
                  subtitle: const Text(
                      'При необходимости подбирать контраст текста и кнопок к новому фону.'),
                  value: style.autoContrast,
                  onChanged: (v) => ctrl.updateSettings(ctrl.settings.copyWith(
                      interactions: style.copyWith(autoContrast: v == true)))),
              for (final kind in ['жесты', 'цвета', 'подписи'])
                if (kind == 'жесты'
                    ? style.bindings.isNotEmpty
                    : kind == 'цвета'
                        ? style.colors.isNotEmpty ||
                            style.rules
                                .any((r) => r.effect == DisplayEffect.color)
                        : style.rules
                            .any((r) => r.effect == DisplayEffect.label))
                  ListTile(
                      leading: const Icon(Icons.restart_alt),
                      title: Text('Сбросить $kind'),
                      onTap: () async {
                        final yes = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                                    title: Text('Сбросить $kind?'),
                                    actions: [
                                      TextButton(
                                          onPressed: () => Navigator.pop(c),
                                          child: const Text('Отмена')),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: const Text('Сбросить'))
                                    ]));
                        if (yes != true) return;
                        final current = ctrl.settings.interactions;
                        await ctrl.updateSettings(ctrl.settings.copyWith(
                            interactions: current.copyWith(
                                bindings: kind == 'жесты' ? {} : null,
                                colors: kind == 'цвета' ? {} : null,
                                rules: kind == 'жесты'
                                    ? null
                                    : current.rules
                                        .where((r) =>
                                            r.effect !=
                                            (kind == 'цвета'
                                                ? DisplayEffect.color
                                                : DisplayEffect.label))
                                        .toList())));
                      })
            ]));
      });
}

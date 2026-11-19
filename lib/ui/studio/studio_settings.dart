import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../state/app_controller.dart';

class StudioSettings extends StatelessWidget {
  final AppController ctrl;
  const StudioSettings(this.ctrl, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final style = ctrl.settings.interactions;
        return Scaffold(
            appBar: AppBar(title: const Text('Жесты и окрашивание')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              const Text(
                  'Включите режим, затем перейдите в дневник. «Готово» завершает настройку; выбранные цвета и действия остаются.'),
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
                      'Карточки рейтинга, предметов и ярлыков: текст или фон. Изменено: ${style.colors.length}'),
                  value: ctrl.studioMode == StudioMode.colors,
                  onChanged: (v) => ctrl
                      .setStudioMode(v ? StudioMode.colors : StudioMode.off)),
              for (final gestures in [true, false])
                if (gestures
                    ? style.bindings.isNotEmpty
                    : style.colors.isNotEmpty)
                  ListTile(
                      leading: const Icon(Icons.restart_alt),
                      title: Text(gestures
                          ? 'Сбросить назначения жестов'
                          : 'Сбросить выбранные цвета'),
                      onTap: () async {
                        final ok = await showDialog<bool>(
                            context: context,
                            builder: (c) => AlertDialog(
                                    title: Text(gestures
                                        ? 'Удалить все назначения жестов?'
                                        : 'Вернуть исходные цвета элементов?'),
                                    actions: [
                                      TextButton(
                                          onPressed: () => Navigator.pop(c),
                                          child: const Text('Отмена')),
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: const Text('Сбросить'))
                                    ]));
                        if (ok == true) {
                          final s = ctrl.settings.interactions;
                          await ctrl.updateSettings(ctrl.settings.copyWith(
                              interactions: InteractionStyle(
                                  bindings: gestures ? const {} : s.bindings,
                                  colors: gestures ? s.colors : const {})));
                        }
                      })
            ]));
      });
}

import 'package:flutter/material.dart';
import '../../../core/models/frog_presence.dart';
import '../../../state/app_controller.dart';

Future<void> showFrogPreferences(BuildContext context, AppController ctrl) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
        child: ListenableBuilder(
            listenable: ctrl,
            builder: (ctx, _) {
              final s = ctrl.settings, o = s.frogLife;
              Future<void> options(FrogLifeOptions v) =>
                  ctrl.updateSettings(ctrl.settings.copyWith(frogLife: v));
              return SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                const ListTile(
                    title: Text('Лягушка МЭШапа'),
                    subtitle: Text(
                        'Только на этом устройстве. Лягушка сама выбирает занятия. Коснитесь её, чтобы поздороваться.')),
                for (final mode in FrogPresence.values)
                  ListTile(
                      title: Text(mode.label),
                      subtitle: Text(mode.hint),
                      trailing: mode == s.frogPresence
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () async {
                        if (mode != ctrl.settings.frogPresence)
                          await ctrl.updateSettings(
                              ctrl.settings.copyWith(frogPresence: mode));
                        if (sheet.mounted) Navigator.pop(sheet);
                      }),
                if (s.frogPresence == FrogPresence.companion) ...[
                  const Divider(),
                  SwitchListTile(
                      title: const Text('Поживее'),
                      subtitle: const Text(
                          'Чаще меняет тихие занятия, но не говорит чаще.'),
                      value: o.lively,
                      onChanged: o.quiet
                          ? null
                          : (v) => options(o.copyWith(lively: v))),
                  SwitchListTile(
                      title: const Text('Реагировать на новые оценки'),
                      subtitle: const Text(
                          'Только в открытых оценках. Старые и исправленные оценки не комментирует.'),
                      value: o.gradeReactions,
                      onChanged: o.quiet
                          ? null
                          : (v) => options(o.copyWith(gradeReactions: v))),
                  SwitchListTile(
                      title: const Text('Замечать воспроизведение на телефоне'),
                      subtitle: const Text(
                          'На Android иногда надевает наушники, когда играет медиа. Не слышит звук и не знает, что играет.'),
                      value: o.mediaReactions,
                      onChanged: o.quiet
                          ? null
                          : (v) => options(o.copyWith(mediaReactions: v))),
                  SwitchListTile(
                      title: const Text('Реплики'),
                      subtitle: const Text('Короткий текст рядом с персонажем'),
                      value: o.speech,
                      onChanged: (v) => options(o.copyWith(speech: v))),
                  SwitchListTile(
                      title: const Text('Тихий режим'),
                      subtitle: const Text(
                          'Без самостоятельных жестов и реплик. Настройки доступны в профиле или по удержанию.'),
                      value: o.quiet,
                      onChanged: (v) => options(o.copyWith(quiet: v))),
                  SwitchListTile(
                      title: const Text('Уменьшить движение'),
                      subtitle: const Text(
                          'Неподвижные позы. Системное ограничение также учитывается.'),
                      value: o.reduceMotion,
                      onChanged: (v) => options(o.copyWith(reduceMotion: v))),
                  SwitchListTile(
                      title: const Text('Пиксельный облик'),
                      subtitle: const Text(
                          'Сохраняет пиксельный стиль во всех действиях'),
                      value: o.pixel,
                      onChanged: (v) => options(o.copyWith(pixel: v))),
                ],
              ]));
            })),
  );
}

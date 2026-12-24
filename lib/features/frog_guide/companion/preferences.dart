import 'package:flutter/material.dart';
import '../../../core/models/frog_presence.dart';
import '../../../state/app_controller.dart';
import 'media_presence.dart';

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
                      title: const Text('Реагировать на оценки'),
                      subtitle: const Text(
                          'Когда открываете оценку или появляется действительно новая. Без упрёков и оценок личности.'),
                      value: o.gradeReactions,
                      onChanged: o.quiet
                          ? null
                          : (v) => options(o.copyWith(gradeReactions: v))),
                  SwitchListTile(
                      title: const Text('Замечать воспроизведение на телефоне'),
                      subtitle: const Text(
                          'На Android надевает наушники, пока обнаружен активный медиапоток. Не слышит звук и не знает, что играет.'),
                      value: o.mediaReactions,
                      onChanged: o.quiet
                          ? null
                          : (v) => options(o.copyWith(mediaReactions: v))),
                  if (o.mediaReactions && !o.quiet) const _FrogMediaCheck(),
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
                  const Divider(),
                  const ListTile(
                    title: Text('Лягушка на вкладках'),
                    subtitle: Text(
                        'Для каждого раздела отдельно. Если выключить оба переключателя, лягушка там не появляется. Общий тихий режим и ограничения движения также действуют.'),
                  ),
                  for (final (place, title) in const [
                    ('schedule', 'Расписание'),
                    ('homework', 'Задания'),
                    ('grades', 'Оценки'),
                    ('events', 'События'),
                    ('school', 'Школа и календарь'),
                    ('profile', 'Профиль'),
                    ('reader', 'Читалка'),
                  ])
                    ListTile(
                      dense: true,
                      title: Text(title),
                      subtitle: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          FilterChip(
                            key: ValueKey('frog.tab.$place.motion'),
                            label: const Text('Прыжки'),
                            selected: o.movementAllowed(place),
                            onSelected: (v) => options(ctrl.settings.frogLife
                                .withTab(place, movement: v)),
                          ),
                          FilterChip(
                            key: ValueKey('frog.tab.$place.speech'),
                            label: const Text('Реплики'),
                            selected: o.tabSpeechAllowed(place),
                            onSelected: (v) => options(ctrl.settings.frogLife
                                .withTab(place, comments: v)),
                          ),
                        ],
                      ),
                    ),
                ],
              ]));
            })),
  );
}

/// One explicit local check; no polling, identity, persistence, or reporting.
class _FrogMediaCheck extends StatefulWidget {
  const _FrogMediaCheck();
  @override
  State<_FrogMediaCheck> createState() => _FrogMediaCheckState();
}

class _FrogMediaCheckState extends State<_FrogMediaCheck>
    with WidgetsBindingObserver {
  FrogMediaDiagnostic? result;
  bool busy = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && mounted) {
      revision++;
      setState(() {
        result = null;
        busy = false;
      });
    }
  }

  @override
  void dispose() {
    revision++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> check() async {
    if (busy || ModalRoute.isCurrentOf(context) == false) return;
    final request = ++revision;
    setState(() {
      busy = true;
      result = null;
    });
    FrogMediaDiagnostic? r;
    try {
      r = await readFrogMediaDiagnostic().timeout(const Duration(seconds: 2));
    } catch (_) {
      r = const FrogMediaDiagnostic(
          null, null, null, FrogMediaStatus.unavailable);
    }
    if (!mounted ||
        request != revision ||
        ModalRoute.isCurrentOf(context) == false) return;
    setState(() {
      busy = false;
      result = r;
    });
  }

  String flag(bool? v) => v == null
      ? 'не определено'
      : v
          ? 'да'
          : 'нет';

  @override
  Widget build(BuildContext context) {
    final r = result;
    return ListTile(
      title: TextButton(
        key: const ValueKey('frog.media.check'),
        onPressed: busy ? null : check,
        child: Text(busy ? 'Проверяем…' : 'Проверить медиапоток'),
      ),
      subtitle: Text(r == null
          ? 'Включите музыку в другом приложении, вернитесь сюда и нажмите. Результат только на экране.'
          : 'Поток Android: ${flag(r.streamActive)}. Активное медиа: ${flag(r.mediaActive)}. Итоговый медиасигнал: ${flag(r.active)}.\n${switch (r.status) {
              FrogMediaStatus.active => 'Воспроизведение обнаружено.',
              FrogMediaStatus.inactive => 'Активный медиапоток не обнаружен.',
              FrogMediaStatus.notFocused ||
              FrogMediaStatus.notResumed =>
                'Вернитесь в активное окно и повторите.',
              FrogMediaStatus.partial => 'Один из сигналов недоступен.',
              _ => 'Системный сигнал недоступен на этом устройстве.'
            }}'),
    );
  }
}

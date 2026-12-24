import 'package:flutter/material.dart';
import '../../../core/models/frog_presence.dart';
import '../../../state/app_controller.dart';
import 'media_presence.dart';
import 'inspector.dart';
import 'models.dart';
import 'brain.dart';
import 'conversation.dart';
import '../../local_reader/reader_store.dart';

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
                        'Только на этом устройстве. Лягушка сама выбирает занятия. Коснитесь её, чтобы открыть короткий приватный диалог.')),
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
                  ExpansionTile(
                      title: const Text('Какие оценки замечать'),
                      children: [
                        for (final (label, value, update)
                            in <(String, bool, FrogLifeOptions Function(bool))>[
                          (
                            'Новые и изменённые',
                            o.newMarks,
                            (v) => o.copyWith(newMarks: v)
                          ),
                          (
                            'Открытая оценка',
                            o.openMarks,
                            (v) => o.copyWith(openMarks: v)
                          ),
                          (
                            'Изменение среднего',
                            o.avgMarks,
                            (v) => o.copyWith(avgMarks: v)
                          ),
                          (
                            'Виртуальные (отдельно)',
                            o.virtualMarks,
                            (v) => o.copyWith(virtualMarks: v)
                          ),
                          (
                            'Реакция текстом',
                            o.gradeText,
                            (v) => o.copyWith(gradeText: v)
                          ),
                          (
                            'Реакция движением',
                            o.gradeMotion,
                            (v) => o.copyWith(gradeMotion: v)
                          )
                        ])
                          SwitchListTile(
                              title: Text(label),
                              value: value,
                              onChanged: o.gradeReactions && !o.quiet
                                  ? (v) => options(update(v))
                                  : null),
                        Wrap(spacing: 6, children: [
                          for (var mark = 1; mark <= 5; mark++)
                            FilterChip(
                                label: Text(mark.toString()),
                                selected: o.respondsValue(mark),
                                onSelected: o.gradeReactions
                                    ? (v) => options(o.copyWith(
                                        gradeValues: v
                                            ? o.gradeValues | (1 << mark)
                                            : o.gradeValues & ~(1 << mark)))
                                    : null)
                        ])
                      ]),
                  SwitchListTile(
                      title: const Text('Книжные рекомендации'),
                      subtitle: const Text(
                          'Только поиск по добровольно выбранной теме, без истории дневника.'),
                      value: o.recommendations,
                      onChanged: (v) =>
                          options(o.copyWith(recommendations: v))),
                  const ListTile(
                      title: Text('Лягушка на вкладках'),
                      subtitle: Text(
                          'Можно оставить присутствие, но выключить прыжки, реплики или самостоятельные занятия.')),
                  for (final (place, title) in const [
                    ('schedule', 'Расписание'),
                    ('homework', 'Задания'),
                    ('grades', 'Оценки'),
                    ('events', 'События'),
                    ('school', 'Школа и календарь'),
                    ('profile', 'Профиль'),
                    ('reader', 'Читалка')
                  ])
                    ExpansionTile(title: Text(title), children: [
                      for (final (tag, label, value, cb) in <(
                        String,
                        String,
                        bool,
                        FrogLifeOptions Function(bool)
                      )>[
                        (
                          'present',
                          'Появляться',
                          o.presenceAllowed(place),
                          (v) => o.withFeature(place, 'presence', v)
                        ),
                        (
                          'motion',
                          'Движение',
                          o.movementAllowed(place),
                          (v) => o.withTab(place, movement: v)
                        ),
                        (
                          'jumps',
                          'Прыжки',
                          o.jumpsAllowed(place),
                          (v) => o.withFeature(place, 'jumps', v)
                        ),
                        (
                          'speech',
                          'Реплики',
                          o.tabSpeechAllowed(place),
                          (v) => o.withTab(place, comments: v)
                        ),
                        (
                          'events',
                          'Замечать события',
                          o.eventsAllowed(place),
                          (v) => o.withFeature(place, 'events', v)
                        ),
                        (
                          'idle',
                          'Самостоятельные занятия',
                          o.idleAllowed(place),
                          (v) => o.withFeature(place, 'idle', v)
                        )
                      ])
                        SwitchListTile(
                            key: ValueKey('frog.tab.' + place + '.' + tag),
                            title: Text(label),
                            value: value,
                            onChanged:
                                tag == 'present' || o.presenceAllowed(place)
                                    ? (v) => options(cb(v))
                                    : null)
                    ]),
                  const Divider(),
                  ListTile(
                      title: const Text('Поговорить с лягушкой'),
                      trailing: const Icon(Icons.chat_bubble_outline),
                      onTap: () => showFrogConversation(ctx, ctrl)),
                  ListTile(
                      title: const Text('Локальные модели'),
                      subtitle: const Text(
                          'Необязательная загрузка · расход памяти до нескольких ГБ'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(ctx).push(
                          MaterialPageRoute<void>(
                              builder: (_) => FrogModelsPage(ctrl: ctrl)))),
                  ExpansionTile(
                      title: const Text('Что она обо мне помнит'),
                      subtitle: const Text(
                          'Только выбранные интересы. Не запоминает оценки и переписку.'),
                      children: [_Interests(ctrl: ctrl)]),
                  ListTile(
                      title: const Text('Атлас движений'),
                      trailing: const Icon(Icons.animation),
                      onTap: () => Navigator.of(ctx).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const FrogInspector()))),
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

class _Interests extends StatefulWidget {
  const _Interests({required this.ctrl});
  final AppController ctrl;
  @override
  State<_Interests> createState() => _InterestsState();
}

class _InterestsState extends State<_Interests> with WidgetsBindingObserver {
  String? owner;
  Set<String> values = {};
  bool busy = false, foreground = true;
  String? notice;
  int token = 0;
  bool get valid =>
      mounted &&
      foreground &&
      owner != null &&
      owner == readerOwnerForSession(widget.ctrl.session) &&
      !widget.ctrl.isAppLocked &&
      widget.ctrl.settings.frogPresence == FrogPresence.companion;
  @override
  void initState() {
    super.initState();
    owner = readerOwnerForSession(widget.ctrl.session);
    widget.ctrl.addListener(check);
    WidgetsBinding.instance.addObserver(this);
    load('memoryGet');
  }

  void check() {
    if (!valid && mounted) {
      token++;
      setState(() {
        values = {};
        busy = false;
        notice = null;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    foreground = s == AppLifecycleState.resumed;
    if (foreground && valid) {
      load('memoryGet');
    } else {
      check();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.ctrl.removeListener(check);
    token++;
    super.dispose();
  }

  Future<void> load(String mode, [Set<String> desired = const {}]) async {
    if (!valid || busy) return;
    final ticket = ++token;
    setState(() => busy = true);
    final got = owner == 'demo'
        ? (mode == 'memorySet'
            ? desired
            : mode == 'memoryClear'
                ? <String>{}
                : values)
        : await FrogMemory.call(mode, owner!, desired);
    if (valid && ticket == token)
      setState(() {
        busy = false;
        values = got ?? {};
        notice = got == null
            ? 'На этом устройстве приватная память недоступна.'
            : owner == 'demo'
                ? 'Демо: только до закрытия настроек.'
                : null;
      });
  }

  @override
  Widget build(BuildContext context) => !valid
      ? const SizedBox.shrink()
      : Column(children: [
          Wrap(spacing: 6, children: [
            for (final v in FrogMemory.interests)
              FilterChip(
                  label: Text(v),
                  selected: values.contains(v),
                  onSelected: busy
                      ? null
                      : (yes) => load('memorySet',
                          yes ? {...values, v} : ({...values}..remove(v))))
          ]),
          TextButton(
              onPressed: busy ? null : () => load('memoryClear'),
              child: const Text('Очистить память')),
          if (notice != null) Text(notice!)
        ]);
}

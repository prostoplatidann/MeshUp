import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/app_settings.dart';
import '../../core/services/app_updater_service.dart';
import '../../state/app_controller.dart';

/// Local installation-level marker. No profile or session data is persisted.
class DiaryGuide {
  static const _key = 'diary.guide.seenVersion';
  static const _version = AppUpdaterService.currentVersion;

  static String currentNotes(String changelog) {
    final sections = changelog.split(RegExp(r'^##\s+', multiLine: true));
    for (final section in sections.skip(1)) {
      final end = section.indexOf('\n');
      if (end < 0 ||
          section.substring(0, end).split(RegExp(r'\s')).first != _version)
        continue;
      return GitHubReleaseInfo(
        version: _version,
        tagName: 'v$_version',
        releaseNotes: section.substring(end + 1),
      ).displayNotes;
    }
    return '';
  }

  static bool available(AppController ctrl, {bool automatic = false}) =>
      (ctrl.isAuthenticated || ctrl.isDemo) &&
      !ctrl.isAppLocked &&
      (!automatic || !ctrl.isDemo) &&
      !ctrl.authExpiredNotice;

  static Future<void> show(BuildContext context, AppController ctrl,
      {bool automatic = false}) async {
    if (!available(ctrl, automatic: automatic)) return;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      // The guide is optional and must not prevent opening the diary.
      if (automatic) return;
    }
    if (!context.mounted ||
        !available(ctrl, automatic: automatic) ||
        ModalRoute.of(context)?.isCurrent == false) return;
    final seen = prefs?.get(_key);
    if (automatic && seen == _version) return;
    String notes = '';
    if (automatic && seen is String) {
      try {
        notes = currentNotes(
            await DefaultAssetBundle.of(context).loadString('CHANGELOG.md'));
      } catch (_) {
        return;
      }
      if (notes.isEmpty ||
          !context.mounted ||
          !available(ctrl, automatic: true) ||
          ModalRoute.of(context)?.isCurrent == false) return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => _GuideDialog(ctrl, notes),
    );
    if (ctrl.isDemo) return;
    try {
      await prefs?.setString(_key, _version);
    } catch (_) {
      // A missed marker only means the tips may be offered again.
    }
  }
}

class _GuideDialog extends StatefulWidget {
  final AppController ctrl;
  final String notes;
  const _GuideDialog(this.ctrl, this.notes);

  @override
  State<_GuideDialog> createState() => _GuideDialogState();
}

class _GuideDialogState extends State<_GuideDialog> {
  late final AppSettings initial = widget.ctrl.settings;
  late bool compact = initial.compactCards;
  late bool average = initial.showSubjectAverages;
  late LessonMaterialMode materials = initial.materialMode;
  late bool setup = widget.notes.isEmpty;
  late bool touring = setup;
  bool saving = false;
  bool failed = false;

  Future<void> save() async {
    if (saving || !DiaryGuide.available(widget.ctrl)) return;
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      await widget.ctrl.updateSettings(widget.ctrl.settings.copyWith(
        compactCards: compact,
        showSubjectAverages: average,
        materialMode: materials,
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted)
        setState(() {
          saving = false;
          failed = true;
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(touring
            ? 'Знакомство с дневником'
            : setup
                ? 'Быстрая настройка'
                : 'Что нового в ${AppUpdaterService.currentVersion}'),
        content: touring
            ? DiaryTour(onFinish: () => setState(() => touring = false))
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!setup) Text(widget.notes),
                  if (setup) ...[
                    const Text(
                        'В разделе «Оценки и калькулятор» можно настроить фон и контур оценок.'),
                    const Divider(height: 24),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Компактные карточки'),
                      value: compact,
                      onChanged:
                          saving ? null : (v) => setState(() => compact = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Средний балл по предмету'),
                      value: average,
                      onChanged:
                          saving ? null : (v) => setState(() => average = v),
                    ),
                    if (initial.showCdzButtons) ...[
                      const Text('Материалы к уроку'),
                      DropdownButton<LessonMaterialMode>(
                        isExpanded: true,
                        value: materials,
                        items: [
                          for (final m in LessonMaterialMode.values)
                            DropdownMenuItem(
                                value: m,
                                child: Text(m.label,
                                    overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: saving
                            ? null
                            : (v) {
                                if (v != null) setState(() => materials = v);
                              },
                      ),
                    ],
                    TextButton.icon(
                        onPressed: saving
                            ? null
                            : () => setState(() => touring = true),
                        icon: const Icon(Icons.replay),
                        label: const Text('Повторить показ')),
                    const Text('Вернуться сюда можно из профиля.'),
                    if (failed)
                      const Text('Настройки не сохранены. Попробуй ещё раз.'),
                  ],
                ],
              ),
        actions: touring
            ? [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Пропустить всё')),
                FilledButton(
                    onPressed: () => setState(() => touring = false),
                    child: const Text('К настройке')),
              ]
            : [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(context),
                  child: Text(setup ? 'Пропустить' : 'Закрыть'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : setup
                          ? save
                          : () => setState(() => setup = true),
                  child: Text(setup ? 'Сохранить' : 'Настроить'),
                ),
              ],
      );
}

/// A simulation, isolated from the user's account and notification settings.
class DiaryTour extends StatefulWidget {
  const DiaryTour({super.key, required this.onFinish});
  final VoidCallback onFinish;
  @override
  State<DiaryTour> createState() => _DiaryTourState();
}

class _DiaryTourState extends State<DiaryTour> {
  static const steps = [
    (
      'Расписание',
      'Математика',
      Icons.menu_book_outlined,
      'Нажми на урок, чтобы увидеть задание и оценки.'
    ),
    (
      'Оценки',
      'Математика',
      Icons.calculate_outlined,
      'Открой предмет, чтобы узнать, сколько оценок осталось до аттестации.'
    ),
    (
      'Профиль',
      'Оценки и калькулятор',
      Icons.palette_outlined,
      'Здесь можно изменить фон оценок и добавить контур.'
    ),
    ('Дневник', 'Школа', Icons.school_outlined, 'Открой раздел «Школа».'),
    (
      'Школа',
      'Олимпиады',
      Icons.emoji_events_outlined,
      'Выбери олимпиады, чтобы увидеть свой план.'
    ),
    (
      'Олимпиады',
      'Мой план',
      Icons.tune_rounded,
      'Нажми на значок фильтра вверху.'
    ),
    (
      'Подбор и уведомления',
      'Интересы',
      Icons.favorite_outline,
      'Укажи интересы и выбери, о чём напоминать.'
    ),
  ];
  Timer? timer;
  int index = 0;
  bool press = false;
  bool? reduced;
  bool playing = false;
  bool get last => index == steps.length - 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final manual = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (reduced == manual) return;
    reduced = manual;
    playing = !manual;
    schedule();
  }

  void schedule() {
    timer?.cancel();
    if (!playing) return;
    timer = Timer(Duration(milliseconds: press ? 650 : 3000), () {
      if (last) {
        widget.onFinish();
        return;
      }
      setState(() {
        if (press) index++;
        press = !press;
      });
      schedule();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (title, item, icon, hint) = steps[index];
    final colors = Theme.of(context).colorScheme;
    final duration = Duration(milliseconds: reduced! ? 0 : 320);
    return SizedBox(
        width: 320,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Пример · ${index + 1} из ${steps.length}',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              ExcludeSemantics(
                  child: ClipRect(
                      child: AnimatedSwitcher(
                          duration: duration,
                          transitionBuilder: (child, animation) =>
                              SlideTransition(
                                  position: Tween(
                                          begin: const Offset(.35, 0),
                                          end: Offset.zero)
                                      .animate(animation),
                                  child: FadeTransition(
                                      opacity: animation, child: child)),
                          child: Container(
                              key: ValueKey(index),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                  color: colors.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(18)),
                              child: Column(children: [
                                Row(children: [
                                  Expanded(
                                      child: Text(title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium)),
                                  if (icon == Icons.tune_rounded)
                                    target(icon, colors, duration)
                                ]),
                                const SizedBox(height: 12),
                                Material(
                                    color: colors.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    child: Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Row(children: [
                                          if (icon != Icons.tune_rounded)
                                            target(icon, colors, duration),
                                          const SizedBox(width: 6),
                                          Expanded(child: Text(item))
                                        ]))),
                                if (index == 0)
                                  const Text('Домашнее задание · № 12'),
                                if (index == 1)
                                  const Text('До аттестации · ещё 2 оценки'),
                                if (index == 2)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 8),
                                    child: Chip(
                                        label: Text('5'),
                                        side: BorderSide(
                                            color: Colors.green, width: 2)),
                                  ),
                                if (last)
                                  const Padding(
                                      padding: EdgeInsets.all(8),
                                      child: Text('Уведомления')),
                              ]))))),
              const SizedBox(height: 12),
              Semantics(liveRegion: true, child: Text(hint)),
              Wrap(children: [
                if (!reduced!)
                  IconButton(
                      tooltip: playing ? 'Пауза' : 'Продолжить',
                      icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                      onPressed: () {
                        setState(() {
                          playing = !playing;
                          press = false;
                        });
                        schedule();
                      }),
                IconButton(
                    tooltip: 'Назад',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: index == 0 ? null : () => move(-1)),
                TextButton(
                    onPressed: last ? widget.onFinish : () => move(1),
                    child: Text(last ? 'Готово' : 'Далее')),
              ]),
            ]));
  }

  void move(int delta) {
    setState(() {
      index += delta;
      press = false;
      playing = false;
    });
    schedule();
  }

  Widget target(IconData icon, ColorScheme colors, Duration duration) =>
      Stack(clipBehavior: Clip.none, children: [
        AnimatedContainer(
            duration: duration,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: press ? colors.primary : colors.primaryContainer),
            child: Icon(icon,
                color: press ? colors.onPrimary : colors.onPrimaryContainer)),
        if (!last)
          AnimatedPositioned(
              duration: duration,
              right: press ? 2 : -4,
              bottom: press ? 0 : -9,
              child: Icon(Icons.touch_app,
                  size: 21,
                  color: colors.onSurface,
                  shadows: [Shadow(color: colors.surface, blurRadius: 3)])),
      ]);
}

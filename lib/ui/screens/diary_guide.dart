import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/app_settings.dart';
import '../../core/services/app_updater_service.dart';
import '../../state/app_controller.dart';

/// Local installation-level marker. No profile or session data is persisted.
class DiaryGuide {
  static const _key = 'diary.guide.seenVersion';
  static const _version = AppUpdaterService.currentVersion;

  static bool available(AppController ctrl) =>
      ctrl.isAuthenticated &&
      !ctrl.isAppLocked &&
      !ctrl.isDemo &&
      !ctrl.authExpiredNotice;

  static Future<void> show(BuildContext context, AppController ctrl,
      {bool automatic = false}) async {
    if (!available(ctrl)) return;
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      // The guide is optional and must not prevent opening the diary.
      if (automatic) return;
    }
    if (!context.mounted ||
        !available(ctrl) ||
        ModalRoute.of(context)?.isCurrent == false) return;
    final seen = prefs?.get(_key);
    if (automatic && seen == _version) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _GuideDialog(ctrl, automatic && seen is String),
    );
    try {
      await prefs?.setString(_key, _version);
    } catch (_) {
      // A missed marker only means the tips may be offered again.
    }
  }
}

class _GuideDialog extends StatefulWidget {
  final AppController ctrl;
  final bool tipsOnly;
  const _GuideDialog(this.ctrl, this.tipsOnly);

  @override
  State<_GuideDialog> createState() => _GuideDialogState();
}

class _GuideDialogState extends State<_GuideDialog> {
  late final AppSettings initial = widget.ctrl.settings;
  late bool compact = initial.compactCards;
  late bool average = initial.showSubjectAverages;
  late LessonMaterialMode materials = initial.materialMode;
  late bool setup = !widget.tipsOnly;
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
        title: Text(setup
            ? 'Быстрая настройка'
            : 'Что нового в ${AppUpdaterService.currentVersion}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Школа → Олимпиады → Мой план',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text(
                'Для подбора олимпиад и настройки уведомлений нажми фильтр вверху раздела «Олимпиады».'),
            const SizedBox(height: 12),
            const Text(
                'Сколько оценок осталось до аттестации, теперь видно внутри предмета.'),
            if (setup) ...[
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Компактные карточки'),
                value: compact,
                onChanged: saving ? null : (v) => setState(() => compact = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Средний балл по предмету'),
                value: average,
                onChanged: saving ? null : (v) => setState(() => average = v),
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
                          child:
                              Text(m.label, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: saving
                      ? null
                      : (v) {
                          if (v != null) setState(() => materials = v);
                        },
                ),
              ],
              const Text('Вернуться сюда можно из профиля.'),
              if (failed)
                const Text('Настройки не сохранены. Попробуй ещё раз.'),
            ],
          ],
        ),
        actions: [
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

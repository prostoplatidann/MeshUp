import 'package:flutter/material.dart';
import '../../core/models/app_settings.dart';
import '../../core/theme/mesh_theme.dart';
import '../../state/app_controller.dart';
import '../../ui/widgets/mesh_color_picker.dart';
import 'appearance_preview.dart';

class AppearanceEditor extends StatelessWidget {
  final AppController ctrl;
  final Widget visibility;
  final VoidCallback onBlocks, onStudio;
  const AppearanceEditor(
      {super.key,
      required this.ctrl,
      required this.visibility,
      required this.onBlocks,
      required this.onStudio});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final s = ctrl.settings;
        final palette = MeshTheme.paletteFor(s);
        final accent = MeshTheme.accentFor(s);
        void apply(AppSettings next) => ctrl.updateSettings(next);
        return Scaffold(
          appBar: AppBar(title: const Text('Оформление')),
          body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
              children: [
                AppearancePreview(settings: s),
                const _Heading('Тема'),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  for (final p in MeshTheme.presets.values)
                    ChoiceChip(
                      avatar: CircleAvatar(
                          backgroundColor: p.bg,
                          child: CircleAvatar(
                              radius: 5, backgroundColor: p.defaultAccent)),
                      label: Text(p.label),
                      selected: p.id == s.themePreset,
                      onSelected: (selected) {
                        if (selected) {
                          apply(s.copyWith(
                              themePreset: p.id,
                              clearCustomAccent: true,
                              clearCustomBlockColor: true));
                        }
                      },
                    ),
                ]),
                const _Heading('Цвета'),
                Card(
                    child: Column(children: [
                  _ColorRow(
                      label: 'Акцент',
                      color: accent,
                      onPick: (c) => apply(ctrl.settings
                          .copyWith(customAccentColor: c.toARGB32())),
                      onReset: s.customAccentColor == null
                          ? null
                          : () => apply(s.copyWith(clearCustomAccent: true))),
                  _ColorRow(
                      label: 'Фон карточек',
                      color: MeshTheme.blockFillFor(s),
                      onPick: (c) => apply(ctrl.settings
                          .copyWith(customBlockColor: c.toARGB32())),
                      onReset: s.customBlockColor == null
                          ? null
                          : () =>
                              apply(s.copyWith(clearCustomBlockColor: true))),
                  SwitchListTile(
                      title: const Text('Обводка всех карточек'),
                      subtitle:
                          const Text('Выделение по правилам работает отдельно'),
                      value: MeshTheme.blockBorderFor(s).a > 0,
                      onChanged: (v) => apply(s.copyWith(
                          customBlockBorderColor: v
                              ? palette.border.toARGB32()
                              : AppSettings.borderlessSentinel))),
                  if (MeshTheme.blockBorderFor(s).a > 0)
                    _ColorRow(
                        label: 'Цвет обводки',
                        color: MeshTheme.blockBorderFor(s),
                        onPick: (c) => apply(ctrl.settings
                            .copyWith(customBlockBorderColor: c.toARGB32()))),
                  ListTile(
                      title: const Text('Правила выделения и толщина'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: onBlocks),
                ])),
                const _Heading('Текст и карточки'),
                Card(
                    child: Column(children: [
                  _Adjustment(
                      label: 'Размер текста',
                      value: s.fontScale,
                      min: 0.85,
                      max: 1.2,
                      divisions: 7,
                      format: (v) => '${(v * 100).round()}%',
                      onChange: (v) =>
                          apply(ctrl.settings.copyWith(fontScale: v))),
                  _Adjustment(
                      label: 'Скругление',
                      value: s.cardRadius,
                      min: 10,
                      max: 26,
                      divisions: 16,
                      format: (v) => '${v.round()}',
                      onChange: (v) =>
                          apply(ctrl.settings.copyWith(cardRadius: v))),
                  _Adjustment(
                      label: 'Интервал между разделами',
                      value: s.sectionSpacing,
                      min: 6,
                      max: 28,
                      divisions: 11,
                      format: (v) => '${v.round()}',
                      onChange: (v) =>
                          apply(ctrl.settings.copyWith(sectionSpacing: v))),
                  SwitchListTile(
                      title: const Text('Компактные карточки'),
                      value: s.compactCards,
                      onChanged: (v) => apply(s.copyWith(compactCards: v))),
                ])),
                const _Heading('Отдельные элементы'),
                visibility,
                ListTile(
                    leading: const Icon(Icons.touch_app_outlined),
                    title: const Text('Жесты, цвета и подписи'),
                    subtitle: const Text(
                        'Настроить отдельный урок или элемент экрана'),
                    onTap: onStudio),
                TextButton.icon(
                    onPressed: () async {
                      final yes = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                                  title: const Text('Сбросить оформление?'),
                                  content: const Text(
                                      'Вернутся стандартная тема, цвета, размер текста и форма карточек. Правила выделения и цели останутся.'),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        child: const Text('Отмена')),
                                    FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Сбросить'))
                                  ]));
                      if (yes == true && context.mounted)
                        apply(resetAppearance(ctrl.settings));
                    },
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Сбросить оформление')),
              ]),
        );
      });
}

AppSettings resetAppearance(AppSettings s) {
  const defaults = AppSettings();
  return s.copyWith(
      themePreset: defaults.themePreset,
      clearCustomAccent: true,
      clearCustomBlockColor: true,
      clearCustomBlockBorderColor: true,
      blockBorderWidth: defaults.blockBorderWidth,
      compactCards: defaults.compactCards,
      fontScale: defaults.fontScale,
      sectionSpacing: defaults.sectionSpacing,
      cardRadius: defaults.cardRadius);
}

class _Heading extends StatelessWidget {
  final String title;
  const _Heading(this.title);
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium));
}

class _ColorRow extends StatelessWidget {
  final String label;
  final Color color;
  final ValueChanged<Color> onPick;
  final VoidCallback? onReset;
  const _ColorRow(
      {required this.label,
      required this.color,
      required this.onPick,
      this.onReset});
  @override
  Widget build(BuildContext context) => ListTile(
      leading: CircleAvatar(
          radius: 17,
          backgroundColor: color,
          child:
              Icon(Icons.colorize, size: 18, color: MeshTheme.onColor(color))),
      title: Text(label),
      trailing: onReset == null
          ? const Icon(Icons.chevron_right)
          : IconButton(
              tooltip: 'Вернуть цвет темы',
              onPressed: onReset,
              icon: const Icon(Icons.undo)),
      onTap: () async {
        final c = await showMeshColorPicker(context, initialColor: color);
        if (c != null && context.mounted) onPick(c.withValues(alpha: 1));
      });
}

class _Adjustment extends StatefulWidget {
  final String label;
  final double value, min, max;
  final int divisions;
  final String Function(double) format;
  final ValueChanged<double> onChange;
  const _Adjustment(
      {required this.label,
      required this.value,
      required this.min,
      required this.max,
      required this.divisions,
      required this.format,
      required this.onChange});
  @override
  State<_Adjustment> createState() => _AdjustmentState();
}

class _AdjustmentState extends State<_Adjustment> {
  double? drag;
  @override
  Widget build(BuildContext context) {
    final value = (drag ?? widget.value).clamp(widget.min, widget.max);
    return Column(children: [
      ListTile(title: Text(widget.label), trailing: Text(widget.format(value))),
      Slider(
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          value: value,
          semanticFormatterCallback: widget.format,
          onChanged: (v) => setState(() => drag = v),
          onChangeEnd: (v) {
            setState(() => drag = null);
            widget.onChange(v);
          }),
    ]);
  }
}

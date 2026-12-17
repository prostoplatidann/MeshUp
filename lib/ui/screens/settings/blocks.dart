part of '../settings_v15_pages.dart';

// ============================================================================
// 1. BLOCK FILL COLOR & BORDER / «TODAY» HIGHLIGHT CUSTOMIZATION (Item #2)
// ============================================================================

class BlockStylingSettingsPage extends StatelessWidget {
  final AppController ctrl;

  const BlockStylingSettingsPage({super.key, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final s = ctrl.settings;
        final palette = MeshTheme.paletteFor(s);
        final isDark = palette.brightness == Brightness.dark;
        final fillSwatches = isDark
            ? MeshTheme.darkBlockFillSwatches
            : MeshTheme.lightBlockFillSwatches;
        final now = DateTime.now();
        final isBorderless = MeshTheme.blockBorderFor(s).a == 0;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Блоки и обводка',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                              title: const Text('Сбросить оформление блоков?'),
                              content: const Text(
                                  'Свои рамки будут заменены стандартными правилами. Вернётся фон темы, обычная обводка отключится.'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Отмена')),
                                FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Сбросить'))
                              ]));
                  if (ok == true)
                    await ctrl.updateSettings(
                        ctrl.settings.resetBlockStyleDefaults());
                },
                child: const Text('Сбросить'),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
            children: [
              const _SectionCap('РАМКИ ПО ПРАВИЛАМ'),
              FrameRulesCard(ctrl: ctrl),
              const _SectionCap('ПРЕДПРОСМОТР НА СЕГОДНЯ'),
              for (final target in [FrameTarget.marks, FrameTarget.homework])
                Card(
                    shape: MeshTheme.blockShape(s,
                        frame: MeshTheme.frameFor(s, target, now, now: now)),
                    child: ListTile(
                        title: Text(target.label),
                        subtitle: Text(MeshDateUtils.dayMonthGenitive(now)))),

              // Block background color
              const _SectionCap('ЦВЕТ ФОНА БЛОКОВ'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text('Из темы (${palette.label})'),
                            selected: s.customBlockColor == null,
                            onSelected: (_) => ctrl.updateSettings(
                              s.copyWith(clearCustomBlockColor: true),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: fillSwatches.map((c) {
                          final argb = c.toARGB32();
                          final selected = s.customBlockColor == argb;
                          return _ColorDot(
                            color: c,
                            selected: selected,
                            showRing: true,
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(customBlockColor: argb),
                            ),
                          );
                        }).toList(),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.colorize),
                        label: const Text('Свой цвет'),
                        onPressed: () async {
                          final c = await showMeshColorPicker(context,
                              initialColor: MeshTheme.blockFillFor(s));
                          if (c != null && context.mounted) {
                            await ctrl.updateSettings(ctrl.settings.copyWith(
                                customBlockColor:
                                    c.withValues(alpha: 1).toARGB32()));
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Regular block border color & thickness
              const _SectionCap('ОБЫЧНАЯ ОБВОДКА И ТОЛЩИНА'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Цвет темы'),
                            selected: s.customBlockBorderColor ==
                                palette.border.toARGB32(),
                            onSelected: (_) => ctrl.updateSettings(
                              s.copyWith(
                                  customBlockBorderColor:
                                      palette.border.toARGB32()),
                            ),
                          ),
                          ChoiceChip(
                            label: const Text('Без обводки'),
                            selected: isBorderless,
                            onSelected: (_) => ctrl.updateSettings(
                              s.copyWith(
                                customBlockBorderColor:
                                    AppSettings.borderlessSentinel,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: MeshTheme.blockBorderSwatches.map((c) {
                          final argb = c.toARGB32();
                          final selected = s.customBlockBorderColor == argb;
                          return _ColorDot(
                            color: c,
                            selected: selected,
                            showRing: true,
                            onTap: () => ctrl.updateSettings(
                              s.copyWith(customBlockBorderColor: argb),
                            ),
                          );
                        }).toList(),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.colorize),
                        label: const Text('Свой цвет'),
                        onPressed: () async {
                          final c = await showMeshColorPicker(context,
                              initialColor: isBorderless
                                  ? palette.border
                                  : MeshTheme.blockBorderFor(s));
                          if (c != null && context.mounted) {
                            await ctrl.updateSettings(ctrl.settings.copyWith(
                                customBlockBorderColor:
                                    c.withValues(alpha: 1).toARGB32()));
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Толщина обводки',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [1.0, 1.5, 2.0, 2.5].map((w) {
                          final selected = (s.blockBorderWidth - w).abs() < 0.1;
                          return ChoiceChip(
                            label: Text('${w.toStringAsFixed(1)} пкс'),
                            selected: selected,
                            onSelected: (_) => ctrl.updateSettings(
                              s.copyWith(blockBorderWidth: w),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ColorDot extends StatelessWidget {
  final Color color;
  final bool selected;
  final bool showRing;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.selected,
    this.showRing = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lum = color.computeLuminance();
    final checkColor = lum > 0.55 ? Colors.black87 : Colors.white;
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? cs.primary
                : (showRing
                    ? cs.onSurface.withValues(alpha: 0.28)
                    : Colors.transparent),
            width: selected ? 2.6 : 1.0,
          ),
        ),
        child: selected
            ? Icon(Icons.check_rounded, size: 18, color: checkColor)
            : null,
      ),
    );
  }
}

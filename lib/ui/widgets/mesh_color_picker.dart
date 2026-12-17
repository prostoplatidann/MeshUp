import 'package:flutter/material.dart';

/// Opens the shared MeshUp color picker and returns the chosen color.
///
/// Returns `null` when the user cancels or dismisses the dialog. The alpha
/// channel of [initialColor] is preserved in the result, so callers that
/// allow translucent colors keep their transparency.
Future<Color?> showMeshColorPicker(
  BuildContext context, {
  required Color initialColor,
}) =>
    showDialog<Color>(
      context: context,
      builder: (_) => MeshColorPicker(initialColor: initialColor),
    );

/// Shared HSV color picker: a saturation/value pad with a draggable point,
/// a hue strip, preset swatches, a live preview and cancel/confirm actions.
/// HEX input stays optional: the preview only displays the current `#RRGGBB`.
class MeshColorPicker extends StatefulWidget {
  final Color initialColor;
  const MeshColorPicker({super.key, required this.initialColor});

  /// Curated presets: the colors the old per-editor pickers offered plus
  /// neutral and warm theme accents.
  static const List<Color> swatches = [
    Color(0xff3e61c4),
    Color(0xff238069),
    Color(0xffaa454b),
    Color(0xffa67720),
    Color(0xff715bb1),
    Color(0xff20252d),
    Color(0xffeeeeee),
    Color(0xff000000),
    Color(0xffffffff),
    Color(0xffe7b874),
    Color(0xff9cc5a1),
    Color(0xff8fb9e8),
    Color(0xffb9a6e8),
    Color(0xffe98989),
  ];

  static const Key svKey = ValueKey('mesh_color_sv');
  static const Key hueKey = ValueKey('mesh_color_hue');
  static const Key previewKey = ValueKey('mesh_color_preview');
  static const Key hexKey = ValueKey('mesh_color_hex');
  static const Key cancelKey = ValueKey('mesh_color_cancel');
  static const Key confirmKey = ValueKey('mesh_color_confirm');
  static Key swatchKey(int index) => ValueKey('mesh_color_swatch_$index');

  static String hexLabel(Color color) {
    final rgb = (color.toARGB32() & 0xffffff)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();
    return '#$rgb';
  }

  @override
  State<MeshColorPicker> createState() => _MeshColorPickerState();
}

class _MeshColorPickerState extends State<MeshColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initialColor);

  Color get _color => _hsv.toColor();

  void _pickSwatch(Color swatch) {
    setState(() => _hsv = HSVColor.fromColor(swatch).withAlpha(_hsv.alpha));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = _color;
    final hex = MeshColorPicker.hexLabel(color);
    final onPreview = ThemeData.estimateBrightnessForColor(
                Color.alphaBlend(color, cs.surface)) ==
            Brightness.dark
        ? Colors.white
        : Colors.black;
    return AlertDialog(
      title: const Text('Выбор цвета'),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 280,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: _SaturationValuePad(
                    key: MeshColorPicker.svKey,
                    hue: _hsv.hue,
                    saturation: _hsv.saturation,
                    value: _hsv.value,
                    onChanged: (saturation, value) => setState(() => _hsv =
                        _hsv.withSaturation(saturation).withValue(value)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _HueStrip(
                key: MeshColorPicker.hueKey,
                hue: _hsv.hue,
                onChanged: (hue) => setState(() => _hsv = _hsv.withHue(hue)),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (i, swatch) in MeshColorPicker.swatches.indexed)
                    _Swatch(
                      key: MeshColorPicker.swatchKey(i),
                      color: swatch,
                      selected:
                          (color.toARGB32() | 0xff000000) == swatch.toARGB32(),
                      onTap: () => _pickSwatch(swatch),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                key: MeshColorPicker.previewKey,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Text(
                  hex,
                  key: MeshColorPicker.hexKey,
                  style: TextStyle(
                    fontFamily: 'IBM Plex Mono',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: onPreview,
                  ),
                ),
              ),
              if (color.a < 1.0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Прозрачность: ${(color.a * 100).round()}%',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: MeshColorPicker.cancelKey,
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          key: MeshColorPicker.confirmKey,
          onPressed: () => Navigator.pop(context, color),
          child: const Text('Выбрать'),
        ),
      ],
    );
  }
}

class _SaturationValuePad extends StatefulWidget {
  final double hue, saturation, value;
  final void Function(double saturation, double value) onChanged;
  const _SaturationValuePad({
    super.key,
    required this.hue,
    required this.saturation,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_SaturationValuePad> createState() => _SaturationValuePadState();
}

class _SaturationValuePadState extends State<_SaturationValuePad> {
  void _update(Offset local) {
    final size = context.size;
    if (size == null || size.isEmpty) return;
    final saturation = (local.dx / size.width).clamp(0.0, 1.0);
    final value = (1.0 - local.dy / size.height).clamp(0.0, 1.0);
    widget.onChanged(saturation, value);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _update(d.localPosition),
        onPanStart: (d) => _update(d.localPosition),
        onPanUpdate: (d) => _update(d.localPosition),
        child: CustomPaint(
          painter: _SaturationValuePainter(
            hue: widget.hue,
            saturation: widget.saturation,
            value: widget.value,
          ),
          child: const SizedBox.expand(),
        ),
      );
}

class _SaturationValuePainter extends CustomPainter {
  final double hue, saturation, value;
  const _SaturationValuePainter({
    required this.hue,
    required this.saturation,
    required this.value,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      rect,
      Paint()..color = HSVColor.fromAHSV(1, hue, 1, 1).toColor(),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.white, Color(0x00FFFFFF)],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Colors.black],
        ).createShader(rect),
    );
    final at = Offset(saturation * size.width, (1 - value) * size.height);
    canvas.drawCircle(
      at,
      10,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.drawCircle(
      at,
      8,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.restore();
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_SaturationValuePainter oldDelegate) =>
      oldDelegate.hue != hue ||
      oldDelegate.saturation != saturation ||
      oldDelegate.value != value;
}

class _HueStrip extends StatelessWidget {
  final double hue;
  final ValueChanged<double> onChanged;
  const _HueStrip({super.key, required this.hue, required this.onChanged});

  static const _colors = [
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF0000FF),
    Color(0xFFFF00FF),
    Color(0xFFFF0000),
  ];

  void _update(BuildContext context, Offset local) {
    final size = context.size;
    if (size == null || size.width <= 0) return;
    onChanged((local.dx / size.width).clamp(0.0, 1.0) * 360.0);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => _update(context, d.localPosition),
        onPanStart: (d) => _update(context, d.localPosition),
        onPanUpdate: (d) => _update(context, d.localPosition),
        child: SizedBox(
          height: 22,
          width: double.infinity,
          child: CustomPaint(painter: _HuePainter(hue)),
        ),
      );
}

class _HuePainter extends CustomPainter {
  final double hue;
  const _HuePainter(this.hue);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect =
        RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2));
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader =
            const LinearGradient(colors: _HueStrip._colors).createShader(rect),
    );
    final x = (hue / 360.0).clamp(0.0, 1.0) * size.width;
    final barWidth = 8.0;
    final center = Offset(
      x.clamp(barWidth / 2, size.width - barWidth / 2),
      size.height / 2,
    );
    final bar = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: barWidth, height: size.height - 4),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      bar,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );
    canvas.drawRRect(
      bar,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HuePainter oldDelegate) => oldDelegate.hue != hue;
}

class _Swatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  const _Swatch({
    super.key,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Образец ${MeshColorPicker.hexLabel(color)}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? cs.onSurface : cs.outlineVariant,
              width: selected ? 3 : 1,
            ),
          ),
          child: selected
              ? Icon(
                  Icons.check_rounded,
                  size: 13,
                  color: ThemeData.estimateBrightnessForColor(color) ==
                          Brightness.dark
                      ? Colors.white
                      : Colors.black,
                )
              : null,
        ),
      ),
    );
  }
}

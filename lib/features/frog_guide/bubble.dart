import 'package:flutter/material.dart';

class FrogBubble extends StatelessWidget {
  const FrogBubble(
      {super.key,
      required this.text,
      required this.actions,
      required this.tailOffset,
      required this.tailTop});
  final String text;
  final List<({String label, VoidCallback press})> actions;
  final double tailOffset;
  final bool tailTop;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Align(
        alignment: tailTop ? Alignment.topCenter : Alignment.bottomCenter,
        child: Material(
            type: MaterialType.transparency,
            child: CustomPaint(
                painter: _Tail(c.surfaceContainerHighest, tailOffset, tailTop),
                child: Container(
                    key: const ValueKey('frog-bubble'),
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(13, 9, 10, 5),
                    decoration: BoxDecoration(
                        color: c.surfaceContainerHighest,
                        border: Border.all(color: c.outlineVariant),
                        borderRadius: BorderRadius.circular(15)),
                    child: SingleChildScrollView(
                        primary: false,
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                  liveRegion: true,
                                  child: Text(text,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: c.onSurface,
                                              fontWeight: FontWeight.w600))),
                              Wrap(spacing: 4, children: [
                                for (final a in actions)
                                  TextButton(
                                      onPressed: a.press,
                                      style: TextButton.styleFrom(
                                          textStyle: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w700),
                                          minimumSize: const Size(42, 40),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6),
                                          tapTargetSize:
                                              MaterialTapTargetSize.padded),
                                      child: Text(a.label))
                              ])
                            ]))))));
  }
}

class _Tail extends CustomPainter {
  const _Tail(this.color, this.offset, this.top);
  final Color color;
  final double offset;
  final bool top;
  @override
  void paint(Canvas canvas, Size size) {
    final x = offset.clamp(9.0, size.width - 9),
        y = top ? 0.0 : size.height,
        d = top ? -1.0 : 1.0;
    final p = Path()
      ..moveTo(x - 6, y - d)
      ..lineTo(x + 2, y + d * 7)
      ..lineTo(x + 8, y - d)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Tail old) =>
      color != old.color || top != old.top || offset != old.offset;
}

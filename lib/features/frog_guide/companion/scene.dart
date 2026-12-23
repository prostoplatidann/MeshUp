import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../sprite_player.dart';
import 'behavior.dart';
import 'events.dart';

/// Each cameo plays one short sequence, then holds a still. No periodic ticker.
class FrogScene extends StatefulWidget {
  const FrogScene(
      {super.key,
      required this.line,
      required this.close,
      this.capability,
      this.invoke});
  final FrogLine line;
  final VoidCallback close;
  final FrogCapability? capability;
  final VoidCallback? invoke;
  @override
  State<FrogScene> createState() => _FrogSceneState();
}

class _FrogSceneState extends State<FrogScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController play = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 920));
  bool? previousReduced;
  static const sequences = {
    FrogGesture.peek: ['crouch', 'look', 'blink', 'look'],
    FrogGesture.hop: [
      'anticipation',
      'takeoff',
      'airborne',
      'descent',
      'landing',
      'recover',
      'happy'
    ],
    FrogGesture.ponder: ['look', 'thinking', 'blink', 'thinking'],
    FrogGesture.salute: ['idle', 'point_up', 'celebrate', 'happy'],
    FrogGesture.stretch: ['crouch', 'look', 'point_side', 'recover', 'idle'],
  };
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (previousReduced == reduce) return;
    previousReduced = reduce;
    if (reduce) {
      play.stop();
      play.value = 1;
    } else {
      play.forward(from: 0);
    }
  }

  @override
  void dispose() {
    play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final frames = sequences[widget.line.gesture]!;
    return Material(
        key: const ValueKey('frog.ambient.moment'),
        color: colors.surfaceContainerLow,
        child: DecoratedBox(
            decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.outlineVariant))),
            child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
                child: Row(children: [
                  SizedBox(
                      width: 44,
                      height: 44,
                      child: AnimatedBuilder(
                          animation: play,
                          builder: (ctx, _) {
                            final t = play.value;
                            final i = math.min(
                                frames.length - 1, (t * frames.length).floor());
                            final hop =
                                widget.line.gesture == FrogGesture.hop &&
                                        previousReduced != true
                                    ? -4 * math.sin(math.pi * t)
                                    : 0.0;
                            return Transform.translate(
                                offset: Offset(0, hop),
                                child: FittedBox(
                                    child: FrogSprite(frames[i],
                                        left: false, tilt: 0)));
                          })),
                  const SizedBox(width: 6),
                  Expanded(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(widget.line.text,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: colors.onSurface)),
                        if (widget.capability != null && widget.invoke != null)
                          TextButton(
                              onPressed: widget.invoke,
                              child: Text(widget.capability!.label)),
                      ])),
                  IconButton(
                      tooltip: 'Скрыть лягушку на 10 минут',
                      onPressed: widget.close,
                      icon: const Icon(Icons.close_rounded, size: 18)),
                ]))));
  }
}

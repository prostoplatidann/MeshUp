import 'package:flutter/material.dart';
import 'behavior.dart';
import 'events.dart';

/// Text lives in the document flow, beneath its own header. It never covers a
/// grade, navigation control, or book, and has no independent sprite/ticker.
class FrogScene extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 12, 4),
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 510),
                child: Material(
                    key: const ValueKey('frog.ambient.moment'),
                    color: cs.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                        side: BorderSide(color: cs.outlineVariant),
                        borderRadius: const BorderRadiusDirectional.only(
                            topStart: Radius.circular(14),
                            topEnd: Radius.circular(4),
                            bottomStart: Radius.circular(14),
                            bottomEnd: Radius.circular(14))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(width: 12),
                      Flexible(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(line.text,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: cs.onSurface)),
                                    if (capability != null && invoke != null)
                                      TextButton(
                                          onPressed: invoke,
                                          child: Text(capability!.label)),
                                  ]))),
                      IconButton(
                          tooltip: 'Скрыть лягушку на 10 минут',
                          onPressed: close,
                          icon: const Icon(Icons.close_rounded, size: 17)),
                    ])))));
  }
}

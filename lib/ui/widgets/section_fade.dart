import 'package:flutter/material.dart';

/// Fade the incoming view without replacing its subtree (tab scroll positions,
/// form state and the schedule PageController survive the switch).
class SectionFade extends StatefulWidget {
  final Object section;
  final Widget child;
  const SectionFade({super.key, required this.section, required this.child});
  @override
  State<SectionFade> createState() => _SectionFadeState();
}

class _SectionFadeState extends State<SectionFade>
    with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 190), value: 1);
  @override
  void didUpdateWidget(SectionFade old) {
    super.didUpdateWidget(old);
    if (widget.section != old.section &&
        !MediaQuery.disableAnimationsOf(context)) animation.forward(from: .2);
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: animation, child: widget.child);
}

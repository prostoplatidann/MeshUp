import 'dart:math' as math;
import 'package:flutter/material.dart';

class FrogMotion {
  static const duration = Duration(milliseconds: 690);

  /// 150 ms anticipation, 400 ms in the air, 140 ms recovery.
  static ({Offset foot, String pose, double tilt}) at(
      Offset from, Offset to, double t) {
    final ms = t.clamp(0, 1) * 690, d = to - from, sign = d.dx < 0 ? -1.0 : 1.0;
    if (ms < 150)
      return (foot: from, pose: ms < 72 ? 'crouch' : 'anticipation', tilt: 0);
    if (ms < 550) {
      final v = (ms - 150) / 400;
      final y = 4 * v * (1 - v);
      final h = math.min(82.0, math.max(18.0, d.distance * .21));
      return (
        foot: Offset.lerp(from, to, v)! - Offset(0, h * y),
        pose: v < .18
            ? 'takeoff'
            : v < .67
                ? 'airborne'
                : 'descent',
        tilt: -sign * .085 * math.sin(2 * math.pi * v)
      );
    }
    return (
      foot: to,
      pose: ms < 612
          ? 'landing'
          : ms < 685
              ? 'recover'
              : 'idle',
      tilt: 0
    );
  }
}

class GuideLayout {
  const GuideLayout(this.bubble, this.foot, this.right, this.below);
  final Rect bubble;
  final Offset foot;
  final bool right, below;
  static GuideLayout? place(Rect safe, Rect? anchor) {
    if (safe.width < 96 || safe.height < 74)
      return null; // keyboard leaves no readable pane.
    final width = math.min(282.0, safe.width),
        height = math.min(213.0, safe.height);
    if (anchor == null) {
      final b = Rect.fromLTWH(safe.left, safe.bottom - height, width, height);
      return GuideLayout(
          b, Offset(b.left + 30, b.top - 2).clampRect(safe), true, true);
    }
    final a = anchor.inflate(6);
    final zones = <Rect>[
      Rect.fromLTRB(
          safe.left, safe.top, safe.right, math.min(safe.bottom, a.top)),
      Rect.fromLTRB(
          safe.left, math.max(safe.top, a.bottom), safe.right, safe.bottom),
      Rect.fromLTRB(
          safe.left, safe.top, math.min(safe.right, a.left), safe.bottom),
      Rect.fromLTRB(
          math.max(safe.left, a.right), safe.top, safe.right, safe.bottom),
    ].where((z) => z.width >= 96 && z.height >= 70).toList();
    if (zones.isEmpty) return null;
    double score(Rect z) =>
        math.min(z.width, width) * math.min(z.height, height + 48);
    zones.sort((x, y) => score(y).compareTo(score(x)));
    final z = zones.first, w = math.min(width, z.width);
    final gap = z.height > 134 ? 44.0 : 0.0;
    final h = math.min(height, z.height - gap);
    final below = z.top >= a.bottom - 1 || z.center.dy > anchor.center.dy;
    final x = (anchor.center.dx - w / 2).clamp(z.left, z.right - w).toDouble();
    final y = below
        ? (anchor.bottom + gap + 6).clamp(z.top, z.bottom - h).toDouble()
        : (anchor.top - gap - h - 6).clamp(z.top, z.bottom - h).toDouble();
    final b = Rect.fromLTWH(x, y, w, h);
    final right = anchor.center.dx >= safe.center.dx;
    final fx = (anchor.center.dx + (right ? -22 : 22))
        .clamp(b.left + 18, b.right - 18)
        .toDouble();
    final foot =
        Offset(fx, below ? b.top - 1 : b.bottom + gap - 1).clampRect(safe);
    return GuideLayout(b, foot, right, below);
  }
}

extension on Offset {
  Offset clampRect(Rect r) => Offset(dx.clamp(r.left, r.right).toDouble(),
      dy.clamp(r.top, r.bottom).toDouble());
}

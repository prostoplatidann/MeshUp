import 'package:flutter/material.dart';

const frogFrames = [
  'idle',
  'blink',
  'crouch',
  'anticipation',
  'takeoff',
  'airborne',
  'descent',
  'landing',
  'recover',
  'look',
  'point_side',
  'point_up',
  'thinking',
  'happy',
  'celebrate',
  'goodbye'
];

class FrogSprite extends StatelessWidget {
  const FrogSprite(this.pose,
      {super.key, required this.left, required this.tilt});
  final String pose;
  final bool left;
  final double tilt;
  static ImageProvider image(String name) =>
      ResizeImage(AssetImage('assets/frog_guide/frames/$name.png'), width: 192);
  static Future<void> warm(BuildContext c) async {
    await Future.wait([for (final p in frogFrames) precacheImage(image(p), c)]);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: IgnorePointer(
          child: RepaintBoundary(
              child: Transform.rotate(
                  angle: tilt,
                  child: Transform.flip(
                      flipX: left,
                      child: Image(
                          image: image(pose),
                          width: 76,
                          height: 76,
                          gaplessPlayback: true,
                          excludeFromSemantics: true))))));
}

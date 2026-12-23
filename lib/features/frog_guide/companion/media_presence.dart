import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('ru.meshup/frog_media_presence');

/// Android's coarse, permission-free snapshot of whether media audio tracks
/// are active. This is not a music player identity, song title, or listening
/// history. The native side also checks resumed activity and window focus.
/// Unsupported platforms, unavailable service and non-boolean replies are
/// unknown (null), not silence. Call only while the optional frog is visible.
Future<bool?> readFrogMediaActive() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final active = await _channel.invokeMethod<Object?>('readActive');
    return active is bool ? active : null;
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

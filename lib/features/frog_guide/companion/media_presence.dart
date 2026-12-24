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

enum FrogMediaStatus {
  active,
  inactive,
  unavailable,
  notResumed,
  notFocused,
  hostUnavailable,
  serviceUnavailable,
  partial,
}

class FrogMediaDiagnostic {
  const FrogMediaDiagnostic(
    this.active,
    this.streamActive,
    this.mediaActive,
    this.status,
  );
  final bool? active, streamActive, mediaActive;
  final FrogMediaStatus status;
}

/// Explicit settings diagnostic only. No metadata, arbitrary strings or logs.
Future<FrogMediaDiagnostic> readFrogMediaDiagnostic() async {
  const unknown = FrogMediaDiagnostic(
    null,
    null,
    null,
    FrogMediaStatus.unavailable,
  );
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return unknown;
  try {
    final raw = await _channel.invokeMethod<Object?>('readDiagnostic');
    if (raw is! Map) return unknown;
    bool? flag(String key) => raw[key] is bool ? raw[key] as bool : null;
    final status = switch (raw['reason']) {
      'active' => FrogMediaStatus.active,
      'inactive' => FrogMediaStatus.inactive,
      'not_resumed' => FrogMediaStatus.notResumed,
      'not_focused' => FrogMediaStatus.notFocused,
      'host_unavailable' => FrogMediaStatus.hostUnavailable,
      'service_unavailable' => FrogMediaStatus.serviceUnavailable,
      'partial' => FrogMediaStatus.partial,
      _ => FrogMediaStatus.unavailable,
    };
    return FrogMediaDiagnostic(
      flag('active'),
      flag('streamActive'),
      flag('mediaActive'),
      status,
    );
  } on MissingPluginException {
    return unknown;
  } on PlatformException {
    return unknown;
  }
}

import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

/// The local pack is data, never code. Its dimensions and limits are deliberately
/// fixed to this reviewed format, rather than trusting arbitrary file names.
class FrogAssetCatalog {
  FrogAssetCatalog._(this.animations);
  static const root = 'assets/frog_life/';
  static const canvas = 704.0;
  static const anchor = Offset(352, 616);
  final Map<String, FrogArtAnimation> animations;

  static const _counts = {
    'idle': 1,
    'happy': 1,
    'sad': 1,
    'surprised': 1,
    'jump': 4,
    'rest': 4,
    'rest_hold': 1,
    'music': 4,
    'read': 4,
    'pixel_idle': 4,
  };

  static Future<FrogAssetCatalog?> load(AssetBundle bundle) async {
    try {
      final bytes = await bundle.load('${root}manifest.json');
      if (bytes.lengthInBytes > 32768) return null;
      return parse(utf8.decode(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes)));
    } catch (_) {
      return null;
    }
  }

  /// Fail closed on malformed geometry, paths, duration or unreviewed animations.
  static FrogAssetCatalog? parse(String source) {
    if (source.length > 32768) return null;
    try {
      final data = jsonDecode(source) as Map<String, dynamic>;
      bool equals(Object? a, List<int> b) =>
          a is List &&
          a.length == b.length &&
          List.generate(b.length, (i) => a[i] == b[i] && a[i] is int)
              .every((v) => v);
      if (data['schema_version'] != 1 ||
          !equals(data['canvas_px'], [704, 704]) ||
          !equals(data['anchor_px'], [352, 616])) return null;
      final raw = data['animations'] as Map<String, dynamic>;
      if (raw.length != _counts.length ||
          raw.keys.toSet().difference(_counts.keys.toSet()).isNotEmpty) {
        return null;
      }
      final result = <String, FrogArtAnimation>{};
      for (final entry in raw.entries) {
        final key = entry.key;
        final animation = entry.value as Map<String, dynamic>;
        final frames = animation['frames'] as List;
        if (frames.length != _counts[key] || animation['loop'] is! bool) {
          return null;
        }
        final parsed = <FrogArtFrame>[];
        for (var i = 0; i < frames.length; ++i) {
          final f = frames[i] as Map<String, dynamic>;
          final path = key == 'rest_hold'
              ? 'rest/03.png'
              : '$key/${(i + 1).toString().padLeft(2, '0')}.png';
          final duration = f['duration_ms'];
          final b = f['content_bounds_px'] as List;
          if (f['file'] != path ||
              duration is! int ||
              duration < 60 ||
              duration > 5000 ||
              b.length != 4 ||
              b.any((n) => n is! int)) return null;
          final bounds = Rect.fromLTRB(
              (b[0] as int).toDouble(),
              (b[1] as int).toDouble(),
              (b[2] as int).toDouble(),
              (b[3] as int).toDouble());
          if (bounds.left < 94 ||
              bounds.right > 610 ||
              bounds.top < 154 ||
              bounds.bottom != anchor.dy ||
              bounds.width <= 0 ||
              bounds.height <= 0 ||
              bounds.left > anchor.dx ||
              bounds.right < anchor.dx) return null;
          parsed.add(FrogArtFrame(
              '$root$path', Duration(milliseconds: duration), bounds));
        }
        result[key] = FrogArtAnimation(
            List.unmodifiable(parsed), animation['loop'] as bool);
      }
      if (!result.containsKey('idle')) return null;
      return FrogAssetCatalog._(Map.unmodifiable(result));
    } catch (_) {
      return null;
    }
  }

  FrogArtAnimation? animation(String pose, {required bool pixel}) =>
      pixel ? animations['pixel_idle'] : animations[pose] ?? animations['idle'];
}

class FrogArtFrame {
  const FrogArtFrame(this.path, this.duration, this.bounds);
  final String path;
  final Duration duration;
  final Rect bounds;

  ImageProvider image(AssetBundle bundle) =>
      ResizeImage(AssetImage(path, bundle: bundle), width: 256, height: 256);
}

class FrogArtAnimation {
  const FrogArtAnimation(this.frames, this.loop);
  final List<FrogArtFrame> frames;
  final bool loop;
  Duration get duration =>
      frames.fold(Duration.zero, (sum, f) => sum + f.duration);

  int indexAt(Duration elapsed) {
    var ms = elapsed.inMilliseconds;
    for (var i = 0; i < frames.length; ++i) {
      ms -= frames[i].duration.inMilliseconds;
      if (ms < 0) return i;
    }
    return frames.length - 1;
  }
}

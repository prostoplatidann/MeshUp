/// A local app preference, not an account, analytics or notification setting.
enum FrogPresence {
  companion('Иногда рядом', 'Короткие появления и знакомство с приложением'),
  guideOnly('Только знакомство', 'Без контекстных появлений в дневнике'),
  off('Выключена', 'Без лягушки, анимаций и предложений знакомства');

  const FrogPresence(this.label, this.hint);
  final String label, hint;

  static FrogPresence decode(Object? raw) {
    if (raw == null) return companion; // Upgrade from beta.2.
    for (final item in values) {
      if (item.name == raw) return item;
    }
    return off; // Unknown future values must not accidentally turn it on.
  }
}

/// Device-local visual preferences. No books, marks, identity or history.
class FrogLifeOptions {
  const FrogLifeOptions(
      {this.speech = true,
      this.reduceMotion = false,
      this.quiet = false,
      this.pixel = false});
  final bool speech, reduceMotion, quiet, pixel;
  FrogLifeOptions copyWith(
          {bool? speech, bool? reduceMotion, bool? quiet, bool? pixel}) =>
      FrogLifeOptions(
          speech: speech ?? this.speech,
          reduceMotion: reduceMotion ?? this.reduceMotion,
          quiet: quiet ?? this.quiet,
          pixel: pixel ?? this.pixel);
  Map<String, bool> toJson() => {
        'speech': speech,
        'reduceMotion': reduceMotion,
        'quiet': quiet,
        'pixel': pixel
      };
  static FrogLifeOptions decode(Object? value) {
    if (value is! Map) return const FrogLifeOptions();
    return FrogLifeOptions(
        speech: value['speech'] != false,
        reduceMotion: value['reduceMotion'] == true,
        quiet: value['quiet'] == true,
        pixel: value['pixel'] == true);
  }

  @override
  bool operator ==(Object other) =>
      other is FrogLifeOptions &&
      speech == other.speech &&
      reduceMotion == other.reduceMotion &&
      quiet == other.quiet &&
      pixel == other.pixel;
  @override
  int get hashCode => Object.hash(speech, reduceMotion, quiet, pixel);
}

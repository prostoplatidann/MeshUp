/// Device-local, independent from the school account or analytics.
enum FrogPresence {
  companion(
      'Иногда рядом', 'Лягушка сама выбирает занятия в открытом дневнике'),
  guideOnly('Только знакомство', 'Без контекстных появлений в дневнике'),
  off('Выключена', 'Без лягушки, анимаций и предложений знакомства');

  const FrogPresence(this.label, this.hint);
  final String label, hint;
  static FrogPresence decode(Object? raw) {
    if (raw == null) return companion;
    for (final item in values) {
      if (item.name == raw) return item;
    }
    return off;
  }
}

/// Preferences only. No account data, media playback history or diary records.
class FrogLifeOptions {
  const FrogLifeOptions({
    this.speech = true,
    this.reduceMotion = false,
    this.quiet = false,
    this.pixel = false,
    this.gradeReactions = true,
    this.mediaReactions = false,
    this.lively = true,
  });
  final bool speech,
      reduceMotion,
      quiet,
      pixel,
      gradeReactions,
      mediaReactions,
      lively;
  FrogLifeOptions copyWith({
    bool? speech,
    bool? reduceMotion,
    bool? quiet,
    bool? pixel,
    bool? gradeReactions,
    bool? mediaReactions,
    bool? lively,
  }) =>
      FrogLifeOptions(
        speech: speech ?? this.speech,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        quiet: quiet ?? this.quiet,
        pixel: pixel ?? this.pixel,
        gradeReactions: gradeReactions ?? this.gradeReactions,
        mediaReactions: mediaReactions ?? this.mediaReactions,
        lively: lively ?? this.lively,
      );
  Map<String, bool> toJson() => {
        'speech': speech,
        'reduceMotion': reduceMotion,
        'quiet': quiet,
        'pixel': pixel,
        'gradeReactions': gradeReactions,
        'mediaReactions': mediaReactions,
        'lively': lively,
      };
  static FrogLifeOptions decode(Object? value) {
    if (value is! Map) return const FrogLifeOptions();
    return FrogLifeOptions(
        speech: value['speech'] != false,
        reduceMotion: value['reduceMotion'] == true,
        quiet: value['quiet'] == true,
        pixel: value['pixel'] == true,
        gradeReactions: value['gradeReactions'] != false,
        // Never enable a system playback check on an upgrade or malformed value.
        mediaReactions: value['mediaReactions'] == true,
        lively: value['lively'] != false);
  }

  @override
  bool operator ==(Object other) =>
      other is FrogLifeOptions &&
      speech == other.speech &&
      reduceMotion == other.reduceMotion &&
      quiet == other.quiet &&
      pixel == other.pixel &&
      gradeReactions == other.gradeReactions &&
      mediaReactions == other.mediaReactions &&
      lively == other.lively;
  @override
  int get hashCode => Object.hash(speech, reduceMotion, quiet, pixel,
      gradeReactions, mediaReactions, lively);
}

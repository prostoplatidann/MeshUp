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
    this.blockedMovement = 0,
    this.blockedSpeech = 0,
  });
  // Stable preference-only vocabulary, independent of navigation order.
  static const places = <String>[
    'schedule',
    'homework',
    'grades',
    'events',
    'school',
    'profile',
    'reader'
  ];
  final int blockedMovement, blockedSpeech;
  static int _bit(String place) {
    final index = places.indexOf(place == 'calendar' ? 'school' : place);
    return index < 0 ? 0 : 1 << index;
  }

  bool movementAllowed(String place) =>
      _bit(place) != 0 && (blockedMovement & _bit(place)) == 0;
  bool tabSpeechAllowed(String place) =>
      _bit(place) != 0 && (blockedSpeech & _bit(place)) == 0;
  bool speechAllowed(String place) => speech && tabSpeechAllowed(place);
  FrogLifeOptions withTab(String place, {bool? movement, bool? comments}) {
    final bit = _bit(place);
    if (bit == 0) return this;
    return copyWith(
      blockedMovement: movement == null
          ? blockedMovement
          : movement
              ? blockedMovement & ~bit
              : blockedMovement | bit,
      blockedSpeech: comments == null
          ? blockedSpeech
          : comments
              ? blockedSpeech & ~bit
              : blockedSpeech | bit,
    );
  }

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
    int? blockedMovement,
    int? blockedSpeech,
  }) =>
      FrogLifeOptions(
        speech: speech ?? this.speech,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        quiet: quiet ?? this.quiet,
        pixel: pixel ?? this.pixel,
        gradeReactions: gradeReactions ?? this.gradeReactions,
        mediaReactions: mediaReactions ?? this.mediaReactions,
        lively: lively ?? this.lively,
        blockedMovement: blockedMovement ?? this.blockedMovement,
        blockedSpeech: blockedSpeech ?? this.blockedSpeech,
      );
  Map<String, bool> toJson() => {
        'speech': speech,
        'reduceMotion': reduceMotion,
        'quiet': quiet,
        'pixel': pixel,
        'gradeReactions': gradeReactions,
        'mediaReactions': mediaReactions,
        'lively': lively,
        for (final p in places)
          if (!movementAllowed(p)) 'move.$p': false,
        for (final p in places)
          if (!tabSpeechAllowed(p)) 'speak.$p': false,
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
        lively: value['lively'] != false,
        blockedMovement: places.fold<int>(
            0, (m, p) => value['move.$p'] == false ? m | _bit(p) : m),
        blockedSpeech: places.fold<int>(
            0, (m, p) => value['speak.$p'] == false ? m | _bit(p) : m));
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
      lively == other.lively &&
      blockedMovement == other.blockedMovement &&
      blockedSpeech == other.blockedSpeech;
  @override
  int get hashCode => Object.hash(speech, reduceMotion, quiet, pixel,
      gradeReactions, mediaReactions, lively, blockedMovement, blockedSpeech);
}

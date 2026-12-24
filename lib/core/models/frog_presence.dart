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
    this.blockedPresence = 0,
    this.blockedJumps = 0,
    this.blockedEvents = 0,
    this.blockedIdle = 0,
    this.newMarks = true,
    this.openMarks = true,
    this.avgMarks = true,
    this.virtualMarks = false,
    this.gradeText = true,
    this.gradeMotion = true,
    this.recommendations = true,
    this.gradeValues = 62,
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

  bool presenceAllowed(String place) =>
      _bit(place) != 0 && (blockedPresence & _bit(place)) == 0;
  bool jumpsAllowed(String place) =>
      movementAllowed(place) && (blockedJumps & _bit(place)) == 0;
  bool eventsAllowed(String place) =>
      presenceAllowed(place) && (blockedEvents & _bit(place)) == 0;
  bool idleAllowed(String place) =>
      presenceAllowed(place) && (blockedIdle & _bit(place)) == 0;
  final int blockedPresence, blockedJumps, blockedEvents, blockedIdle;
  final bool newMarks,
      openMarks,
      avgMarks,
      virtualMarks,
      gradeText,
      gradeMotion,
      recommendations;
  final int gradeValues;
  bool respondsValue(int n) =>
      n >= 1 && n <= 5 && (gradeValues & (1 << n)) != 0;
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

  FrogLifeOptions withFeature(String place, String feature, bool allow) {
    final bit = _bit(place);
    if (bit == 0) return this;
    int mask(int n) => allow ? n & ~bit : n | bit;
    return switch (feature) {
      'presence' => copyWith(blockedPresence: mask(blockedPresence)),
      'jumps' => copyWith(blockedJumps: mask(blockedJumps)),
      'events' => copyWith(blockedEvents: mask(blockedEvents)),
      'idle' => copyWith(blockedIdle: mask(blockedIdle)),
      _ => this
    };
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
    int? blockedPresence,
    int? blockedJumps,
    int? blockedEvents,
    int? blockedIdle,
    bool? newMarks,
    bool? openMarks,
    bool? avgMarks,
    bool? virtualMarks,
    bool? gradeText,
    bool? gradeMotion,
    bool? recommendations,
    int? gradeValues,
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
        blockedPresence: blockedPresence ?? this.blockedPresence,
        blockedJumps: blockedJumps ?? this.blockedJumps,
        blockedEvents: blockedEvents ?? this.blockedEvents,
        blockedIdle: blockedIdle ?? this.blockedIdle,
        newMarks: newMarks ?? this.newMarks,
        openMarks: openMarks ?? this.openMarks,
        avgMarks: avgMarks ?? this.avgMarks,
        virtualMarks: virtualMarks ?? this.virtualMarks,
        gradeText: gradeText ?? this.gradeText,
        gradeMotion: gradeMotion ?? this.gradeMotion,
        recommendations: recommendations ?? this.recommendations,
        gradeValues: gradeValues ?? this.gradeValues,
      );
  Map<String, Object> toJson() => {
        'blockedPresence': blockedPresence,
        'blockedJumps': blockedJumps,
        'blockedEvents': blockedEvents,
        'blockedIdle': blockedIdle,
        'newMarks': newMarks,
        'openMarks': openMarks,
        'avgMarks': avgMarks,
        'virtualMarks': virtualMarks,
        'gradeText': gradeText,
        'gradeMotion': gradeMotion,
        'recommendations': recommendations,
        'gradeValues': gradeValues,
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
        blockedPresence: value['blockedPresence'] is int
            ? (value['blockedPresence'] as int).clamp(0, 127).toInt()
            : 0,
        blockedJumps: value['blockedJumps'] is int
            ? (value['blockedJumps'] as int).clamp(0, 127).toInt()
            : 0,
        blockedEvents: value['blockedEvents'] is int
            ? (value['blockedEvents'] as int).clamp(0, 127).toInt()
            : 0,
        blockedIdle: value['blockedIdle'] is int
            ? (value['blockedIdle'] as int).clamp(0, 127).toInt()
            : 0,
        newMarks: value['newMarks'] != false,
        openMarks: value['openMarks'] != false,
        avgMarks: value['avgMarks'] != false,
        virtualMarks: value['virtualMarks'] == true,
        gradeText: value['gradeText'] != false,
        gradeMotion: value['gradeMotion'] != false,
        recommendations: value['recommendations'] != false,
        gradeValues: value['gradeValues'] is int
            ? (value['gradeValues'] as int).clamp(0, 127).toInt()
            : 62,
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
      blockedPresence == other.blockedPresence &&
      blockedJumps == other.blockedJumps &&
      blockedEvents == other.blockedEvents &&
      blockedIdle == other.blockedIdle &&
      newMarks == other.newMarks &&
      openMarks == other.openMarks &&
      avgMarks == other.avgMarks &&
      virtualMarks == other.virtualMarks &&
      gradeText == other.gradeText &&
      gradeMotion == other.gradeMotion &&
      recommendations == other.recommendations &&
      gradeValues == other.gradeValues &&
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
  int get hashCode => Object.hash(
      speech,
      reduceMotion,
      quiet,
      pixel,
      gradeReactions,
      mediaReactions,
      lively,
      blockedMovement,
      blockedSpeech,
      Object.hashAll([
        blockedPresence,
        blockedJumps,
        blockedEvents,
        blockedIdle,
        newMarks,
        openMarks,
        avgMarks,
        virtualMarks,
        gradeText,
        gradeMotion,
        recommendations,
        gradeValues
      ]));
}

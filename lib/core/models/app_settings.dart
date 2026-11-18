class FoodSettings {
  final bool enabled;
  final int breakfastBreak;
  final int lunchBreak;
  final int snackBreak;

  const FoodSettings({
    this.enabled = true,
    this.breakfastBreak = 2,
    this.lunchBreak = 4,
    this.snackBreak = 0,
  });

  FoodSettings copyWith({
    bool? enabled,
    int? breakfastBreak,
    int? lunchBreak,
    int? snackBreak,
  }) {
    return FoodSettings(
      enabled: enabled ?? this.enabled,
      breakfastBreak: breakfastBreak ?? this.breakfastBreak,
      lunchBreak: lunchBreak ?? this.lunchBreak,
      snackBreak: snackBreak ?? this.snackBreak,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'breakfastBreak': breakfastBreak,
        'lunchBreak': lunchBreak,
        'snackBreak': snackBreak,
      };

  factory FoodSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const FoodSettings();
    int clampBreak(dynamic v, int def) {
      final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? def;
      return n.clamp(0, 10);
    }

    return FoodSettings(
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      breakfastBreak: clampBreak(json['breakfastBreak'], 2),
      lunchBreak: clampBreak(json['lunchBreak'], 4),
      snackBreak: clampBreak(json['snackBreak'], 0),
    );
  }
}

class FilenameConfig {
  static const List<String> allTokens = [
    'filename',
    'subject',
    'teacher',
    'date',
    'day',
  ];

  final List<String> tokens;
  final Map<String, bool> enabled;
  final String separator;
  final String teacherFormat; // 'short' | 'full' | 'last'
  final String dateFormat; // 'ru' | 'iso' | 'short'

  const FilenameConfig({
    this.tokens = const ['filename', 'subject', 'teacher', 'date', 'day'],
    this.enabled = const {
      'filename': true,
      'subject': true,
      'teacher': true,
      'date': true,
      'day': false,
    },
    this.separator = ' — ',
    this.teacherFormat = 'short',
    this.dateFormat = 'ru',
  });

  FilenameConfig copyWith({
    List<String>? tokens,
    Map<String, bool>? enabled,
    String? separator,
    String? teacherFormat,
    String? dateFormat,
  }) {
    return FilenameConfig(
      tokens: tokens ?? this.tokens,
      enabled: enabled ?? this.enabled,
      separator: separator ?? this.separator,
      teacherFormat: teacherFormat ?? this.teacherFormat,
      dateFormat: dateFormat ?? this.dateFormat,
    );
  }

  Map<String, dynamic> toJson() => {
        'tokens': tokens,
        'enabled': enabled,
        'separator': separator,
        'teacherFormat': teacherFormat,
        'dateFormat': dateFormat,
      };

  factory FilenameConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const FilenameConfig();
    final rawTokens =
        (json['tokens'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final tokens = <String>[];
    for (final t in rawTokens) {
      if (allTokens.contains(t) && !tokens.contains(t)) tokens.add(t);
    }
    for (final t in allTokens) {
      if (!tokens.contains(t)) tokens.add(t);
    }

    final rawEnabled = json['enabled'] as Map?;
    final enabled = <String, bool>{
      'filename': true,
      'subject': true,
      'teacher': true,
      'date': true,
      'day': false,
    };
    if (rawEnabled != null) {
      for (final t in allTokens) {
        if (rawEnabled[t] is bool) enabled[t] = rawEnabled[t] as bool;
      }
    }

    final tf = json['teacherFormat']?.toString() ?? 'short';
    final df = json['dateFormat']?.toString() ?? 'ru';

    return FilenameConfig(
      tokens: tokens,
      enabled: enabled,
      separator: json['separator']?.toString() ?? ' — ',
      teacherFormat:
          (tf == 'full' || tf == 'last' || tf == 'short') ? tf : 'short',
      dateFormat: (df == 'iso' || df == 'short' || df == 'ru') ? df : 'ru',
    );
  }
}

enum ThemePresetId {
  coal,
  graphite,
  midnight,
  amoled,
  warm,
  light,
}

class AppSettings {
  // Appearance & UI customization
  final ThemePresetId themePreset;
  final int? customAccentColor;
  final bool colorizeMarks;
  final bool colorizeAverages;
  final bool showUnitWeight;
  final bool compactCards;
  final double fontScale; // 0.92 | 1.0 | 1.08
  final double cardRadius; // 12.0 | 18.0 | 24.0
  final bool showNavLabels;

  // Schedule & ЦДЗ display
  final bool showBreaks;
  final bool showLessonTimer;
  final bool showLessonTopicOnCard;
  final bool showHomeworkOnCard;
  final bool showTeacher;
  final String teacherFormat; // 'full' | 'short' | 'last'
  final String schoolStaffUrl;
  final bool directHomeworkLinks;
  final bool showCdzButtons;
  final bool showCdzResults;
  final bool openCdzInApp;

  // Marks & virtual calculator
  final bool showWeightedGpa;
  final bool showGoalProgress;
  final bool virtualMarksEnabled;
  final double targetGpa;

  // Offline cache & privacy/security
  final bool offlineCacheEnabled;
  final bool hideInRecents;

  // Food & filename builder
  final FoodSettings food;
  final FilenameConfig filename;

  const AppSettings({
    this.themePreset = ThemePresetId.coal,
    this.customAccentColor,
    this.colorizeMarks = true,
    this.colorizeAverages = true,
    this.showUnitWeight = false,
    this.compactCards = false,
    this.fontScale = 1.0,
    this.cardRadius = 18.0,
    this.showNavLabels = true,
    this.showBreaks = true,
    this.showLessonTimer = true,
    this.showLessonTopicOnCard = false,
    this.showHomeworkOnCard = true,
    this.showTeacher = true,
    this.teacherFormat = 'full',
    this.schoolStaffUrl = '',
    this.directHomeworkLinks = true,
    this.showCdzButtons = true,
    this.showCdzResults = true,
    this.openCdzInApp = true,
    this.showWeightedGpa = true,
    this.showGoalProgress = true,
    this.virtualMarksEnabled = true,
    this.targetGpa = 4.50,
    this.offlineCacheEnabled = true,
    this.hideInRecents = false,
    this.food = const FoodSettings(),
    this.filename = const FilenameConfig(),
  });

  bool get teacherFullFormat => teacherFormat == 'full';

  AppSettings copyWith({
    ThemePresetId? themePreset,
    int? customAccentColor,
    bool clearCustomAccent = false,
    bool? colorizeMarks,
    bool? colorizeAverages,
    bool? showUnitWeight,
    bool? compactCards,
    double? fontScale,
    double? cardRadius,
    bool? showNavLabels,
    bool? showBreaks,
    bool? showLessonTimer,
    bool? showLessonTopicOnCard,
    bool? showHomeworkOnCard,
    bool? showTeacher,
    String? teacherFormat,
    String? schoolStaffUrl,
    bool? directHomeworkLinks,
    bool? showCdzButtons,
    bool? showCdzResults,
    bool? openCdzInApp,
    bool? showWeightedGpa,
    bool? showGoalProgress,
    bool? virtualMarksEnabled,
    double? targetGpa,
    bool? offlineCacheEnabled,
    bool? hideInRecents,
    FoodSettings? food,
    FilenameConfig? filename,
  }) {
    return AppSettings(
      themePreset: themePreset ?? this.themePreset,
      customAccentColor:
          clearCustomAccent ? null : (customAccentColor ?? this.customAccentColor),
      colorizeMarks: colorizeMarks ?? this.colorizeMarks,
      colorizeAverages: colorizeAverages ?? this.colorizeAverages,
      showUnitWeight: showUnitWeight ?? this.showUnitWeight,
      compactCards: compactCards ?? this.compactCards,
      fontScale: fontScale ?? this.fontScale,
      cardRadius: cardRadius ?? this.cardRadius,
      showNavLabels: showNavLabels ?? this.showNavLabels,
      showBreaks: showBreaks ?? this.showBreaks,
      showLessonTimer: showLessonTimer ?? this.showLessonTimer,
      showLessonTopicOnCard:
          showLessonTopicOnCard ?? this.showLessonTopicOnCard,
      showHomeworkOnCard: showHomeworkOnCard ?? this.showHomeworkOnCard,
      showTeacher: showTeacher ?? this.showTeacher,
      teacherFormat: teacherFormat ?? this.teacherFormat,
      schoolStaffUrl: schoolStaffUrl ?? this.schoolStaffUrl,
      directHomeworkLinks: directHomeworkLinks ?? this.directHomeworkLinks,
      showCdzButtons: showCdzButtons ?? this.showCdzButtons,
      showCdzResults: showCdzResults ?? this.showCdzResults,
      openCdzInApp: openCdzInApp ?? this.openCdzInApp,
      showWeightedGpa: showWeightedGpa ?? this.showWeightedGpa,
      showGoalProgress: showGoalProgress ?? this.showGoalProgress,
      virtualMarksEnabled: virtualMarksEnabled ?? this.virtualMarksEnabled,
      targetGpa: targetGpa ?? this.targetGpa,
      offlineCacheEnabled: offlineCacheEnabled ?? this.offlineCacheEnabled,
      hideInRecents: hideInRecents ?? this.hideInRecents,
      food: food ?? this.food,
      filename: filename ?? this.filename,
    );
  }

  /// Resets visual/interface preferences while keeping school URL, security, cache, food, and filename rules.
  AppSettings resetInterfaceDefaults() {
    return AppSettings(
      schoolStaffUrl: schoolStaffUrl,
      offlineCacheEnabled: offlineCacheEnabled,
      hideInRecents: hideInRecents,
      food: food,
      filename: filename,
    );
  }

  Map<String, dynamic> toJson() => {
        'themePreset': themePreset.name,
        'customAccentColor': customAccentColor,
        'colorizeMarks': colorizeMarks,
        'colorizeAverages': colorizeAverages,
        'showUnitWeight': showUnitWeight,
        'compactCards': compactCards,
        'fontScale': fontScale,
        'cardRadius': cardRadius,
        'showNavLabels': showNavLabels,
        'showBreaks': showBreaks,
        'showLessonTimer': showLessonTimer,
        'showLessonTopicOnCard': showLessonTopicOnCard,
        'showHomeworkOnCard': showHomeworkOnCard,
        'showTeacher': showTeacher,
        'teacherFormat': teacherFormat,
        'teacherFullFormat': teacherFormat == 'full',
        'schoolStaffUrl': schoolStaffUrl,
        'directHomeworkLinks': directHomeworkLinks,
        'showCdzButtons': showCdzButtons,
        'showCdzResults': showCdzResults,
        'openCdzInApp': openCdzInApp,
        'showWeightedGpa': showWeightedGpa,
        'showGoalProgress': showGoalProgress,
        'virtualMarksEnabled': virtualMarksEnabled,
        'targetGpa': targetGpa,
        'offlineCacheEnabled': offlineCacheEnabled,
        'hideInRecents': hideInRecents,
        'food': food.toJson(),
        'filename': filename.toJson(),
      };

  factory AppSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AppSettings();
    final presetName = json['themePreset']?.toString() ?? 'coal';
    final preset = ThemePresetId.values.firstWhere(
      (e) => e.name == presetName,
      orElse: () => ThemePresetId.coal,
    );

    double readDouble(dynamic v, double fallback, double min, double max) {
      final parsed =
          v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? fallback;
      return parsed.clamp(min, max);
    }

    bool readBool(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;

    String resolvedTeacherFormat = 'full';
    final rawTf = json['teacherFormat']?.toString();
    if (rawTf == 'full' || rawTf == 'short' || rawTf == 'last') {
      resolvedTeacherFormat = rawTf!;
    } else if (json['teacherFullFormat'] is bool) {
      resolvedTeacherFormat =
          (json['teacherFullFormat'] as bool) ? 'full' : 'short';
    }

    return AppSettings(
      themePreset: preset,
      customAccentColor:
          json['customAccentColor'] is int ? json['customAccentColor'] as int : null,
      colorizeMarks: readBool('colorizeMarks', true),
      colorizeAverages: readBool('colorizeAverages', true),
      showUnitWeight: readBool('showUnitWeight', false),
      compactCards: readBool('compactCards', false),
      fontScale: readDouble(json['fontScale'], 1.0, 0.85, 1.20),
      cardRadius: readDouble(json['cardRadius'], 18.0, 8.0, 28.0),
      showNavLabels: readBool('showNavLabels', true),
      showBreaks: readBool('showBreaks', true),
      showLessonTimer: readBool('showLessonTimer', true),
      showLessonTopicOnCard: readBool('showLessonTopicOnCard', false),
      showHomeworkOnCard: readBool('showHomeworkOnCard', true),
      showTeacher: readBool('showTeacher', true),
      teacherFormat: resolvedTeacherFormat,
      schoolStaffUrl: json['schoolStaffUrl']?.toString() ?? '',
      directHomeworkLinks: readBool('directHomeworkLinks', true),
      showCdzButtons: readBool('showCdzButtons', true),
      showCdzResults: readBool('showCdzResults', true),
      openCdzInApp: readBool('openCdzInApp', true),
      showWeightedGpa: readBool('showWeightedGpa', true),
      showGoalProgress: readBool('showGoalProgress', true),
      virtualMarksEnabled: readBool('virtualMarksEnabled', true),
      targetGpa: readDouble(json['targetGpa'], 4.50, 2.5, 5.0),
      offlineCacheEnabled: readBool('offlineCacheEnabled', true),
      hideInRecents: readBool('hideInRecents', false),
      food: FoodSettings.fromJson(
        json['food'] is Map
            ? Map<String, dynamic>.from(json['food'] as Map)
            : null,
      ),
      filename: FilenameConfig.fromJson(
        json['filename'] is Map
            ? Map<String, dynamic>.from(json['filename'] as Map)
            : null,
      ),
    );
  }
}

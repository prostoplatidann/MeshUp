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
    final rawTokens = (json['tokens'] as List?)?.map((e) => e.toString()).toList() ?? [];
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
      teacherFormat: (tf == 'full' || tf == 'last' || tf == 'short') ? tf : 'short',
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
  final ThemePresetId themePreset;
  final int? customAccentColor;
  final bool showTeacher;
  final bool teacherFullFormat;
  final String schoolStaffUrl;
  final bool directHomeworkLinks;
  final bool showCdzButtons;
  final bool showCdzResults;
  final bool openCdzInApp;
  final bool showWeightedGpa;
  final bool virtualMarksEnabled;
  final double targetGpa;
  final FoodSettings food;
  final FilenameConfig filename;

  const AppSettings({
    this.themePreset = ThemePresetId.coal,
    this.customAccentColor,
    this.showTeacher = true,
    this.teacherFullFormat = true,
    this.schoolStaffUrl = '',
    this.directHomeworkLinks = true,
    this.showCdzButtons = true,
    this.showCdzResults = true,
    this.openCdzInApp = true,
    this.showWeightedGpa = true,
    this.virtualMarksEnabled = true,
    this.targetGpa = 4.50,
    this.food = const FoodSettings(),
    this.filename = const FilenameConfig(),
  });

  AppSettings copyWith({
    ThemePresetId? themePreset,
    int? customAccentColor,
    bool clearCustomAccent = false,
    bool? showTeacher,
    bool? teacherFullFormat,
    String? schoolStaffUrl,
    bool? directHomeworkLinks,
    bool? showCdzButtons,
    bool? showCdzResults,
    bool? openCdzInApp,
    bool? showWeightedGpa,
    bool? virtualMarksEnabled,
    double? targetGpa,
    FoodSettings? food,
    FilenameConfig? filename,
  }) {
    return AppSettings(
      themePreset: themePreset ?? this.themePreset,
      customAccentColor: clearCustomAccent ? null : (customAccentColor ?? this.customAccentColor),
      showTeacher: showTeacher ?? this.showTeacher,
      teacherFullFormat: teacherFullFormat ?? this.teacherFullFormat,
      schoolStaffUrl: schoolStaffUrl ?? this.schoolStaffUrl,
      directHomeworkLinks: directHomeworkLinks ?? this.directHomeworkLinks,
      showCdzButtons: showCdzButtons ?? this.showCdzButtons,
      showCdzResults: showCdzResults ?? this.showCdzResults,
      openCdzInApp: openCdzInApp ?? this.openCdzInApp,
      showWeightedGpa: showWeightedGpa ?? this.showWeightedGpa,
      virtualMarksEnabled: virtualMarksEnabled ?? this.virtualMarksEnabled,
      targetGpa: targetGpa ?? this.targetGpa,
      food: food ?? this.food,
      filename: filename ?? this.filename,
    );
  }

  Map<String, dynamic> toJson() => {
        'themePreset': themePreset.name,
        'customAccentColor': customAccentColor,
        'showTeacher': showTeacher,
        'teacherFullFormat': teacherFullFormat,
        'schoolStaffUrl': schoolStaffUrl,
        'directHomeworkLinks': directHomeworkLinks,
        'showCdzButtons': showCdzButtons,
        'showCdzResults': showCdzResults,
        'openCdzInApp': openCdzInApp,
        'showWeightedGpa': showWeightedGpa,
        'virtualMarksEnabled': virtualMarksEnabled,
        'targetGpa': targetGpa,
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
    final rawTarget = json['targetGpa'];
    final target = rawTarget is num ? rawTarget.toDouble() : double.tryParse('${rawTarget ?? ''}') ?? 4.50;

    return AppSettings(
      themePreset: preset,
      customAccentColor: json['customAccentColor'] is int ? json['customAccentColor'] as int : null,
      showTeacher: json['showTeacher'] is bool ? json['showTeacher'] as bool : true,
      teacherFullFormat: json['teacherFullFormat'] is bool ? json['teacherFullFormat'] as bool : true,
      schoolStaffUrl: json['schoolStaffUrl']?.toString() ?? '',
      directHomeworkLinks: json['directHomeworkLinks'] is bool ? json['directHomeworkLinks'] as bool : true,
      showCdzButtons: json['showCdzButtons'] is bool ? json['showCdzButtons'] as bool : true,
      showCdzResults: json['showCdzResults'] is bool ? json['showCdzResults'] as bool : true,
      openCdzInApp: json['openCdzInApp'] is bool ? json['openCdzInApp'] as bool : true,
      showWeightedGpa: json['showWeightedGpa'] is bool ? json['showWeightedGpa'] as bool : true,
      virtualMarksEnabled: json['virtualMarksEnabled'] is bool ? json['virtualMarksEnabled'] as bool : true,
      targetGpa: target.clamp(2.5, 5.0),
      food: FoodSettings.fromJson(json['food'] as Map<String, dynamic>?),
      filename: FilenameConfig.fromJson(json['filename'] as Map<String, dynamic>?),
    );
  }
}

import 'dart:convert';
import 'frog_presence.dart';
export 'frog_presence.dart';
import 'block_frame_rule.dart';
import 'interaction_style.dart';
export 'interaction_style.dart';
import 'homework_filters.dart';
import 'custom_event.dart';
import 'olympiad_models.dart';
import 'pinned_material.dart';

export 'block_frame_rule.dart';
export 'homework_filters.dart';
part 'shortcut_placements.dart';

enum LessonMaterialMode {
  original('Как в МЭШ'),
  numbered('Материал 1, Материал 2…'),
  hidden('Скрыть');

  final String label;
  const LessonMaterialMode(this.label);

  String title(String originalTitle, int index) =>
      this == numbered ? 'Материал ${index + 1}' : originalTitle;
}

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
    final rawSep = json['separator']?.toString() ?? ' — ';
    final cleanSep = rawSep.length > 8 ? ' — ' : rawSep;

    return FilenameConfig(
      tokens: tokens,
      enabled: enabled,
      separator: cleanSep,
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

/// All available bottom navigation bar items (user can add, remove, and reorder).
enum NavTabId {
  schedule,
  homeworks,
  marks,
  events,
  school,
  profile,
  reader,
}

/// Small decorative blocks have independent switches; hiding a badge does not
/// hide the underlying mark, lesson, homework or error from its detail page.
enum DiaryBadge {
  homeworkCount('Задания · число невыполненных в нижней панели'),
  offline('Баннер офлайн-режима в дневнике'),
  lessonMarks('Расписание · оценки на карточке урока'),
  test('Расписание · вид проверочной работы'),
  source('Расписание · тип события'),
  room('Расписание · кабинет'),
  missed('Расписание · пропуск'),
  canceled('Расписание · отмена урока'),
  replacement('Расписание · замена учителя'),
  remote('Расписание · значок видеоурока'),
  homeworkDone('Расписание · отметка выполнения ДЗ'),
  cdzCounts('Расписание · счётчики ЦДЗ'),
  olympiadNotifications('Олимпиады · подсказка о разрешении уведомлений');

  final String label;
  const DiaryBadge(this.label);
}

/// All tiles available for the «Школа» tab (reorderable, hideable, extensible).
/// Core tiles are shown by default; secondary captured MESH subsystems are
/// strictly disabled by default and opt-in only.
enum SchoolTileId {
  // --- Minimal default dashboard (enabled by default) ---
  nutritionToday,
  importantToday,
  quickAccess,

  // --- Core tiles (available in «Настроить Школу», off by default) ---
  moskvenokBalance,
  foodMenu,
  olympiads,
  schoolInfo,
  sections,
  subgroups,

  // --- Optional MESH subsystems from captured API (disabled by default) ---
  classRating,
  finalMarks,
  testAndExams,
  projectWorks,
  academicDebts,
  subjectPrograms,
  bookFund,
  studentPortfolio,
  gamification,
  schoolNews,
  schoolEvents,
  yearCalendar,
  meshHelp,
}

extension SchoolTileMeta on SchoolTileId {
  /// Secondary MESH subsystems that can also live as contextual shortcuts.
  /// Core School blocks (even when hidden) are not optional MESH extras.
  bool get isOptionalMeshExtra => meshWebUrl != null;

  String get title {
    switch (this) {
      case SchoolTileId.nutritionToday:
        return 'Питание сегодня';
      case SchoolTileId.importantToday:
        return 'Важное';
      case SchoolTileId.quickAccess:
        return 'Быстрый доступ';
      case SchoolTileId.moskvenokBalance:
        return 'Баланс «Москвёнок»';
      case SchoolTileId.foodMenu:
        return 'Меню столовой';
      case SchoolTileId.olympiads:
        return 'Олимпиады и результаты';
      case SchoolTileId.schoolInfo:
        return 'Образовательная организация';
      case SchoolTileId.sections:
        return 'Кружки и секции';
      case SchoolTileId.subgroups:
        return 'Учебные подгруппы';
      case SchoolTileId.classRating:
        return 'Рейтинг в классе';
      case SchoolTileId.finalMarks:
        return 'Итоговые оценки';
      case SchoolTileId.testAndExams:
        return 'Контрольные и экзамены';
      case SchoolTileId.projectWorks:
        return 'Проектные работы';
      case SchoolTileId.academicDebts:
        return 'Академические задолженности';
      case SchoolTileId.subjectPrograms:
        return 'Предметы, программы и навыки';
      case SchoolTileId.bookFund:
        return 'Учебники и книжный фонд';
      case SchoolTileId.studentPortfolio:
        return 'Портфолио учащегося';
      case SchoolTileId.gamification:
        return 'Геймификация МЭШ';
      case SchoolTileId.schoolNews:
        return 'Новости и каналы школы';
      case SchoolTileId.schoolEvents:
        return 'Мероприятия и афиша';
      case SchoolTileId.yearCalendar:
        return 'Календарь учебного года';
      case SchoolTileId.meshHelp:
        return 'Справка и видео МЭШ';
    }
  }

  String get subtitle {
    switch (this) {
      case SchoolTileId.nutritionToday:
        return 'Баланс «Москвёнок», лимит и питание на сегодня';
      case SchoolTileId.importantToday:
        return 'Ближайшая олимпиада или результат на проверке';
      case SchoolTileId.quickAccess:
        return 'Олимпиады, о школе и календарь учебного года';
      case SchoolTileId.moskvenokBalance:
        return 'Текущий остаток, дневной лимит и расходы';
      case SchoolTileId.foodMenu:
        return 'Комплексы и буфет на выбранный день';
      case SchoolTileId.olympiads:
        return 'ВсОШ, МОШ, баллы, разбор заданий, дипломы и трекер';
      case SchoolTileId.schoolInfo:
        return 'Название школы, директор, телефон и сайт педсостава';
      case SchoolTileId.sections:
        return 'Записи в кружки и объединения доп. образования';
      case SchoolTileId.subgroups:
        return 'Список профильных и языковых подгрупп класса';
      case SchoolTileId.classRating:
        return 'Место по среднему баллу в классе и по отдельным предметам';
      case SchoolTileId.finalMarks:
        return 'Сводная таблица триместровых, полугодовых и годовых оценок';
      case SchoolTileId.testAndExams:
        return 'График контрольных работ, диагностики МЦКО и экзамены ГИА';
      case SchoolTileId.projectWorks:
        return 'Темы, руководители и статусы школьных проектов';
      case SchoolTileId.academicDebts:
        return 'Контроль академических задолженностей и пересдач';
      case SchoolTileId.subjectPrograms:
        return 'Тематическое планирование, учебные темы и освоенные навыки';
      case SchoolTileId.bookFund:
        return 'Выданные бумажные учебники и школьный книжный фонд';
      case SchoolTileId.studentPortfolio:
        return 'Учёба, Наука, Спорт/ГТО, Творчество, Культура, Профессия';
      case SchoolTileId.gamification:
        return 'Задания за звёзды и подарки одноклассникам';
      case SchoolTileId.schoolNews:
        return 'Лента новостей школы и подписки на каналы МЭШ';
      case SchoolTileId.schoolEvents:
        return 'Школьные и городские образовательные события';
      case SchoolTileId.yearCalendar:
        return 'Учебные периоды, каникулы и праздничные дни';
      case SchoolTileId.meshHelp:
        return 'Официальная база знаний и видеоинструкции МЭШ';
    }
  }

  /// Authenticated MESH web URL for optional captured subsystems.
  String? get meshWebUrl {
    switch (this) {
      case SchoolTileId.classRating:
        return 'https://school.mos.ru/diary/marks/rating';
      case SchoolTileId.finalMarks:
        return 'https://school.mos.ru/diary/marks/final-marks';
      case SchoolTileId.testAndExams:
        return 'https://school.mos.ru/diary/study/test-works';
      case SchoolTileId.projectWorks:
        return 'https://school.mos.ru/diary/homeworks/project-works';
      case SchoolTileId.academicDebts:
        return 'https://school.mos.ru/diary/study/academic-debts';
      case SchoolTileId.subjectPrograms:
        return 'https://school.mos.ru/diary/study/subjects';
      case SchoolTileId.bookFund:
        return 'https://school.mos.ru/bookfund/';
      case SchoolTileId.studentPortfolio:
        return 'https://school.mos.ru/portfolio/student/study';
      case SchoolTileId.gamification:
        return 'https://school.mos.ru/diary/study/gamification';
      case SchoolTileId.schoolNews:
        return 'https://school.mos.ru/news/user';
      case SchoolTileId.schoolEvents:
        return 'https://school.mos.ru/diary/school/events';
      case SchoolTileId.yearCalendar:
        return 'https://school.mos.ru/diary/schedules/year';
      case SchoolTileId.meshHelp:
        return 'https://school.mos.ru/help';
      default:
        return null;
    }
  }
}

/// Computed attestation progress for a single subject in an active study period.
class AttestationStatus {
  final int currentCount;
  final int minRequired;
  final int recommendedCount;
  final bool isCustomOverride;
  final String workloadHint;

  const AttestationStatus({
    required this.currentCount,
    required this.minRequired,
    required this.recommendedCount,
    this.isCustomOverride = false,
    this.workloadHint = '',
  });

  int get remainingToMin =>
      (minRequired - currentCount).clamp(0, 99);

  int get remainingToRecommended =>
      (recommendedCount - currentCount).clamp(0, 99);

  bool get hasMetMinimum => currentCount >= minRequired;
  bool get hasMetRecommended => currentCount >= recommendedCount;

  /// Concise Russian pluralization: 1 оценку, 2 оценки, 5 оценок.
  static String pluralAccusative(int n) {
    final mod100 = n.abs() % 100;
    final mod10 = n.abs() % 10;
    if (mod100 >= 11 && mod100 <= 19) return '$n оценок';
    if (mod10 == 1) return '$n оценку';
    if (mod10 >= 2 && mod10 <= 4) return '$n оценки';
    return '$n оценок';
  }

  static String pluralGenitive(int n) {
    final mod100 = n.abs() % 100;
    final mod10 = n.abs() % 10;
    if (mod100 >= 11 && mod100 <= 19) return '$n оценок';
    if (mod10 == 1) return '$n оценка';
    if (mod10 >= 2 && mod10 <= 4) return '$n оценки';
    return '$n оценок';
  }

  String shortBadgeText({required String displayMode}) {
    if (!hasMetMinimum) {
      return 'До аттестации: ещё ${pluralGenitive(remainingToMin)} ($currentCount из $minRequired)';
    }
    if (displayMode != 'min_only' && !hasMetRecommended) {
      return 'Мин. есть ($currentCount/$minRequired) · лучше ещё $remainingToRecommended';
    }
    return 'Аттестация: $currentCount из $minRequired';
  }

  bool shouldDisplay({required String displayMode}) {
    if (!hasMetMinimum) return true;
    if (displayMode == 'deficit') return !hasMetRecommended;
    if (displayMode == 'always') return true;
    return false; // 'min_only'
  }
}

/// User-defined target for one subject or for the overall GPA.
///
/// [grade] is the chosen target mark (3, 4 or 5) shown as a label/preset,
/// while [threshold] is the explicit, editable average mark used in all
/// calculations (for example grade 4 with threshold 3.50).
class SubjectGoal {
  static const int minGrade = 3;
  static const int maxGrade = 5;
  static const double minThreshold = 2.5;
  static const double maxThreshold = 5.0;

  final int grade;
  final double threshold;

  const SubjectGoal({required this.grade, required this.threshold});

  /// Default average threshold for a chosen target mark.
  static double defaultThresholdForGrade(int grade) {
    switch (grade.clamp(minGrade, maxGrade)) {
      case 5:
        return 4.5;
      case 4:
        return 3.5;
      default:
        return 2.5;
    }
  }

  /// Builds a goal for [grade] with its default threshold.
  factory SubjectGoal.forGrade(int grade) {
    final g = grade.clamp(minGrade, maxGrade);
    return SubjectGoal(grade: g, threshold: defaultThresholdForGrade(g));
  }

  /// Grade label matching [threshold], used to migrate legacy `targetGpa`.
  static int gradeForThreshold(double threshold) {
    if (threshold >= 4.5 - 1e-9) return 5;
    if (threshold >= 3.5 - 1e-9) return 4;
    return 3;
  }

  static double _sanitizeThreshold(double value) {
    if (value.isNaN || value.isInfinite) return minThreshold;
    final clamped = value.clamp(minThreshold, maxThreshold);
    return ((clamped + 1e-9) * 100.0).round() / 100.0;
  }

  SubjectGoal copyWith({int? grade, double? threshold}) {
    return SubjectGoal(
      grade: (grade ?? this.grade).clamp(minGrade, maxGrade),
      threshold:
          _sanitizeThreshold(threshold ?? this.threshold),
    );
  }

  Map<String, dynamic> toJson() => {
        'grade': grade,
        'threshold': threshold,
      };

  factory SubjectGoal.fromJson(Map<String, dynamic>? json) {
    if (json == null) return SubjectGoal.forGrade(maxGrade);
    final rawGrade = json['grade'];
    final parsedGrade = rawGrade is num && rawGrade.isFinite
        ? rawGrade.toInt()
        : int.tryParse('${rawGrade ?? ''}'.trim());
    final grade = (parsedGrade ?? maxGrade).clamp(minGrade, maxGrade);

    final rawThreshold = json['threshold'];
    double? parsedThreshold;
    if (rawThreshold is num) {
      parsedThreshold = rawThreshold.toDouble();
    } else {
      parsedThreshold =
          double.tryParse('${rawThreshold ?? ''}'.trim().replaceAll(',', '.'));
    }
    if (parsedThreshold == null ||
        parsedThreshold.isNaN ||
        parsedThreshold.isInfinite) {
      parsedThreshold = defaultThresholdForGrade(grade);
    }
    final normalized = _sanitizeThreshold(parsedThreshold);
    return SubjectGoal(
      grade: parsedGrade == null ? gradeForThreshold(normalized) : grade,
      threshold: normalized,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SubjectGoal &&
      other.grade == grade &&
      (other.threshold - threshold).abs() < 1e-9;

  @override
  int get hashCode => Object.hash(grade, (threshold * 100).round());

  @override
  String toString() => 'SubjectGoal($grade, ${threshold.toStringAsFixed(2)})';
}

class AppSettings {
  /// Sentinel value for [customBlockBorderColor] meaning «no regular border».
  static const int borderlessSentinel = 0x00000000;

  static const List<NavTabId> defaultNavTabs = [
    NavTabId.schedule,
    NavTabId.homeworks,
    NavTabId.marks,
    NavTabId.school,
    NavTabId.profile,
  ];

  static const List<NavTabId> eventsPresetNavTabs = [
    NavTabId.schedule,
    NavTabId.homeworks,
    NavTabId.marks,
    NavTabId.events,
    NavTabId.profile,
  ];

  static const List<NavTabId> compactPresetNavTabs = [
    NavTabId.schedule,
    NavTabId.marks,
    NavTabId.profile,
  ];

  static const List<SchoolTileId> defaultSchoolTiles = [
    SchoolTileId.nutritionToday,
    SchoolTileId.importantToday,
    SchoolTileId.quickAccess,
  ];

  /// Pre-1.9 default list: kept only to migrate untouched installs to the new
  /// minimal dashboard. Explicit custom tile lists are never rewritten.
  static const List<SchoolTileId> legacyDefaultSchoolTiles = [
    SchoolTileId.moskvenokBalance,
    SchoolTileId.foodMenu,
    SchoolTileId.olympiads,
    SchoolTileId.schoolInfo,
    SchoolTileId.sections,
    SchoolTileId.subgroups,
  ];

  /// Ensures valid bottom bar: unique entries, always keeps [NavTabId.profile]
  /// so user can never lose Settings access, and at least 2 tabs for Material 3.
  static List<NavTabId> sanitizeNavTabs(List<NavTabId> raw) {
    final unique = <NavTabId>[];
    for (final t in raw) {
      if (!unique.contains(t)) unique.add(t);
    }
    if (!unique.contains(NavTabId.profile)) {
      unique.add(NavTabId.profile);
    }
    if (unique.length < 2) {
      unique.insert(0, NavTabId.schedule);
    }
    return List.unmodifiable(unique);
  }

  /// Deduplicates School tiles while allowing full user control (including hiding all).
  static List<SchoolTileId> sanitizeSchoolTiles(List<SchoolTileId> raw) {
    final unique = <SchoolTileId>[];
    for (final t in raw) {
      if (!unique.contains(t)) unique.add(t);
    }
    return List.unmodifiable(unique);
  }

  // Appearance, blocks & borders customization
  final ThemePresetId themePreset;
  final int? customAccentColor;
  final int? customBlockColor; // null = theme surface1
  final int? customBlockBorderColor; // null = theme border; 0 = borderless
  final List<BlockFrameRule> blockFrameRules;
  final double blockBorderWidth; // 1.0 | 1.5 | 2.0
  final Map<String, int> markFills;
  final bool outlineMarks;
  final int? markOutlineColor;
  final bool colorizeMarks;
  final bool colorizeAverages;
  final bool showUnitWeight;
  final bool compactCards;
  final double fontScale; // 0.92 | 1.0 | 1.08
  final double sectionSpacing;
  final double cardRadius; // 12.0 | 18.0 | 24.0
  final FrogPresence frogPresence;
  final FrogLifeOptions frogLife;
  final bool showNavLabels;
  final List<NavTabId> navTabs;
  final List<SchoolTileId> schoolTiles;

  // Optional captured MESH subsystems (STRICTLY disabled by default)
  final List<String> enabledMeshExtras;

  // Schedule, after-school events & ЦДЗ display
  final bool showProfileSyncPill;
  final bool showProfileSchoolPassPill;
  final bool hideSchoolPassWhenEmpty;
  final bool showProfileRolePill;
  final bool showProfileClassPill;
  final bool showProfileSchoolName;
  final bool showScheduleProfileHeader;
  final bool showWebFallbackLink;
  final bool showOlympiadTracker;
  final bool showOlympiadLive;
  final bool showOlympiadUpcoming;
  final bool showOlympiadDocuments;
  final bool showProfileHiddenTabs;
  final List<DiaryBadge> hiddenBadges;
  bool showsBadge(DiaryBadge id) => !hiddenBadges.contains(id);
  final HomeworkFilterLayout homeworkFilterLayout;
  final HomeworkFilter homeworkFilter;
  final bool showBreaks;
  final bool showLessonTimer;
  final bool showLessonTopicOnCard;
  final bool showHomeworkOnCard;
  final bool showPinnedFilesOnCard;
  final bool showMeshExtraEvents; // MESH after-school AE/EC/EVENTS/OLYMPIAD/PROF
  final bool showCustomEventsInSchedule; // User's own events in schedule
  final List<String> hiddenAfterSchoolKeys; // Explicitly dismissed MESH extras
  final bool showTeacher;
  final String teacherFormat; // 'full' | 'short' | 'last'
  final String schoolStaffUrl;
  final bool directHomeworkLinks;
  final LessonMaterialMode materialMode;
  final bool showCdzButtons;
  final bool showCdzResults;
  final bool openCdzInApp;

  // Personal event notifications
  final bool notificationsEnabled;
  final int olympiadScoreAlerts;
  final List<String> olympiadScoreWatchKeys;
  final bool privateReminders;
  final bool showLockScreenNotificationText;
  final bool keepWebViewCookies;
  final int defaultReminderMinutes;

  // Marks, trimester final marks, attestation & virtual calculator
  final bool showWeightedGpa;
  final bool showGoalProgress;
  final bool virtualMarksEnabled;
  final double targetGpa; // overall goal threshold (legacy field, still used)
  final int overallGoalGrade; // 3..5 label/preset for targetGpa
  final Map<String, SubjectGoal> subjectGoals; // normalized subject key -> goal
  final bool preferFinalMarkInSubjectCard; // show ✓ 5 итог.оценка instead of GPA
  final bool showGpaSubtextWhenFinalPosted; // optional small GPA under period
  final InteractionStyle interactions;
  final bool showOverallGpa; // Overall GPA card; off by default.
  final bool showSubjectAverages; // Subject-card averages; off by default.
  final bool showAttestationCounter;
  final String attestationDisplayMode; // 'deficit' | 'min_only' | 'always'
  final bool attestationAutoByWorkload;
  final int attestationDefaultMin; // default 3
  final int attestationBiweeklyMin; // 1 hr / 2 weeks -> min 2 (rec 3)
  final int attestationOneHourMin; // 1 hr / week -> min 3
  final int attestationTwoHoursMin; // 2 hrs / week -> min 4
  final int attestationThreePlusMin; // 3+ hrs / week -> min 5
  final Map<String, int> subjectAttestationOverrides; // subjectKey -> minMarks

  // Offline cache, PIN/biometric app lock & privacy
  final bool offlineCacheEnabled;
  final bool hideInRecents;
  final bool allowScreenshotsWithPin;
  final bool biometricUnlockEnabled;
  final int autoLockSeconds; // 0 (immediately) | 30 | 60 | 300

  // GitHub auto-update stub settings
  final bool autoCheckUpdates;
  final String updateChannel; // 'stable' | 'beta'

  // Food & filename builder
  final FoodSettings food;
  final FilenameConfig filename;

  const AppSettings({
    this.themePreset = ThemePresetId.coal,
    this.customAccentColor,
    this.customBlockColor,
    this.customBlockBorderColor,
    this.blockFrameRules = BlockFrameRule.defaults,
    this.blockBorderWidth = 1.5,
    this.markFills = const {},
    this.outlineMarks = false,
    this.markOutlineColor,
    this.colorizeMarks = true,
    this.colorizeAverages = true,
    this.showUnitWeight = false,
    this.compactCards = false,
    this.fontScale = 1.0,
    this.sectionSpacing = 16.0,
    this.cardRadius = 18.0,
    this.frogPresence = FrogPresence.companion,
    this.frogLife = const FrogLifeOptions(),
    this.showNavLabels = true,
    this.navTabs = defaultNavTabs,
    this.schoolTiles = defaultSchoolTiles,
    this.enabledMeshExtras = const [],
    this.showProfileSyncPill = true,
    this.showProfileSchoolPassPill = true,
    this.hideSchoolPassWhenEmpty = false,
    this.showProfileRolePill = true,
    this.showProfileClassPill = true,
    this.showProfileSchoolName = true,
    this.showScheduleProfileHeader = true,
    this.showWebFallbackLink = true,
    this.showOlympiadTracker = true,
    this.showOlympiadLive = true,
    this.showOlympiadUpcoming = true,
    this.showOlympiadDocuments = true,
    this.showProfileHiddenTabs = true,
    this.hiddenBadges = const [],
    this.homeworkFilterLayout = HomeworkFilterLayout.panel,
    this.homeworkFilter = HomeworkFilter.upcoming,
    this.showBreaks = true,
    this.showLessonTimer = true,
    this.showLessonTopicOnCard = false,
    this.showHomeworkOnCard = true,
    this.showPinnedFilesOnCard = true,
    this.showMeshExtraEvents = true,
    this.showCustomEventsInSchedule = true,
    this.hiddenAfterSchoolKeys = const [],
    this.showTeacher = true,
    this.teacherFormat = 'full',
    this.schoolStaffUrl = '',
    this.directHomeworkLinks = true,
    this.materialMode = LessonMaterialMode.original,
    this.showCdzButtons = true,
    this.showCdzResults = true,
    this.openCdzInApp = true,
    this.notificationsEnabled = true,
    this.olympiadScoreAlerts = 0,
    this.olympiadScoreWatchKeys = const [],
    this.privateReminders = true,
    this.showLockScreenNotificationText = false,
    this.keepWebViewCookies = false,
    this.defaultReminderMinutes = 15,
    this.showWeightedGpa = true,
    this.showGoalProgress = true,
    this.virtualMarksEnabled = true,
    this.targetGpa = 4.50,
    this.overallGoalGrade = 5,
    this.subjectGoals = const {},
    this.preferFinalMarkInSubjectCard = true,
    this.showGpaSubtextWhenFinalPosted = false,
    this.interactions = const InteractionStyle(),
    this.showOverallGpa = false,
    this.showSubjectAverages = false,
    this.showAttestationCounter = true,
    this.attestationDisplayMode = 'deficit',
    this.attestationAutoByWorkload = true,
    this.attestationDefaultMin = 3,
    this.attestationBiweeklyMin = 2,
    this.attestationOneHourMin = 3,
    this.attestationTwoHoursMin = 4,
    this.attestationThreePlusMin = 5,
    this.subjectAttestationOverrides = const {},
    this.offlineCacheEnabled = true,
    this.hideInRecents = false,
    this.allowScreenshotsWithPin = false,
    this.biometricUnlockEnabled = false,
    this.autoLockSeconds = 0,
    this.autoCheckUpdates = true,
    this.updateChannel = 'stable',
    this.food = const FoodSettings(),
    this.filename = const FilenameConfig(),
  });

  bool get teacherFullFormat => teacherFormat == 'full';

  bool isMeshExtraEnabled(String id) => enabledMeshExtras.contains(id);

  int get enabledOptionalMeshCount => SchoolTileId.values
      .where((tile) => tile.isOptionalMeshExtra && placementsOf(tile).isNotEmpty)
      .length;

  int? attestationOverrideFor(String subjectName) {
    final key = PinnedMaterial.normalizeSubjectKey(subjectName);
    return subjectAttestationOverrides[key];
  }

  /// General goal applied to the overall GPA and to subjects without their own.
  SubjectGoal get overallGoal =>
      SubjectGoal(grade: overallGoalGrade, threshold: targetGpa);

  SubjectGoal? subjectGoalFor(String subjectName) {
    final key = PinnedMaterial.normalizeSubjectKey(subjectName);
    if (key.isEmpty) return null;
    return subjectGoals[key];
  }

  bool hasSubjectGoal(String subjectName) => subjectGoalFor(subjectName) != null;

  /// Goal for [subjectName]: its own when set, otherwise the general goal.
  SubjectGoal goalForSubject(String subjectName) =>
      subjectGoalFor(subjectName) ?? overallGoal;

  AppSettings withSubjectGoal(String subjectName, SubjectGoal goal) {
    final key = PinnedMaterial.normalizeSubjectKey(subjectName);
    if (key.isEmpty) return this;
    return copyWith(
      subjectGoals: Map<String, SubjectGoal>.unmodifiable({
        ...subjectGoals,
        key: goal,
      }),
    );
  }

  AppSettings withoutSubjectGoal(String subjectName) {
    final key = PinnedMaterial.normalizeSubjectKey(subjectName);
    if (key.isEmpty || !subjectGoals.containsKey(key)) return this;
    final next = Map<String, SubjectGoal>.from(subjectGoals)..remove(key);
    return copyWith(subjectGoals: Map<String, SubjectGoal>.unmodifiable(next));
  }

  AppSettings withOverallGoal(SubjectGoal goal) => copyWith(
        overallGoalGrade: goal.grade,
        targetGpa: goal.threshold,
      );

  /// Evaluates required & recommended marks count for attestation in [subjectName].
  AttestationStatus evaluateAttestation({
    required String subjectName,
    required int gradedMarksCount,
    double? weeklyHours,
  }) {
    final key = PinnedMaterial.normalizeSubjectKey(subjectName);
    final override = subjectAttestationOverrides[key];
    if (override != null) {
      final minVal = override.clamp(1, 10);
      return AttestationStatus(
        currentCount: gradedMarksCount,
        minRequired: minVal,
        recommendedCount: minVal == 2 ? 3 : minVal,
        isCustomOverride: true,
        workloadHint: 'своя норма',
      );
    }

    if (attestationAutoByWorkload && weeklyHours != null && weeklyHours > 0) {
      if (weeklyHours <= 0.75) {
        final minVal = attestationBiweeklyMin.clamp(1, 10);
        return AttestationStatus(
          currentCount: gradedMarksCount,
          minRequired: minVal,
          recommendedCount: (minVal + 1).clamp(minVal, 10),
          workloadHint: '1 ч в 2 нед.',
        );
      }
      if (weeklyHours <= 1.4) {
        final minVal = attestationOneHourMin.clamp(1, 10);
        return AttestationStatus(
          currentCount: gradedMarksCount,
          minRequired: minVal,
          recommendedCount: minVal,
          workloadHint: '1 ч/нед.',
        );
      }
      if (weeklyHours <= 2.4) {
        final minVal = attestationTwoHoursMin.clamp(1, 10);
        return AttestationStatus(
          currentCount: gradedMarksCount,
          minRequired: minVal,
          recommendedCount: minVal,
          workloadHint: '2 ч/нед.',
        );
      }
      final minVal = attestationThreePlusMin.clamp(1, 10);
      return AttestationStatus(
        currentCount: gradedMarksCount,
        minRequired: minVal,
        recommendedCount: minVal,
        workloadHint: '${weeklyHours.round()} ч/нед.',
      );
    }

    final minVal = attestationDefaultMin.clamp(1, 10);
    return AttestationStatus(
      currentCount: gradedMarksCount,
      minRequired: minVal,
      recommendedCount: minVal == 2 ? 3 : minVal,
    );
  }

  /// Keep device appearance, not choices linked to a particular pupil or school.
  AppSettings withoutAccountData() => copyWith(
    olympiadScoreWatchKeys: const [], hiddenAfterSchoolKeys: const [],
    schoolStaffUrl: '', subjectGoals: const {}, subjectAttestationOverrides: const {},
  );

  AppSettings copyWith({
    ThemePresetId? themePreset,
    int? customAccentColor,
    bool clearCustomAccent = false,
    int? customBlockColor,
    bool clearCustomBlockColor = false,
    int? customBlockBorderColor,
    bool clearCustomBlockBorderColor = false,
    List<BlockFrameRule>? blockFrameRules,
    double? blockBorderWidth,
    Map<String, int>? markFills,
    bool? outlineMarks,
    int? markOutlineColor,
    bool clearMarkOutlineColor = false,
    bool? colorizeMarks,
    bool? colorizeAverages,
    bool? showUnitWeight,
    bool? compactCards,
    double? fontScale,
    double? sectionSpacing,
    double? cardRadius,
    FrogPresence? frogPresence,
    FrogLifeOptions? frogLife,
    bool? showNavLabels,
    List<NavTabId>? navTabs,
    List<SchoolTileId>? schoolTiles,
    List<String>? enabledMeshExtras,
    bool? showProfileSyncPill,
    bool? showProfileSchoolPassPill,
    bool? hideSchoolPassWhenEmpty,
    bool? showProfileRolePill,
    bool? showProfileClassPill,
    bool? showProfileSchoolName,
    bool? showScheduleProfileHeader,
    bool? showWebFallbackLink,
    bool? showOlympiadTracker,
    bool? showOlympiadLive,
    bool? showOlympiadUpcoming,
    bool? showOlympiadDocuments,
    bool? showProfileHiddenTabs,
    List<DiaryBadge>? hiddenBadges,
    HomeworkFilterLayout? homeworkFilterLayout,
    HomeworkFilter? homeworkFilter,
    bool? showBreaks,
    bool? showLessonTimer,
    bool? showLessonTopicOnCard,
    bool? showHomeworkOnCard,
    bool? showPinnedFilesOnCard,
    bool? showMeshExtraEvents,
    bool? showCustomEventsInSchedule,
    List<String>? hiddenAfterSchoolKeys,
    bool? showTeacher,
    String? teacherFormat,
    String? schoolStaffUrl,
    bool? directHomeworkLinks,
    LessonMaterialMode? materialMode,
    bool? showCdzButtons,
    bool? showCdzResults,
    bool? openCdzInApp,
    bool? notificationsEnabled,
    int? olympiadScoreAlerts,
    List<String>? olympiadScoreWatchKeys,
    bool? privateReminders,
    bool? showLockScreenNotificationText,
    bool? keepWebViewCookies,
    int? defaultReminderMinutes,
    bool? showWeightedGpa,
    bool? showGoalProgress,
    bool? virtualMarksEnabled,
    double? targetGpa,
    int? overallGoalGrade,
    Map<String, SubjectGoal>? subjectGoals,
    bool? preferFinalMarkInSubjectCard,
    bool? showGpaSubtextWhenFinalPosted,
    InteractionStyle? interactions,
    bool? showOverallGpa,
    bool? showSubjectAverages,
    bool? showAttestationCounter,
    String? attestationDisplayMode,
    bool? attestationAutoByWorkload,
    int? attestationDefaultMin,
    int? attestationBiweeklyMin,
    int? attestationOneHourMin,
    int? attestationTwoHoursMin,
    int? attestationThreePlusMin,
    Map<String, int>? subjectAttestationOverrides,
    bool? offlineCacheEnabled,
    bool? hideInRecents,
    bool? allowScreenshotsWithPin,
    bool? biometricUnlockEnabled,
    int? autoLockSeconds,
    bool? autoCheckUpdates,
    String? updateChannel,
    FoodSettings? food,
    FilenameConfig? filename,
  }) {
    return AppSettings(
      themePreset: themePreset ?? this.themePreset,
      customAccentColor: clearCustomAccent
          ? null
          : (customAccentColor ?? this.customAccentColor),
      customBlockColor: clearCustomBlockColor
          ? null
          : (customBlockColor ?? this.customBlockColor),
      customBlockBorderColor: clearCustomBlockBorderColor
          ? null
          : (customBlockBorderColor ?? this.customBlockBorderColor),
      blockFrameRules: blockFrameRules == null
          ? this.blockFrameRules
          : List.unmodifiable(blockFrameRules),
      blockBorderWidth: blockBorderWidth ?? this.blockBorderWidth,
      markFills: markFills ?? this.markFills,
      outlineMarks: outlineMarks ?? this.outlineMarks,
      markOutlineColor: clearMarkOutlineColor ? null : markOutlineColor ?? this.markOutlineColor,
      colorizeMarks: colorizeMarks ?? this.colorizeMarks,
      colorizeAverages: colorizeAverages ?? this.colorizeAverages,
      showUnitWeight: showUnitWeight ?? this.showUnitWeight,
      compactCards: compactCards ?? this.compactCards,
      fontScale: fontScale ?? this.fontScale,
      sectionSpacing: sectionSpacing ?? this.sectionSpacing,
      cardRadius: cardRadius ?? this.cardRadius,
      frogPresence: frogPresence ?? this.frogPresence,
      frogLife: frogLife ?? this.frogLife,
      showNavLabels: showNavLabels ?? this.showNavLabels,
      navTabs: navTabs != null ? sanitizeNavTabs(navTabs) : this.navTabs,
      schoolTiles: schoolTiles != null
          ? sanitizeSchoolTiles(schoolTiles)
          : this.schoolTiles,
      enabledMeshExtras: enabledMeshExtras ?? this.enabledMeshExtras,
      showProfileSyncPill: showProfileSyncPill ?? this.showProfileSyncPill,
      showProfileSchoolPassPill:
          showProfileSchoolPassPill ?? this.showProfileSchoolPassPill,
      hideSchoolPassWhenEmpty:
          hideSchoolPassWhenEmpty ?? this.hideSchoolPassWhenEmpty,
      showProfileRolePill: showProfileRolePill ?? this.showProfileRolePill,
      showProfileClassPill: showProfileClassPill ?? this.showProfileClassPill,
      showProfileSchoolName:
          showProfileSchoolName ?? this.showProfileSchoolName,
      showScheduleProfileHeader:
          showScheduleProfileHeader ?? this.showScheduleProfileHeader,
      showWebFallbackLink: showWebFallbackLink ?? this.showWebFallbackLink,
      showOlympiadTracker: showOlympiadTracker ?? this.showOlympiadTracker,
      showOlympiadLive: showOlympiadLive ?? this.showOlympiadLive,
      showOlympiadUpcoming: showOlympiadUpcoming ?? this.showOlympiadUpcoming,
      showOlympiadDocuments:
          showOlympiadDocuments ?? this.showOlympiadDocuments,
      hiddenBadges: hiddenBadges ?? this.hiddenBadges,
      showProfileHiddenTabs:
          showProfileHiddenTabs ?? this.showProfileHiddenTabs,
      homeworkFilterLayout: homeworkFilterLayout ?? this.homeworkFilterLayout,
      homeworkFilter: homeworkFilter ?? this.homeworkFilter,
      showBreaks: showBreaks ?? this.showBreaks,
      showLessonTimer: showLessonTimer ?? this.showLessonTimer,
      showLessonTopicOnCard:
          showLessonTopicOnCard ?? this.showLessonTopicOnCard,
      showHomeworkOnCard: showHomeworkOnCard ?? this.showHomeworkOnCard,
      showPinnedFilesOnCard:
          showPinnedFilesOnCard ?? this.showPinnedFilesOnCard,
      showMeshExtraEvents: showMeshExtraEvents ?? this.showMeshExtraEvents,
      showCustomEventsInSchedule:
          showCustomEventsInSchedule ?? this.showCustomEventsInSchedule,
      hiddenAfterSchoolKeys:
          hiddenAfterSchoolKeys ?? this.hiddenAfterSchoolKeys,
      showTeacher: showTeacher ?? this.showTeacher,
      teacherFormat: teacherFormat ?? this.teacherFormat,
      schoolStaffUrl: schoolStaffUrl ?? this.schoolStaffUrl,
      directHomeworkLinks: directHomeworkLinks ?? this.directHomeworkLinks,
      materialMode: materialMode ?? this.materialMode,
      showCdzButtons: showCdzButtons ?? this.showCdzButtons,
      showCdzResults: showCdzResults ?? this.showCdzResults,
      openCdzInApp: openCdzInApp ?? this.openCdzInApp,
      privateReminders: privateReminders ?? this.privateReminders,
      showLockScreenNotificationText: showLockScreenNotificationText ??
          this.showLockScreenNotificationText,
      keepWebViewCookies: keepWebViewCookies ?? this.keepWebViewCookies,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      olympiadScoreAlerts: olympiadScoreAlerts ?? this.olympiadScoreAlerts,
      olympiadScoreWatchKeys: olympiadScoreWatchKeys ?? this.olympiadScoreWatchKeys,
      defaultReminderMinutes:
          defaultReminderMinutes ?? this.defaultReminderMinutes,
      showWeightedGpa: showWeightedGpa ?? this.showWeightedGpa,
      showGoalProgress: showGoalProgress ?? this.showGoalProgress,
      virtualMarksEnabled: virtualMarksEnabled ?? this.virtualMarksEnabled,
      targetGpa: targetGpa ?? this.targetGpa,
      overallGoalGrade: (overallGoalGrade ?? this.overallGoalGrade)
          .clamp(SubjectGoal.minGrade, SubjectGoal.maxGrade),
      subjectGoals: subjectGoals == null
          ? this.subjectGoals
          : Map<String, SubjectGoal>.unmodifiable(subjectGoals),
      preferFinalMarkInSubjectCard:
          preferFinalMarkInSubjectCard ?? this.preferFinalMarkInSubjectCard,
      showGpaSubtextWhenFinalPosted:
          showGpaSubtextWhenFinalPosted ?? this.showGpaSubtextWhenFinalPosted,
      interactions: interactions ?? this.interactions,
      showOverallGpa: showOverallGpa ?? this.showOverallGpa,
      showSubjectAverages: showSubjectAverages ?? this.showSubjectAverages,
      showAttestationCounter:
          showAttestationCounter ?? this.showAttestationCounter,
      attestationDisplayMode:
          attestationDisplayMode ?? this.attestationDisplayMode,
      attestationAutoByWorkload:
          attestationAutoByWorkload ?? this.attestationAutoByWorkload,
      attestationDefaultMin:
          attestationDefaultMin ?? this.attestationDefaultMin,
      attestationBiweeklyMin:
          attestationBiweeklyMin ?? this.attestationBiweeklyMin,
      attestationOneHourMin:
          attestationOneHourMin ?? this.attestationOneHourMin,
      attestationTwoHoursMin:
          attestationTwoHoursMin ?? this.attestationTwoHoursMin,
      attestationThreePlusMin:
          attestationThreePlusMin ?? this.attestationThreePlusMin,
      subjectAttestationOverrides:
          subjectAttestationOverrides ?? this.subjectAttestationOverrides,
      offlineCacheEnabled: offlineCacheEnabled ?? this.offlineCacheEnabled,
      hideInRecents: hideInRecents ?? this.hideInRecents,
      allowScreenshotsWithPin:
          allowScreenshotsWithPin ?? this.allowScreenshotsWithPin,
      biometricUnlockEnabled:
          biometricUnlockEnabled ?? this.biometricUnlockEnabled,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
      updateChannel: updateChannel ?? this.updateChannel,
      food: food ?? this.food,
      filename: filename ?? this.filename,
    );
  }

  /// Resets visual/interface preferences while keeping security, cache, school URL, food & filename rules.
  AppSettings resetInterfaceDefaults() {
    return AppSettings(
      schoolStaffUrl: schoolStaffUrl,
      offlineCacheEnabled: offlineCacheEnabled,
      hideInRecents: hideInRecents,
      allowScreenshotsWithPin: allowScreenshotsWithPin,
      biometricUnlockEnabled: biometricUnlockEnabled,
      autoLockSeconds: autoLockSeconds,
      privateReminders: privateReminders,
      showLockScreenNotificationText: showLockScreenNotificationText,
      keepWebViewCookies: keepWebViewCookies,
      notificationsEnabled: notificationsEnabled,
      olympiadScoreAlerts: olympiadScoreAlerts,
      olympiadScoreWatchKeys: olympiadScoreWatchKeys,
      defaultReminderMinutes: defaultReminderMinutes,
      subjectAttestationOverrides: subjectAttestationOverrides,
      targetGpa: targetGpa,
      overallGoalGrade: overallGoalGrade,
      subjectGoals: subjectGoals,
      autoCheckUpdates: autoCheckUpdates,
      updateChannel: updateChannel,
      food: food,
      filename: filename,
    );
  }

  /// Resets only custom block colors & border styling to theme defaults.
  AppSettings resetBlockStyleDefaults() {
    return copyWith(
      clearCustomBlockColor: true,
      clearCustomBlockBorderColor: true,
      blockFrameRules: BlockFrameRule.defaults,
      blockBorderWidth: 1.5,
    );
  }

  Map<String, dynamic> toJson() => {
        'themePreset': themePreset.name,
        'customAccentColor': customAccentColor,
        'customBlockColor': customBlockColor,
        'customBlockBorderColor': customBlockBorderColor,
        'blockFrameRules': blockFrameRules.map((r) => r.toJson()).toList(),
        'blockBorderWidth': blockBorderWidth,
        'markFills': markFills,
        'outlineMarks': outlineMarks,
        'markOutlineColor': markOutlineColor,
        'colorizeMarks': colorizeMarks,
        'colorizeAverages': colorizeAverages,
        'showUnitWeight': showUnitWeight,
        'compactCards': compactCards,
        'fontScale': fontScale,
        'sectionSpacing': sectionSpacing,
        'cardRadius': cardRadius,
        'frogPresence': frogPresence.name,
        'frogLife': frogLife.toJson(),
        'showNavLabels': showNavLabels,
        'navTabs': navTabs.map((t) => t.name).toList(),
        'schoolTiles': schoolTiles.map((t) => t.name).toList(),
        'enabledMeshExtras': enabledMeshExtras,
        'showProfileSyncPill': showProfileSyncPill,
        'showProfileSchoolPassPill': showProfileSchoolPassPill,
        'hideSchoolPassWhenEmpty': hideSchoolPassWhenEmpty,
        'showProfileRolePill': showProfileRolePill,
        'showProfileClassPill': showProfileClassPill,
        'showProfileSchoolName': showProfileSchoolName,
        'showScheduleProfileHeader': showScheduleProfileHeader,
        'showWebFallbackLink': showWebFallbackLink,
        'showOlympiadTracker': showOlympiadTracker,
        'showOlympiadLive': showOlympiadLive,
        'showOlympiadUpcoming': showOlympiadUpcoming,
        'showOlympiadDocuments': showOlympiadDocuments,
        'showProfileHiddenTabs': showProfileHiddenTabs,
        'hiddenBadges': hiddenBadges.map((b) => b.name).toList(),
        'homeworkFilterLayout': homeworkFilterLayout.name,
        'homeworkFilter': homeworkFilter.name,
        'showBreaks': showBreaks,
        'showLessonTimer': showLessonTimer,
        'showLessonTopicOnCard': showLessonTopicOnCard,
        'showHomeworkOnCard': showHomeworkOnCard,
        'showPinnedFilesOnCard': showPinnedFilesOnCard,
        'showMeshExtraEvents': showMeshExtraEvents,
        'showCustomEventsInSchedule': showCustomEventsInSchedule,
        'hiddenAfterSchoolKeys': hiddenAfterSchoolKeys,
        'showTeacher': showTeacher,
        'teacherFormat': teacherFormat,
        'teacherFullFormat': teacherFormat == 'full',
        'schoolStaffUrl': schoolStaffUrl,
        'directHomeworkLinks': directHomeworkLinks,
        'materialMode': materialMode.name,
        'showCdzButtons': showCdzButtons,
        'showCdzResults': showCdzResults,
        'openCdzInApp': openCdzInApp,
        'privateReminders': privateReminders,
        'showLockScreenNotificationText': showLockScreenNotificationText,
        'keepWebViewCookies': keepWebViewCookies,
        'notificationsEnabled': notificationsEnabled,
        'olympiadScoreAlerts': olympiadScoreAlerts,
        'olympiadScoreWatchKeys': olympiadScoreWatchKeys,
        'defaultReminderMinutes': defaultReminderMinutes,
        'showWeightedGpa': showWeightedGpa,
        'showGoalProgress': showGoalProgress,
        'virtualMarksEnabled': virtualMarksEnabled,
        'targetGpa': targetGpa,
        'overallGoalGrade': overallGoalGrade,
        'subjectGoals': {
          for (final entry in subjectGoals.entries)
            entry.key: entry.value.toJson(),
        },
        'preferFinalMarkInSubjectCard': preferFinalMarkInSubjectCard,
        'showGpaSubtextWhenFinalPosted': showGpaSubtextWhenFinalPosted,
        'interactions':interactions.toJson(),
        'showOverallGpa': showOverallGpa,
        'showSubjectAverages': showSubjectAverages,
        'showAttestationCounter': showAttestationCounter,
        'attestationDisplayMode': attestationDisplayMode,
        'attestationAutoByWorkload': attestationAutoByWorkload,
        'attestationDefaultMin': attestationDefaultMin,
        'attestationBiweeklyMin': attestationBiweeklyMin,
        'attestationOneHourMin': attestationOneHourMin,
        'attestationTwoHoursMin': attestationTwoHoursMin,
        'attestationThreePlusMin': attestationThreePlusMin,
        'subjectAttestationOverrides': subjectAttestationOverrides,
        'offlineCacheEnabled': offlineCacheEnabled,
        'hideInRecents': hideInRecents,
        'allowScreenshotsWithPin': allowScreenshotsWithPin,
        'biometricUnlockEnabled': biometricUnlockEnabled,
        'autoLockSeconds': autoLockSeconds,
        'autoCheckUpdates': autoCheckUpdates,
        'updateChannel': updateChannel,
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
      if (parsed.isNaN || parsed.isInfinite) return fallback;
      return parsed.clamp(min, max);
    }

    int readInt(dynamic v, int fallback, int min, int max) {
      final parsed =
          v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? fallback;
      return parsed.clamp(min, max);
    }

    int? readOpaqueColor(dynamic v, {bool allowZeroSentinel = false}) {
      if (v is! num) return null;
      final raw = v.toInt() & 0xFFFFFFFF;
      if (allowZeroSentinel && raw == borderlessSentinel) {
        return borderlessSentinel;
      }
      // Enforce full alpha so imported files cannot make cards invisible.
      return 0xFF000000 | (raw & 0x00FFFFFF);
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

    List<NavTabId> parsedNav = defaultNavTabs;
    if (json['navTabs'] is List) {
      final mapped = <NavTabId>[];
      for (final raw in (json['navTabs'] as List)) {
        final name = raw.toString();
        for (final candidate in NavTabId.values) {
          if (candidate.name == name) {
            mapped.add(candidate);
            break;
          }
        }
      }
      if (mapped.isNotEmpty) {
        parsedNav = sanitizeNavTabs(mapped);
      }
    }

    List<SchoolTileId> parsedSchoolTiles = defaultSchoolTiles;
    if (json['schoolTiles'] is List) {
      final mapped = <SchoolTileId>[];
      for (final raw in (json['schoolTiles'] as List)) {
        final name = raw.toString();
        for (final candidate in SchoolTileId.values) {
          if (candidate.name == name) {
            mapped.add(candidate);
            break;
          }
        }
      }
      final isLegacyDefault = mapped.length == legacyDefaultSchoolTiles.length &&
          List.generate(
            mapped.length,
            (i) => mapped[i] == legacyDefaultSchoolTiles[i],
          ).every((same) => same);
      parsedSchoolTiles = isLegacyDefault
          ? defaultSchoolTiles
          : sanitizeSchoolTiles(mapped);
    }

    final parsedExtras = <String>[];
    if (json['enabledMeshExtras'] is List) {
      for (final raw in (json['enabledMeshExtras'] as List)) {
        final s = raw.toString().trim();
        if (MeshExtraShortcut.validIds.contains(s) &&
            !parsedExtras.contains(s)) {
          parsedExtras.add(s);
        }
      }
    }

    // Before explicit placements, the final-marks banner defaulted to true.
    // Keep a legacy Marks-only link, but never infer a second location from that default.
    if (json['showFinalMarksBanner'] == true && !parsedSchoolTiles.contains(SchoolTileId.finalMarks)) {
      const legacy = MeshExtraShortcut(SchoolTileId.finalMarks, NavTabId.marks);
      if (!parsedExtras.contains(legacy.id)) parsedExtras.add(legacy.id);
    }

    final hiddenKeys = (json['hiddenAfterSchoolKeys'] as List? ?? const [])
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty && s.length <= 160)
        .take(500)
        .toSet()
        .toList();

    final rawOverrides = json['subjectAttestationOverrides'];
    final parsedOverrides = <String, int>{};
    if (rawOverrides is Map) {
      for (final entry in rawOverrides.entries) {
        final key = PinnedMaterial.normalizeSubjectKey(entry.key.toString());
        if (key.isEmpty || key.length > 120) continue;
        final val = entry.value is num
            ? (entry.value as num).toInt()
            : int.tryParse('${entry.value ?? ''}');
        if (val != null) {
          parsedOverrides[key] = val.clamp(1, 10);
        }
      }
    }

    final rawAttMode = json['attestationDisplayMode']?.toString() ?? 'deficit';
    final cleanAttMode = (rawAttMode == 'min_only' ||
            rawAttMode == 'always' ||
            rawAttMode == 'deficit')
        ? rawAttMode
        : 'deficit';

    final parsedTargetGpa = readDouble(json['targetGpa'], 4.50, 2.5, 5.0);
    final defaultOverallGrade = SubjectGoal.gradeForThreshold(parsedTargetGpa);
    final rawOverallGrade = json['overallGoalGrade'];
    final parsedOverallGrade = (rawOverallGrade is num || rawOverallGrade is String)
        ? readInt(rawOverallGrade, defaultOverallGrade, 3, 5)
        : defaultOverallGrade;

    final parsedSubjectGoals = <String, SubjectGoal>{};
    final rawSubjectGoals = json['subjectGoals'];
    if (rawSubjectGoals is Map) {
      for (final entry in rawSubjectGoals.entries) {
        final key = PinnedMaterial.normalizeSubjectKey(entry.key.toString());
        if (key.isEmpty || key.length > 120) continue;
        if (entry.value is! Map) continue;
        parsedSubjectGoals[key] = SubjectGoal.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }

    final rawChannel = json['updateChannel']?.toString() ?? 'stable';
    final cleanChannel = rawChannel == 'beta' ? 'beta' : 'stable';

    final rawStaffUrl = json['schoolStaffUrl']?.toString().trim() ?? '';
    final cleanStaffUrl = rawStaffUrl.isEmpty
        ? ''
        : OlympiadParsing.sanitizeHttpUrl(rawStaffUrl);

    return AppSettings(
      themePreset: preset,
      customAccentColor: readOpaqueColor(json['customAccentColor']),
      customBlockColor: readOpaqueColor(json['customBlockColor']),
      customBlockBorderColor: readOpaqueColor(
        json['customBlockBorderColor'],
        allowZeroSentinel: true,
      ),
      blockFrameRules: BlockFrameRule.fromSettings(json),
      blockBorderWidth: readDouble(json['blockBorderWidth'], 1.5, 0.8, 3.0),
      markFills: {
        if (json['markFills'] is Map)
          for (final grade in ['1', '2', '3', '4', '5'])
            if (readOpaqueColor(json['markFills'][grade]) case final int color)
              grade: color,
      },
      outlineMarks: readBool('outlineMarks', false),
      markOutlineColor: readOpaqueColor(json['markOutlineColor']),
      colorizeMarks: readBool('colorizeMarks', true),
      colorizeAverages: readBool('colorizeAverages', true),
      showUnitWeight: readBool('showUnitWeight', false),
      compactCards: readBool('compactCards', false),
      fontScale: readDouble(json['fontScale'], 1.0, 0.85, 1.20),
      sectionSpacing: readDouble(json['sectionSpacing'], 16.0, 6.0, 28.0),
      cardRadius: readDouble(json['cardRadius'], 18.0, 8.0, 28.0),
      frogPresence: FrogPresence.decode(json['frogPresence']),
      frogLife: FrogLifeOptions.decode(json['frogLife']),
      showNavLabels: readBool('showNavLabels', true),
      navTabs: parsedNav,
      schoolTiles: parsedSchoolTiles,
      enabledMeshExtras: List.unmodifiable(parsedExtras),
      showProfileSyncPill: readBool('showProfileSyncPill', true),
      showProfileSchoolPassPill: readBool('showProfileSchoolPassPill', true),
      hideSchoolPassWhenEmpty: readBool('hideSchoolPassWhenEmpty', false),
      showProfileRolePill: readBool('showProfileRolePill', true),
      showProfileClassPill: readBool('showProfileClassPill', true),
      showProfileSchoolName: readBool('showProfileSchoolName', true),
      showScheduleProfileHeader: readBool('showScheduleProfileHeader', true),
      showWebFallbackLink: readBool('showWebFallbackLink', true),
      showOlympiadTracker: readBool('showOlympiadTracker', true),
      showOlympiadLive: readBool('showOlympiadLive', true),
      showOlympiadUpcoming: readBool('showOlympiadUpcoming', true),
      showOlympiadDocuments: readBool('showOlympiadDocuments', true),
      showProfileHiddenTabs: readBool('showProfileHiddenTabs', true),
      hiddenBadges: [
        if (json['hiddenBadges'] is List)
          for (final b in DiaryBadge.values)
            if ((json['hiddenBadges'] as List).contains(b.name)) b
      ],
      homeworkFilterLayout: HomeworkFilterLayout.values
              .where((e) => e.name == json['homeworkFilterLayout'])
              .firstOrNull ??
          (readBool('showHomeworkPresets', true)
              ? HomeworkFilterLayout.panel
              : HomeworkFilterLayout.hidden),
      homeworkFilter: HomeworkFilter.values
              .where((e) =>
                  e.name ==
                  (json['homeworkFilter'] ??
                      (json['showHomeworkPresets'] == false
                          ? json['homeworkStatus']
                          : null)))
              .firstOrNull ??
          HomeworkFilter.upcoming,
      showBreaks: readBool('showBreaks', true),
      showLessonTimer: readBool('showLessonTimer', true),
      showLessonTopicOnCard: readBool('showLessonTopicOnCard', false),
      showHomeworkOnCard: readBool('showHomeworkOnCard', true),
      showPinnedFilesOnCard: readBool('showPinnedFilesOnCard', true),
      showMeshExtraEvents: readBool('showMeshExtraEvents', true),
      showCustomEventsInSchedule: readBool('showCustomEventsInSchedule', true),
      hiddenAfterSchoolKeys: hiddenKeys,
      showTeacher: readBool('showTeacher', true),
      teacherFormat: resolvedTeacherFormat,
      schoolStaffUrl: cleanStaffUrl,
      directHomeworkLinks: readBool('directHomeworkLinks', true),
      materialMode: LessonMaterialMode.values.firstWhere(
        (mode) => mode.name == json['materialMode'],
        orElse: () => LessonMaterialMode.original,
      ),
      showCdzButtons: readBool('showCdzButtons', true),
      showCdzResults: readBool('showCdzResults', true),
      openCdzInApp: readBool('openCdzInApp', true),
      privateReminders: readBool('privateReminders',true),
      showLockScreenNotificationText:
          readBool('showLockScreenNotificationText', false),
      keepWebViewCookies: readBool('keepWebViewCookies', false),
      notificationsEnabled: readBool('notificationsEnabled', true),
      olympiadScoreWatchKeys: json['olympiadScoreWatchKeys'] is List
          ? (json['olympiadScoreWatchKeys'] as List).whereType<String>().toList()
          : const [],
      olympiadScoreAlerts: const [0,1,2,3].contains(json['olympiadScoreAlerts']) ? (json['olympiadScoreAlerts'] as num).toInt() : 0,
      defaultReminderMinutes:
          readInt(json['defaultReminderMinutes'], 15, 0, 1440),
      showWeightedGpa: readBool('showWeightedGpa', true),
      showGoalProgress: readBool('showGoalProgress', true),
      virtualMarksEnabled: readBool('virtualMarksEnabled', true),
      targetGpa: parsedTargetGpa,
      overallGoalGrade: parsedOverallGrade,
      subjectGoals: Map<String, SubjectGoal>.unmodifiable(parsedSubjectGoals),
      preferFinalMarkInSubjectCard:
          readBool('preferFinalMarkInSubjectCard', true),
      showGpaSubtextWhenFinalPosted:
          readBool('showGpaSubtextWhenFinalPosted', false),
      interactions: InteractionStyle.fromJson(json['interactions']),
      showOverallGpa: readBool('showOverallGpa', false),
      showSubjectAverages: readBool('showSubjectAverages', false),
      showAttestationCounter: readBool('showAttestationCounter', true),
      attestationDisplayMode: cleanAttMode,
      attestationAutoByWorkload: readBool('attestationAutoByWorkload', true),
      attestationDefaultMin: readInt(json['attestationDefaultMin'], 3, 1, 10),
      attestationBiweeklyMin: readInt(json['attestationBiweeklyMin'], 2, 1, 10),
      attestationOneHourMin: readInt(json['attestationOneHourMin'], 3, 1, 10),
      attestationTwoHoursMin: readInt(json['attestationTwoHoursMin'], 4, 1, 10),
      attestationThreePlusMin:
          readInt(json['attestationThreePlusMin'], 5, 1, 10),
      subjectAttestationOverrides: Map.unmodifiable(parsedOverrides),
      offlineCacheEnabled: readBool('offlineCacheEnabled', true),
      hideInRecents: readBool('hideInRecents', false),
      allowScreenshotsWithPin: readBool('allowScreenshotsWithPin', false),
      biometricUnlockEnabled: readBool('biometricUnlockEnabled', false),
      autoLockSeconds: readInt(json['autoLockSeconds'], 0, 0, 3600),
      autoCheckUpdates: readBool('autoCheckUpdates', true),
      updateChannel: cleanChannel,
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

/// Safe, self-contained JSON export/import bundle for MEShUp settings.
/// Never carries authentication tokens, cookies, PIN verifiers, or student IDs.
class SettingsBackupBundle {
  static const String magicFormat = 'meshup.backup';
  static const int currentSchemaVersion = 1;
  static const int maxJsonLength = 2 * 1024 * 1024;

  final int schemaVersion;
  final String appVersion;
  final String exportedAt;
  final AppSettings settings;
  final List<CustomEvent>? customEvents;
  final List<TrackedOlympiad>? trackedOlympiads;
  final List<PinnedMaterial>? pinnedMaterials;

  const SettingsBackupBundle({
    this.schemaVersion = currentSchemaVersion,
    required this.appVersion,
    required this.exportedAt,
    required this.settings,
    this.customEvents,
    this.trackedOlympiads,
    this.pinnedMaterials,
  });

  String toPrettyJson() {
    final payload = <String, dynamic>{
      'app': 'MEShUp',
      'format': magicFormat,
      'schemaVersion': schemaVersion,
      'appVersion': appVersion,
      'exportedAt': exportedAt,
      'settings': settings.toJson()..remove('olympiadScoreWatchKeys'),
      if (customEvents != null)
        'customEvents': customEvents!.map((e) => e.toJson()).toList(),
      if (trackedOlympiads != null)
        'trackedOlympiads': trackedOlympiads!.map((e) => e.toJson()).toList(),
      if (pinnedMaterials != null)
        'pinnedMaterials': pinnedMaterials!
            .map((m) => m.toJson(includeLocalUri: false))
            .toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Parses & validates a user-supplied backup JSON file.
  /// Throws [FormatException] with a clear Russian message on invalid input.
  static SettingsBackupBundle parse(String rawText) {
    final trimmed = rawText.replaceFirst('\uFEFF', '').trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Файл пуст.');
    }
    if (trimmed.length > maxJsonLength) {
      throw const FormatException('Файл слишком большой (максимум 2 МБ).');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      throw const FormatException('Файл не является корректным JSON.');
    }
    if (decoded is! Map) {
      throw const FormatException('Неверная структура файла настроек.');
    }
    final root = Map<String, dynamic>.from(decoded);

    if (root.containsKey('format') && root['format'] != magicFormat) {
      throw const FormatException(
        'Неподдерживаемый формат файла резервной копии.',
      );
    }

    final isWrapped =
        root['format'] == magicFormat || root['settings'] is Map;
    final isBareSettings =
        root.containsKey('themePreset') || root.containsKey('navTabs');
    if (!isWrapped && !isBareSettings) {
      throw const FormatException(
        'Этот JSON-файл не похож на резервную копию настроек МЭШап.',
      );
    }

    final settingsMap = root['settings'] is Map
        ? Map<String, dynamic>.from(root['settings'] as Map)
        : root;
    final parsedSettings = AppSettings.fromJson(Map.of(settingsMap)..remove('olympiadScoreWatchKeys'));

    List<CustomEvent>? events;
    if (root['customEvents'] is List) {
      events = (root['customEvents'] as List)
          .whereType<Map>()
          .take(300)
          .map((m) => CustomEvent.fromJson(Map<String, dynamic>.from(m)))
          .where((e) => e.title.trim().isNotEmpty)
          .toList();
    }

    List<TrackedOlympiad>? tracked;
    if (root['trackedOlympiads'] is List) {
      tracked = (root['trackedOlympiads'] as List)
          .whereType<Map>()
          .take(300)
          .map((m) => TrackedOlympiad.fromJson(Map<String, dynamic>.from(m)))
          .where((e) => e.title.trim().isNotEmpty)
          .toList();
    }

    List<PinnedMaterial>? pinned;
    if (root['pinnedMaterials'] is List) {
      pinned = (root['pinnedMaterials'] as List)
          .whereType<Map>()
          .take(500)
          .map(
            (m) => PinnedMaterial.fromJson(
              Map<String, dynamic>.from(m),
              allowLocalUri: false,
            ),
          )
          .where((m) => m.subjectKey.isNotEmpty && m.title.isNotEmpty)
          .toList();
    }

    return SettingsBackupBundle(
      schemaVersion:
          (root['schemaVersion'] as num?)?.toInt() ?? currentSchemaVersion,
      appVersion: (root['appVersion'] ?? '').toString().trim(),
      exportedAt: (root['exportedAt'] ?? '').toString().trim(),
      settings: parsedSettings,
      customEvents: events,
      trackedOlympiads: tracked,
      pinnedMaterials: pinned,
    );
  }
}

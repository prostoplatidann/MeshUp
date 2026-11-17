import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_settings.dart';
import '../models/auth_session.dart';
import '../models/mesh_models.dart';

class CachedDiarySnapshot {
  final StudentProfile? profile;
  final Map<String, List<LessonItem>> lessonsByDate;
  final List<HomeworkItem> homeworks;
  final List<SubjectMarksSummary> subjects;
  final Map<String, List<MealComplex>> mealsByDate;
  final MealBalance? mealBalance;

  const CachedDiarySnapshot({
    this.profile,
    this.lessonsByDate = const {},
    this.homeworks = const [],
    this.subjects = const [],
    this.mealsByDate = const {},
    this.mealBalance,
  });
}

class SettingsService {
  static const String _settingsKey = 'meshup.settings.v1';
  static const String _sessionKey = 'meshup.session.v1';
  static const String _cacheKey = 'meshup.cache.v1';

  Future<AppSettings> loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_settingsKey);
      if (raw == null || raw.isEmpty) return const AppSettings();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
    } catch (_) {}
    return const AppSettings();
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<AuthSession?> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sessionKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final session = AuthSession.fromJson(decoded);
        return session.isAuthenticated ? session : null;
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveSession(AuthSession? session) async {
    final prefs = await SharedPreferences.getInstance();
    if (session == null || !session.isAuthenticated) {
      await prefs.remove(_sessionKey);
    } else {
      await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
    }
  }

  Future<CachedDiarySnapshot> loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return const CachedDiarySnapshot();
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return const CachedDiarySnapshot();

      final profile = map['profile'] is Map<String, dynamic>
          ? StudentProfile.fromJson(map['profile'] as Map<String, dynamic>)
          : null;

      final lessonsByDate = <String, List<LessonItem>>{};
      if (map['lessonsByDate'] is Map) {
        (map['lessonsByDate'] as Map).forEach((k, v) {
          if (v is List) {
            lessonsByDate[k.toString()] = v
                .whereType<Map>()
                .map((e) => LessonItem.fromJson(Map<String, dynamic>.from(e)))
                .toList();
          }
        });
      }

      final homeworks = (map['homeworks'] as List? ?? [])
          .whereType<Map>()
          .map((e) => HomeworkItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      final subjects = (map['subjects'] as List? ?? [])
          .whereType<Map>()
          .map((e) => SubjectMarksSummary.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      final mealsByDate = <String, List<MealComplex>>{};
      if (map['mealsByDate'] is Map) {
        (map['mealsByDate'] as Map).forEach((k, v) {
          if (v is List) {
            mealsByDate[k.toString()] = v
                .whereType<Map>()
                .map((e) => MealComplex.fromJson(Map<String, dynamic>.from(e)))
                .toList();
          }
        });
      }

      final mealBalance = map['mealBalance'] is Map<String, dynamic>
          ? MealBalance.fromJson(map['mealBalance'] as Map<String, dynamic>)
          : null;

      return CachedDiarySnapshot(
        profile: profile,
        lessonsByDate: lessonsByDate,
        homeworks: homeworks,
        subjects: subjects,
        mealsByDate: mealsByDate,
        mealBalance: mealBalance,
      );
    } catch (_) {
      return const CachedDiarySnapshot();
    }
  }

  Future<void> saveCache(CachedDiarySnapshot snapshot) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        'profile': snapshot.profile?.toJson(),
        'lessonsByDate': snapshot.lessonsByDate.map(
          (k, v) => MapEntry(k, v.map((l) => l.toJson()).toList()),
        ),
        'homeworks': snapshot.homeworks.map((h) => h.toJson()).toList(),
        'subjects': snapshot.subjects.map((s) => s.toJson()).toList(),
        'mealsByDate': snapshot.mealsByDate.map(
          (k, v) => MapEntry(k, v.map((m) => m.toJson()).toList()),
        ),
        'mealBalance': snapshot.mealBalance?.toJson(),
      };
      await prefs.setString(_cacheKey, jsonEncode(payload));
    } catch (_) {}
  }

  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cacheKey);
  }
}

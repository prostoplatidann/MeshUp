import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_settings.dart';
import '../models/auth_session.dart';
import '../models/custom_event.dart';
import '../models/mesh_models.dart';
import '../models/native_section.dart';
import '../models/olympiad_models.dart';
import '../models/pinned_material.dart';
import 'native_bridge.dart';
import 'account_privacy.dart';
import '../../features/local_reader/reader_store.dart';

class CachedDiarySnapshot {
  final StudentProfile? profile;
  final Map<String, List<LessonItem>> lessonsByDate;
  final List<HomeworkItem> homeworks;
  final List<SubjectMarksSummary> subjects;
  final Map<String, List<MealComplex>> mealsByDate;
  final MealBalance? mealBalance;
  final OlympiadsSnapshot olympiads;
  final Map<String, SectionSnapshot> nativeFeeds;
  final List<SchoolVisit> visits;
  final String visitsAsOf;
  final int updatedAtMs;
  final int sizeBytes;

  const CachedDiarySnapshot({
    this.profile,
    this.lessonsByDate = const {},
    this.homeworks = const [],
    this.subjects = const [],
    this.mealsByDate = const {},
    this.mealBalance,
    this.olympiads = const OlympiadsSnapshot(),
    this.nativeFeeds = const {},
    this.visits = const [],
    this.visitsAsOf = '',
    this.updatedAtMs = 0,
    this.sizeBytes = 0,
  });

  /// Cache belongs to a profile AND its selected student. Older snapshots with
  /// missing identity are reloaded rather than shown to the next account.
  bool matchesSession(AuthSession s) {
    final p = profile;
    if (p == null ||
        s.isDemo ||
        s.profileId <= 0 ||
        p.profileId != s.profileId ||
        s.studentId <= 0 ||
        p.effectiveStudentId != s.studentId) return false;
    return s.personGuid.isNotEmpty && p.effectiveGuid == s.personGuid;
  }

  DateTime? get updatedAt =>
      updatedAtMs > 0 ? DateTime.fromMillisecondsSinceEpoch(updatedAtMs) : null;

  int get cachedDaysCount =>
      lessonsByDate.values.where((list) => list.isNotEmpty).length;

  int get cachedLessonsCount =>
      lessonsByDate.values.fold<int>(0, (sum, list) => sum + list.length);

  int get cachedMealDaysCount =>
      mealsByDate.values.where((list) => list.isNotEmpty).length;

  bool get hasData =>
      profile != null ||
      cachedLessonsCount > 0 ||
      homeworks.isNotEmpty ||
      subjects.isNotEmpty ||
      cachedMealDaysCount > 0 ||
      mealBalance != null ||
      olympiads.hasAnyData;
}

class SettingsService {
  static const String _settingsKey = 'meshup.settings.v1';
  static const String _legacyPlaintextSessionKey = 'meshup.session.v1';
  static const String _cacheKeyV2 = 'meshup.cache.v2';
  static const String _legacyCacheKeyV1 = 'meshup.cache.v1';
  static const String _customEventsKey = 'meshup.custom_events.v1';
  static const String _trackedOlympiadsKey = 'meshup.tracked_olympiads.v1';
  static const String _pinnedMaterialsKey = 'meshup.pinned_materials.v1';
  static const int _maxCachedDays = 60;

  bool _sessionEncryptedInKeystore = true;
  bool get isSessionStoredInKeystore => _sessionEncryptedInKeystore;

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

  Future<void> saveSettings(AppSettings settings) => _ordered(() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_settingsKey, jsonEncode(settings.toJson()))) {
      throw StateError('Не удалось сохранить настройки');
    }
  });

  // Local per-student layout, deliberately outside the exported settings.
  static const _orderKey = 'meshup.schedule_order.v1';
  Future<Map<String, List<String>>> loadDayOrders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = jsonDecode(prefs.getString(_orderKey) ?? '{}') as Map;
      return {
        for (final e in data.entries.take(120))
          if (e.key is String && e.value is List)
            e.key as String:
                (e.value as List).whereType<String>().take(300).toList()
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> saveDayOrders(Map<String, List<String>> orders) => _ordered(() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_orderKey, jsonEncode(orders));
  });

  /// Loads [AuthSession] using a key from Android Keystore (AES-256-GCM).
  /// Automatically migrates & permanently erases any legacy v1.0 plaintext session.
  Future<AuthSession?> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if(prefs.getBool('meshup.cookies.hostScoped.v1')!=true){
        // Drop host cookies installed by older app versions before syncing a
        // session into any embedded page. The system browser is independent.
        await NativeBridge.clearAndroidCookies();
        await prefs.setBool('meshup.cookies.hostScoped.v1',true);
      }
      final secureRaw = await NativeBridge.loadSecureSession();
      if (secureRaw != null && secureRaw.isNotEmpty) {
        // Always scrub any legacy plaintext session remnant
        if (prefs.containsKey(_legacyPlaintextSessionKey)) {
          await prefs.remove(_legacyPlaintextSessionKey);
        }
        final decoded = jsonDecode(secureRaw);
        if (decoded is Map<String, dynamic>) {
          var session = AuthSession.fromJson(decoded);
          if(decoded['diaryCookiesOnly']!=true){
            session=session.copyWith(cookieHeader:'');
            if(!await NativeBridge.saveSecureSession(_encodeSession(session)))return null;
          }
          _sessionEncryptedInKeystore = true;
          return session.isAuthenticated ? session : null;
        }
      }

      // One-time migration from legacy plaintext SharedPreferences -> Android Keystore
      final legacyRaw = prefs.getString(_legacyPlaintextSessionKey);
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        final decoded = jsonDecode(legacyRaw);
        if (decoded is Map<String, dynamic>) {
          final session = AuthSession.fromJson(decoded).copyWith(cookieHeader:'');
          if (session.isAuthenticated) {
            final migrated =
                await NativeBridge.saveSecureSession(_encodeSession(session));
            if (migrated) {
              await prefs.remove(_legacyPlaintextSessionKey);
              _sessionEncryptedInKeystore = true;
            } else {
              // Only remove plaintext after successful migration; never retain real token in plaintext on Android
              await prefs.remove(_legacyPlaintextSessionKey);
              _sessionEncryptedInKeystore = false;
              return null;
            }
            return session;
          }
        }
        await prefs.remove(_legacyPlaintextSessionKey);
      }
    } catch (_) {}
    return null;
  }

  String _encodeSession(AuthSession session)=>jsonEncode({...session.toJson(),'diaryCookiesOnly':true});

  /// Saves [AuthSession] exclusively in Android Keystore AES-256-GCM vault
  /// (never writes real auth tokens into unencrypted SharedPreferences).
  Future<void> saveSession(AuthSession? session) => _ordered(() async {
    final prefs = await SharedPreferences.getInstance();
    // Guarantee legacy plaintext slot is always empty
    if (prefs.containsKey(_legacyPlaintextSessionKey)) {
      await prefs.remove(_legacyPlaintextSessionKey);
    }

    if (session == null || !session.isAuthenticated || session.isDemo) {
      await NativeBridge.deleteSecureSession();
      return;
    }

    final encoded = _encodeSession(session);
    final saved = await NativeBridge.saveSecureSession(encoded);
    _sessionEncryptedInKeystore = saved;
  });

  /// Queue writes, migration and erasure in invocation order even when a
  /// refresh wasn't awaited before logout. Never fall back to plaintext.
  Future<void> _vaultQueue = Future.value();
  Future<T> _ordered<T>(Future<T> Function() operation) {
    final next = _vaultQueue.then((_) => operation());
    _vaultQueue = next.then<void>((_) {},onError: (Object _, StackTrace __) {});
    return next;
  }
  static const _pendingErase = 'meshup.accountErase.pending.v1';

  Future<bool> accountErasePending() async =>
      (await SharedPreferences.getInstance()).getBool(_pendingErase) == true;

  /// Idempotent across process death. Record the intent *before* removing
  /// anything, and remove the PIN only after the account vault, offline copy
  /// and embedded browser session have acknowledged deletion.
  Future<void> eraseLocalAccount() {
    AccountPrivacy.invalidate();
    return _ordered(() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_pendingErase, true)) {
      throw StateError('Не удалось начать безопасный выход');
    }
    if (prefs.containsKey(_legacyPlaintextSessionKey) &&
        !await prefs.remove(_legacyPlaintextSessionKey)) {
      throw StateError('Не удалось удалить старую сессию');
    }
    await NativeBridge.deleteSecureSession();
    await NativeBridge.eraseAccountNotifications();
    for (final key in [
      _customEventsKey,
      _trackedOlympiadsKey,
      _pinnedMaterialsKey,
      _orderKey,
      ...prefs.getKeys().where(AccountPrivacy.ownsPreference),
    ]) {
      if (prefs.containsKey(key) && !await prefs.remove(key)) {
        throw StateError('Не удалось удалить локальные данные профиля');
      }
    }
    if (prefs.containsKey(_settingsKey)) {
      final clean = (await loadSettings()).withoutAccountData();
      if (!await prefs.setString(_settingsKey, jsonEncode(clean.toJson()))) {
        throw StateError('Не удалось очистить настройки профиля');
      }
    }
    await NativeBridge.clearPrivatePins();
    await ReaderStore.eraseAccount();
    await _removeLegacyCache();
    await NativeBridge.clearDiaryCache();
    await NativeBridge.clearAndroidCookies();
    await NativeBridge.clearAppPin();
    if (!await prefs.remove(_pendingErase)) {
      throw StateError('Не удалось подтвердить выход');
    }
  });
  }

  Future<void> _removeLegacyCache() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in [_cacheKeyV2, _legacyCacheKeyV1]) {
      if (prefs.containsKey(k) && !await prefs.remove(k)) throw StateError('Не удалось очистить старый кэш');
    }
  }
  Future<CachedDiarySnapshot> loadCache() => _ordered(() async {
    try {
      await _removeLegacyCache(); // Disposable snapshot; repopulate from verified session.
      final raw = await NativeBridge.loadDiaryCache();
      if (raw == null || raw.isEmpty) return const CachedDiarySnapshot();
      final byteLen = utf8.encode(raw).length;
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return const CachedDiarySnapshot();

      final updated = (map['savedAtMs'] as num?)?.toInt() ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - updated;
      if (age < 0 || age > const Duration(days:30).inMilliseconds || byteLen > 8 * 1024 * 1024) {
        await NativeBridge.clearDiaryCache();
        return const CachedDiarySnapshot();
      }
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

      final homeworks = (map['homeworks'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => HomeworkItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      final subjects = (map['subjects'] as List? ?? const [])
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

      final olympiads = map['olympiads'] is Map
          ? OlympiadsSnapshot.fromJson(
              Map<String, dynamic>.from(map['olympiads'] as Map),
            )
          : const OlympiadsSnapshot();

      final updatedAtMs = (map['updatedAtMs'] as num?)?.toInt() ?? 0;

      return CachedDiarySnapshot(
        profile: profile,
        lessonsByDate: lessonsByDate,
        homeworks: homeworks,
        subjects: subjects,
        mealsByDate: mealsByDate,
        mealBalance: mealBalance,
        olympiads: olympiads,
        nativeFeeds: {
          if (map['nativeFeeds'] is Map)
            for (final e in (map['nativeFeeds'] as Map).entries)
              if (e.value is Map)
                e.key.toString(): SectionSnapshot.fromJson(e.value)
        },
        visits: SchoolVisit.parse(map['visits'] ?? []),
        visitsAsOf: nativeDate(map['visitsAsOf']),
        updatedAtMs: updatedAtMs,
        sizeBytes: byteLen,
      );
    } catch (_) {
      return const CachedDiarySnapshot();
    }
  });

  /// Saves offline diary snapshot and returns stored size in bytes.
  Future<int> saveCache(CachedDiarySnapshot snapshot) => _ordered(() async {
    try {
      await _removeLegacyCache();
      final prunedLessons = _pruneDateMap(snapshot.lessonsByDate);
      final prunedMeals = _pruneDateMap(snapshot.mealsByDate);

      final payload = {
        'version': 3,
        'savedAtMs': DateTime.now().millisecondsSinceEpoch,
        'nativeFeeds':
            snapshot.nativeFeeds.map((k, v) => MapEntry(k, v.toJson())),
        'visits': snapshot.visits.map((v) => v.toJson()).toList(),
        'visitsAsOf': snapshot.visitsAsOf,
        'updatedAtMs': snapshot.updatedAtMs,
        'profile': snapshot.profile?.toJson(),
        'lessonsByDate': prunedLessons.map(
          (k, v) => MapEntry(k, v.map((l) => l.toJson()).toList()),
        ),
        'homeworks': snapshot.homeworks.map((h) => h.toJson()).toList(),
        'subjects': snapshot.subjects.map((s) => s.toJson()).toList(),
        'mealsByDate': prunedMeals.map(
          (k, v) => MapEntry(k, v.map((m) => m.toJson()).toList()),
        ),
        'mealBalance': snapshot.mealBalance?.toJson(),
        if (snapshot.olympiads.hasAnyData || snapshot.olympiads.syncedAtMs > 0)
          'olympiads': snapshot.olympiads.toJson(),
      };
      final encoded = jsonEncode(payload);
      final bytes = utf8.encode(encoded).length;
      if (bytes > 8 * 1024 * 1024 || !await NativeBridge.saveDiaryCache(encoded)) return 0;
      return bytes;
    } catch (_) {
      return 0;
    }
  });

  Map<String, List<T>> _pruneDateMap<T>(Map<String, List<T>> source) {
    final nonEmpty = <String, List<T>>{};
    source.forEach((k, v) {
      if (v.isNotEmpty) nonEmpty[k] = v;
    });
    if (nonEmpty.length <= _maxCachedDays) return nonEmpty;

    final sortedKeys = nonEmpty.keys.toList()..sort();
    final keepKeys = sortedKeys.sublist(sortedKeys.length - _maxCachedDays);
    return {for (final k in keepKeys) k: nonEmpty[k]!};
  }

  Future<void> clearCache() => _ordered(() async {
    await _removeLegacyCache();
    await NativeBridge.clearDiaryCache();
  });

  Future<List<CustomEvent>> loadCustomEvents() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_customEventsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => CustomEvent.fromJson(Map<String, dynamic>.from(m)))
          .where((e) => e.id.isNotEmpty && e.title.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveCustomEvents(List<CustomEvent> events) => _ordered(() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(events.map((e) => e.toJson()).toList());
    await prefs.setString(_customEventsKey, encoded);
  });

  Future<List<TrackedOlympiad>> loadTrackedOlympiads() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_trackedOlympiadsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => TrackedOlympiad.fromJson(Map<String, dynamic>.from(m)))
          .where(
            (e) =>
                e.id.isNotEmpty &&
                e.title.isNotEmpty &&
                e.dateIso.isNotEmpty,
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveTrackedOlympiads(List<TrackedOlympiad> items) => _ordered(() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_trackedOlympiadsKey, encoded);
  });

  Future<List<PinnedMaterial>> loadPinnedMaterials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pinnedMaterialsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => PinnedMaterial.fromJson(Map<String, dynamic>.from(m)))
          .where(
            (e) =>
                e.id.isNotEmpty &&
                e.subjectKey.isNotEmpty &&
                e.title.isNotEmpty,
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> savePinnedMaterials(List<PinnedMaterial> items) => _ordered(() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await prefs.setString(_pinnedMaterialsKey, encoded);
  });
}

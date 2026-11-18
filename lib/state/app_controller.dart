import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/models/app_settings.dart';
import '../core/models/auth_session.dart';
import '../core/models/mesh_models.dart';
import '../core/services/demo_data.dart';
import '../core/services/mesh_api_client.dart';
import '../core/services/native_bridge.dart';
import '../core/services/settings_service.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/filename_formatter.dart';
import '../core/utils/virtual_marks_math.dart';

class DownloadOutcome {
  final String formattedName;
  final String displayPath;
  final bool opened;
  final String? shareFallbackPath;

  const DownloadOutcome({
    required this.formattedName,
    required this.displayPath,
    required this.opened,
    this.shareFallbackPath,
  });
}

class AppController extends ChangeNotifier {
  final SettingsService _storage;
  final MeshApiClient _api;

  AppSettings _settings = const AppSettings();
  AuthSession? _session;
  StudentProfile? _profile;

  DateTime _selectedDate = MeshDateUtils.dateOnly(DateTime.now());
  final Map<String, List<LessonItem>> _lessonsByDate = {};
  final Set<String> _loadedWeeks = {};
  final Set<String> _loadingWeeks = {};
  final Set<String> _prefetchingDays = {};
  List<HomeworkItem> _homeworks = [];
  List<SubjectMarksSummary> _subjects = [];
  final Map<String, List<MealComplex>> _mealsByDate = {};
  MealBalance? _mealBalance;

  /// Ephemeral virtual marks keyed by `subjectId` (resets on logout / manual clear).
  final Map<int, List<VirtualMarkEntry>> _virtualMarks = {};

  bool _initialized = false;
  bool _isLoading = false;
  bool _isPreloadingCache = false;
  bool _isOfflineBanner = false;
  bool _authExpiredNotice = false;
  int _lastSyncedAtMs = 0;
  int _cacheSizeBytes = 0;
  String? _scheduleError;
  String? _lastError;

  AppController({
    SettingsService? storage,
    MeshApiClient? api,
  })  : _storage = storage ?? SettingsService(),
        _api = api ?? MeshApiClient();

  bool get initialized => _initialized;
  bool get isLoading => _isLoading;
  bool get isPreloadingCache => _isPreloadingCache;
  bool get isOfflineBanner => _isOfflineBanner;
  bool get authExpiredNotice => _authExpiredNotice;
  String? get scheduleError => _scheduleError;
  String? get lastError => _lastError;

  DateTime? get lastSyncedAt => _lastSyncedAtMs > 0
      ? DateTime.fromMillisecondsSinceEpoch(_lastSyncedAtMs)
      : null;
  int get cacheSizeBytes => _cacheSizeBytes;
  int get cachedDaysCount =>
      _lessonsByDate.values.where((l) => l.isNotEmpty).length;
  int get cachedLessonsCount =>
      _lessonsByDate.values.fold<int>(0, (sum, l) => sum + l.length);
  int get cachedMealDaysCount =>
      _mealsByDate.values.where((l) => l.isNotEmpty).length;
  bool get hasCachedData =>
      _profile != null ||
      cachedLessonsCount > 0 ||
      _homeworks.isNotEmpty ||
      _subjects.isNotEmpty ||
      cachedMealDaysCount > 0 ||
      _mealBalance != null;
  bool get isSessionHardwareProtected => _storage.isSessionHardwareProtected;

  AppSettings get settings => _settings;
  AuthSession? get session => _session;
  bool get isAuthenticated => _session != null && _session!.isAuthenticated;
  bool get isDemo => _session?.isDemo == true;

  StudentProfile? get profile => _profile;
  ChildAccount? get activeChild => _profile?.activeChild;
  DateTime get selectedDate => _selectedDate;
  String get selectedIso => MeshDateUtils.toIsoDate(_selectedDate);

  List<HomeworkItem> get homeworks => _homeworks;
  int get pendingHomeworksCount => _homeworks.where((h) => !h.isDone).length;
  List<SubjectMarksSummary> get subjects => _subjects;
  MealBalance? get mealBalance => _mealBalance;

  List<LessonItem> lessonsForDate(String isoDate) =>
      _lessonsByDate[isoDate] ?? const [];

  List<MealComplex> mealsForDate(String isoDate) =>
      _mealsByDate[isoDate] ?? const [];

  bool isWeekLoading(DateTime anchor) =>
      _loadingWeeks.contains(MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(anchor)));

  List<VirtualMarkEntry> virtualMarksFor(int subjectId) =>
      List.unmodifiable(_virtualMarks[subjectId] ?? const []);

  bool get hasAnyVirtualMarks =>
      _virtualMarks.values.any((list) => list.isNotEmpty);

  int get _effectiveStudentId {
    final fromProf = _profile?.effectiveStudentId ?? 0;
    if (fromProf > 0) return fromProf;
    final s = _session;
    if (s == null) return 0;
    return s.studentId > 0 ? s.studentId : s.profileId;
  }

  String get _effectiveGuid {
    final fromProf = _profile?.effectiveGuid ?? '';
    if (fromProf.isNotEmpty) return fromProf;
    return _session?.personGuid ?? '';
  }

  Future<void> init() async {
    _settings = await _storage.loadSettings();
    unawaited(NativeBridge.setSecureScreen(_settings.hideInRecents));
    _session = await _storage.loadSession();

    if (_session != null && _session!.isAuthenticated) {
      if (_session!.isDemo) {
        _populateDemoData(_selectedDate);
      } else {
        if (_settings.offlineCacheEnabled) {
          final cache = await _storage.loadCache();
          _profile = cache.profile;
          _lessonsByDate.addAll(cache.lessonsByDate);
          _homeworks = cache.homeworks;
          _subjects = cache.subjects;
          _mealsByDate.addAll(cache.mealsByDate);
          _mealBalance = cache.mealBalance;
          _lastSyncedAtMs = cache.updatedAtMs;
          _cacheSizeBytes = cache.sizeBytes;
        }
        unawaited(
          NativeBridge.syncSessionCookies(
            token: _session!.token,
            cookieHeader: _session!.cookieHeader,
          ),
        );
      }
    }

    _initialized = true;
    notifyListeners();

    if (_session != null && _session!.isAuthenticated && !_session!.isDemo) {
      unawaited(refreshAll());
    }
  }

  Future<void> updateSettings(AppSettings next) async {
    final foodToggledOn = !_settings.food.enabled && next.food.enabled;
    final secureChanged = _settings.hideInRecents != next.hideInRecents;
    final cacheDisabled =
        _settings.offlineCacheEnabled && !next.offlineCacheEnabled;
    final cacheEnabled =
        !_settings.offlineCacheEnabled && next.offlineCacheEnabled;
    _settings = next;
    notifyListeners();
    await _storage.saveSettings(next);
    if (secureChanged) {
      unawaited(NativeBridge.setSecureScreen(next.hideInRecents));
    }
    if (cacheDisabled) {
      await clearOfflineCache();
    } else if (cacheEnabled && isAuthenticated && !isDemo) {
      unawaited(_persistCache(markSyncedNow: false));
    }
    if (foodToggledOn && isAuthenticated && !isDemo) {
      unawaited(_loadMealsForWeek(_selectedDate));
    }
  }

  Future<void> resetInterfaceSettings() async {
    await updateSettings(_settings.resetInterfaceDefaults());
  }

  Future<void> resetAllSettings() async {
    await updateSettings(const AppSettings());
  }

  Future<void> clearOfflineCache() async {
    await _storage.clearCache();
    _cacheSizeBytes = 0;
    notifyListeners();
  }

  Future<void> clearWebCookiesOnly() async {
    await NativeBridge.clearAndroidCookies();
  }

  /// Preloads current and next week schedules, lesson details, homeworks, marks, and meals
  /// so the diary can be browsed fully offline.
  Future<bool> preloadOfflineTwoWeeks() async {
    if (isDemo || !isAuthenticated || _isPreloadingCache) return false;
    _isPreloadingCache = true;
    notifyListeners();
    try {
      if (!_settings.offlineCacheEnabled) {
        _settings = _settings.copyWith(offlineCacheEnabled: true);
        await _storage.saveSettings(_settings);
      }
      await refreshAll();
      if (_isOfflineBanner || _authExpiredNotice) return false;

      final curMonday = MeshDateUtils.mondayOf(_selectedDate);
      final nextMonday = curMonday.add(const Duration(days: 7));
      await loadWeek(nextMonday, force: true);

      // Prefetch lesson details (teachers, topics, files, ЦДЗ) for current school week
      for (var d = 0; d < 6; d++) {
        final dayIso = MeshDateUtils.toIsoDate(curMonday.add(Duration(days: d)));
        await prefetchDayLessonDetails(dayIso);
      }
      await _persistCache(markSyncedNow: true);
      return true;
    } catch (_) {
      return false;
    } finally {
      _isPreloadingCache = false;
      notifyListeners();
    }
  }

  Future<void> enterDemoMode() async {
    _session = AuthSession(
      token: 'demo',
      isDemo: true,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _authExpiredNotice = false;
    _isOfflineBanner = false;
    _scheduleError = null;
    _lastError = null;
    _virtualMarks.clear();
    _loadedWeeks.clear();
    _loadingWeeks.clear();
    _prefetchingDays.clear();
    _populateDemoData(_selectedDate);
    await _storage.saveSession(_session);
    notifyListeners();
  }

  void _populateDemoData(DateTime anchor) {
    _profile = DemoData.profile();
    _lessonsByDate
      ..clear()
      ..addAll(DemoData.weekLessons(anchor));
    _homeworks = DemoData.homeworks();
    _subjects = DemoData.subjects();
    _mealsByDate
      ..clear()
      ..addAll(DemoData.weekMeals(anchor));
    _mealBalance = DemoData.balance();
    _loadedWeeks.add(MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(anchor)));
  }

  Future<void> loginWithSession(AuthSession newSession) async {
    _isLoading = true;
    _lastError = null;
    _scheduleError = null;
    _authExpiredNotice = false;
    _isOfflineBanner = false;
    notifyListeners();

    try {
      final prof = await _api.fetchProfile(newSession);
      final enriched = newSession.copyWith(
        profileId: prof.profileId > 0 ? prof.profileId : newSession.profileId,
        role: prof.role,
        studentId: prof.effectiveStudentId,
        personGuid: prof.effectiveGuid.isNotEmpty
            ? prof.effectiveGuid
            : newSession.personGuid,
      );
      _session = enriched;
      _profile = prof;
      _lessonsByDate.clear();
      _mealsByDate.clear();
      _homeworks = [];
      _subjects = [];
      _mealBalance = null;
      _lastSyncedAtMs = 0;
      _cacheSizeBytes = 0;
      _loadedWeeks.clear();
      _loadingWeeks.clear();
      _prefetchingDays.clear();
      _virtualMarks.clear();
      await _storage.saveSession(enriched);
      unawaited(
        NativeBridge.syncSessionCookies(
          token: enriched.token,
          cookieHeader: enriched.cookieHeader,
        ),
      );
      notifyListeners();

      await refreshAll(skipProfileReload: true);
    } catch (e) {
      _isLoading = false;
      _lastError = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> logout() async {
    _session = null;
    _profile = null;
    _lessonsByDate.clear();
    _loadedWeeks.clear();
    _loadingWeeks.clear();
    _prefetchingDays.clear();
    _homeworks = [];
    _subjects = [];
    _mealsByDate.clear();
    _mealBalance = null;
    _virtualMarks.clear();
    _authExpiredNotice = false;
    _isOfflineBanner = false;
    _lastSyncedAtMs = 0;
    _cacheSizeBytes = 0;
    _scheduleError = null;
    _lastError = null;
    notifyListeners();

    await _storage.saveSession(null);
    await _storage.clearCache();
    await NativeBridge.clearAndroidCookies();
  }

  Future<void> selectChild(int index) async {
    final p = _profile;
    if (p == null || index < 0 || index >= p.children.length) return;
    if (index == p.selectedChildIndex) return;
    _profile = p.copyWith(selectedChildIndex: index);
    final child = _profile!.activeChild;
    if (_session != null && child != null) {
      _session = _session!.copyWith(
        studentId: child.id,
        personGuid: child.contingentGuid,
      );
      await _storage.saveSession(_session);
    }
    _lessonsByDate.clear();
    _mealsByDate.clear();
    _loadedWeeks.clear();
    _loadingWeeks.clear();
    _prefetchingDays.clear();
    _virtualMarks.clear();
    _scheduleError = null;
    notifyListeners();
    await refreshAll(skipProfileReload: true);
  }

  Future<void> selectDate(DateTime date) async {
    final target = MeshDateUtils.dateOnly(date);
    final prevIso = selectedIso;
    _selectedDate = target;
    final nextIso = selectedIso;
    if (prevIso != nextIso) {
      notifyListeners();
    }

    final mondayIso = MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(target));
    if (isDemo) {
      if (!_loadedWeeks.contains(mondayIso)) {
        _lessonsByDate.addAll(DemoData.weekLessons(target));
        _mealsByDate.addAll(DemoData.weekMeals(target));
        _loadedWeeks.add(mondayIso);
        notifyListeners();
      }
      return;
    }

    if (!_loadedWeeks.contains(mondayIso)) {
      await loadWeek(target);
    } else {
      unawaited(prefetchDayLessonDetails(nextIso));
    }
  }

  /// Confirms with `/profile` before showing an expired-session warning so that
  /// isolated sub-service errors never trigger a false auth banner.
  Future<void> _handlePotentialAuthError(MeshApiException e) async {
    final s = _session;
    if (s == null || s.isDemo) return;
    if (!e.isUnauthorized) return;
    final alive = await _api.verifySessionAlive(s);
    if (!alive && _session?.token == s.token) {
      _authExpiredNotice = true;
      notifyListeners();
    }
  }

  Future<void> refreshAll({bool skipProfileReload = false}) async {
    final s = _session;
    if (s == null || !s.isAuthenticated) return;
    if (s.isDemo) {
      _populateDemoData(_selectedDate);
      notifyListeners();
      return;
    }

    _isLoading = true;
    _lastError = null;
    _scheduleError = null;
    notifyListeners();

    try {
      if (!skipProfileReload || _profile == null || _effectiveGuid.isEmpty) {
        final prevChildIdx = _profile?.selectedChildIndex ?? 0;
        final freshProfile = await _api.fetchProfile(s);
        final safeIdx = freshProfile.children.isEmpty
            ? 0
            : prevChildIdx.clamp(0, freshProfile.children.length - 1);
        _profile = freshProfile.copyWith(selectedChildIndex: safeIdx);

        final activeSession = s.copyWith(
          profileId: _profile!.profileId > 0 ? _profile!.profileId : s.profileId,
          role: _profile!.role,
          studentId: _effectiveStudentId,
          personGuid: _effectiveGuid,
        );
        _session = activeSession;
        await _storage.saveSession(activeSession);
        _authExpiredNotice = false;
      }

      final activeSession = _session!;
      final studentId = _effectiveStudentId;
      final guid = _effectiveGuid;

      final monday = MeshDateUtils.mondayOf(_selectedDate);
      final sunday = monday.add(const Duration(days: 6));
      final monStr = MeshDateUtils.toIsoDate(monday);
      final sunStr = MeshDateUtils.toIsoDate(sunday);

      final now = DateTime.now();
      final hwFrom = MeshDateUtils.toIsoDate(now.subtract(const Duration(days: 5)));
      final hwTo = MeshDateUtils.toIsoDate(now.add(const Duration(days: 16)));

      // Run all data loads independently so one endpoint error never breaks others.
      Object? eventsErr;
      List<LessonItem>? eventsResult;

      final futures = <Future<void>>[
        () async {
          if (guid.isEmpty) {
            eventsErr = const MeshApiException(
              'В профиле МЭШ не найден идентификатор ученика (person_id)',
            );
            return;
          }
          try {
            eventsResult = await _api.fetchEvents(
              activeSession,
              personGuid: guid,
              beginDate: monStr,
              endDate: sunStr,
            );
          } catch (e) {
            eventsErr = e;
          }
        }(),
        () async {
          if (studentId <= 0) return;
          try {
            final res = await _api.fetchSubjectMarks(
              activeSession,
              studentId: studentId,
            );
            if (res.isNotEmpty || _subjects.isEmpty) {
              _subjects = res;
            }
          } catch (_) {}
        }(),
        () async {
          if (studentId <= 0) return;
          try {
            final res = await _api.fetchHomeworks(
              activeSession,
              studentId: studentId,
              from: hwFrom,
              to: hwTo,
            );
            if (res.isNotEmpty || _homeworks.isEmpty) {
              _homeworks = res;
            }
          } catch (_) {}
        }(),
        () async {
          if (guid.isEmpty) return;
          try {
            final res = await _api.fetchMealsMenu(
              activeSession,
              personGuid: guid,
              from: monStr,
              to: sunStr,
            );
            if (res.isNotEmpty) {
              _mealsByDate.addAll(res);
            }
          } catch (_) {}
        }(),
        () async {
          if (guid.isEmpty) return;
          try {
            final bal = await _api.fetchMealBalance(
              activeSession,
              personGuid: guid,
            );
            if (bal != null) _mealBalance = bal;
          } catch (_) {}
        }(),
      ];

      await Future.wait(futures);

      var anyNetworkSuccess = !skipProfileReload;
      if (eventsResult != null) {
        anyNetworkSuccess = true;
        _storeWeekEvents(monday, eventsResult!);
        _loadedWeeks.add(monStr);
        _scheduleError = null;
      } else if (eventsErr != null) {
        if (MeshApiClient.isNetworkError(eventsErr!)) {
          _isOfflineBanner = true;
          final hasCachedSelectedDay =
              (_lessonsByDate[selectedIso]?.isNotEmpty ?? false);
          _scheduleError = hasCachedSelectedDay
              ? null
              : 'Нет подключения к интернету — расписание на этот день не сохранено в офлайн-кэше.';
        } else {
          _scheduleError = _friendlyScheduleError(eventsErr!);
        }
      }

      if (eventsErr == null || !MeshApiClient.isNetworkError(eventsErr!)) {
        _isOfflineBanner = false;
        _authExpiredNotice = false;
        if (anyNetworkSuccess || eventsResult != null) {
          await _persistCache(markSyncedNow: true);
        }
      }

      if (eventsResult != null) {
        unawaited(prefetchDayLessonDetails(selectedIso));
      }
    } on MeshApiException catch (e) {
      if (e.isUnauthorized) {
        _authExpiredNotice = true;
      } else {
        _isOfflineBanner = true;
        if (!MeshApiClient.isNetworkError(e)) {
          _lastError = e.message;
        }
      }
    } catch (_) {
      _isOfflineBanner = true;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  String _friendlyScheduleError(Object error) {
    if (error is MeshApiException) {
      if (error.statusCode != null) {
        return 'Не удалось загрузить расписание (код ${error.statusCode})';
      }
      return error.message;
    }
    return 'Не удалось загрузить расписание. Проверьте интернет и повторите.';
  }

  void _storeWeekEvents(DateTime monday, List<LessonItem> events) {
    final prevByDay = <String, Map<String, LessonItem>>{};
    for (var i = 0; i < 7; i++) {
      final dIso = MeshDateUtils.toIsoDate(monday.add(Duration(days: i)));
      final existing = _lessonsByDate[dIso];
      if (existing != null && existing.isNotEmpty) {
        prevByDay[dIso] = {for (final l in existing) l.id: l};
      }
      _lessonsByDate[dIso] = [];
    }

    for (final ev in events) {
      final prev = prevByDay[ev.date]?[ev.id];
      final merged = (prev != null && prev.detailsLoaded)
          ? ev.copyWith(
              teacherName: ev.teacherName.isNotEmpty
                  ? ev.teacherName
                  : prev.teacherName,
              isReplacement: ev.isReplacement || prev.isReplacement,
              lessonTopic: prev.lessonTopic,
              egeTasks: prev.egeTasks,
              homeworkText: ev.homeworkText.isNotEmpty
                  ? ev.homeworkText
                  : prev.homeworkText,
              homeworkEntryId: ev.homeworkEntryId ?? prev.homeworkEntryId,
              homeworkEntryStudentId:
                  ev.homeworkEntryStudentId ?? prev.homeworkEntryStudentId,
              attachments: ev.attachments.isNotEmpty
                  ? ev.attachments
                  : prev.attachments,
              materials: prev.materials,
              lrsResults: prev.lrsResults,
              detailsLoaded: true,
            )
          : ev;
      _lessonsByDate.putIfAbsent(ev.date, () => []).add(merged);
    }
  }

  Future<void> loadWeek(DateTime anchor, {bool force = false}) async {
    final s = _session;
    if (s == null || !s.isAuthenticated || s.isDemo) return;

    final monday = MeshDateUtils.mondayOf(anchor);
    final sunday = monday.add(const Duration(days: 6));
    final monStr = MeshDateUtils.toIsoDate(monday);
    final sunStr = MeshDateUtils.toIsoDate(sunday);

    if (!force && _loadingWeeks.contains(monStr)) return;
    _loadingWeeks.add(monStr);
    _scheduleError = null;
    notifyListeners();

    try {
      var guid = _effectiveGuid;
      if (guid.isEmpty) {
        final fresh = await _api.fetchProfile(s);
        _profile = fresh;
        guid = _effectiveGuid;
        if (guid.isNotEmpty) {
          _session = s.copyWith(
            profileId: fresh.profileId,
            role: fresh.role,
            studentId: fresh.effectiveStudentId,
            personGuid: guid,
          );
          await _storage.saveSession(_session);
        }
      }

      if (guid.isEmpty) {
        _scheduleError =
            'Не найден идентификатор ученика (person_id). Потяните вниз для обновления.';
        return;
      }

      final activeSession = _session!;
      // Fetch events and food menu independently so food errors NEVER break schedule or auth!
      final eventsFuture = _api.fetchEvents(
        activeSession,
        personGuid: guid,
        beginDate: monStr,
        endDate: sunStr,
      );
      final mealsFuture = _api
          .fetchMealsMenu(
            activeSession,
            personGuid: guid,
            from: monStr,
            to: sunStr,
          )
          .catchError((_) => const <String, List<MealComplex>>{});

      final events = await eventsFuture;
      final meals = await mealsFuture;

      _storeWeekEvents(monday, events);
      if (meals.isNotEmpty) {
        _mealsByDate.addAll(meals);
      }
      _loadedWeeks.add(monStr);
      _scheduleError = null;
      _isOfflineBanner = false;
      _authExpiredNotice = false;
      notifyListeners();

      unawaited(_persistCache(markSyncedNow: true));
      unawaited(prefetchDayLessonDetails(MeshDateUtils.toIsoDate(anchor)));
    } on MeshApiException catch (e) {
      if (MeshApiClient.isNetworkError(e)) {
        _isOfflineBanner = true;
        final anchorIso = MeshDateUtils.toIsoDate(anchor);
        final hasCached = _lessonsByDate[anchorIso]?.isNotEmpty ?? false;
        _scheduleError = hasCached
            ? null
            : 'Нет подключения к интернету — расписание на эту неделю не сохранено в офлайн-кэше.';
      } else {
        _scheduleError = _friendlyScheduleError(e);
        unawaited(_handlePotentialAuthError(e));
      }
    } catch (e) {
      _isOfflineBanner = true;
      final anchorIso = MeshDateUtils.toIsoDate(anchor);
      final hasCached = _lessonsByDate[anchorIso]?.isNotEmpty ?? false;
      _scheduleError = hasCached
          ? null
          : 'Нет подключения к интернету — расписание на эту неделю не сохранено в офлайн-кэше.';
    } finally {
      _loadingWeeks.remove(monStr);
      notifyListeners();
    }
  }

  Future<void> _loadMealsForWeek(DateTime anchor) async {
    final s = _session;
    final guid = _effectiveGuid;
    if (s == null || s.isDemo || guid.isEmpty) return;
    final monday = MeshDateUtils.mondayOf(anchor);
    final sunday = monday.add(const Duration(days: 6));
    final meals = await _api.fetchMealsMenu(
      s,
      personGuid: guid,
      from: MeshDateUtils.toIsoDate(monday),
      to: MeshDateUtils.toIsoDate(sunday),
    );
    if (meals.isNotEmpty) {
      _mealsByDate.addAll(meals);
      notifyListeners();
      await _persistCache();
    }
  }

  /// Automatically enriches lessons of [isoDate] in the background (max 3 at a time)
  /// so teachers, inline ЦДЗ launch buttons, LRS scores, and attachments show up on cards.
  Future<void> prefetchDayLessonDetails(String isoDate) async {
    final s = _session;
    final studentId = _effectiveStudentId;
    final guid = _effectiveGuid;
    if (s == null || s.isDemo || studentId <= 0) return;
    if (_prefetchingDays.contains(isoDate)) return;

    final current = _lessonsByDate[isoDate];
    if (current == null || current.isEmpty) return;

    final pending = current
        .where((l) =>
            !l.detailsLoaded &&
            !l.isCanceled &&
            l.scheduleItemId.isNotEmpty &&
            (l.source == 'PLAN' || l.source == 'EC' || l.source == 'AE'))
        .toList();
    if (pending.isEmpty) return;

    _prefetchingDays.add(isoDate);
    try {
      const batchSize = 3;
      var anyUpdated = false;
      for (var i = 0; i < pending.length; i += batchSize) {
        if (_session?.token != s.token) return;
        final chunk = pending.skip(i).take(batchSize).toList();
        final enrichedChunk = await Future.wait(
          chunk.map(
            (lesson) => _api
                .fetchLessonDetails(
                  s,
                  lesson,
                  studentId: studentId,
                  personGuid: guid,
                  loadLrs: _settings.showCdzResults,
                )
                .catchError((_) => lesson),
          ),
        );
        final dayList = _lessonsByDate[isoDate];
        if (dayList != null) {
          for (final rich in enrichedChunk) {
            final idx = dayList.indexWhere((x) => x.id == rich.id);
            if (idx >= 0) {
              dayList[idx] = rich;
              anyUpdated = true;
            }
          }
          if (anyUpdated) notifyListeners();
        }
      }
      if (anyUpdated) {
        unawaited(_persistCache());
      }
    } finally {
      _prefetchingDays.remove(isoDate);
    }
  }

  Future<LessonItem> ensureLessonDetails(LessonItem lesson) async {
    final s = _session;
    final studentId = _effectiveStudentId;
    if (s == null || s.isDemo || studentId <= 0) return lesson;
    if (lesson.detailsLoaded &&
        (lesson.teacherName.isNotEmpty || lesson.materials.isNotEmpty)) {
      return lesson;
    }

    final rich = await _api.fetchLessonDetails(
      s,
      lesson,
      studentId: studentId,
      personGuid: _effectiveGuid,
      loadLrs: true,
    );
    final dayList = _lessonsByDate[lesson.date];
    if (dayList != null) {
      final idx = dayList.indexWhere((l) => l.id == lesson.id);
      if (idx >= 0) {
        dayList[idx] = rich;
        notifyListeners();
        unawaited(_persistCache());
      }
    }
    return rich;
  }

  Future<void> refreshLessonLrs(LessonItem lesson) async {
    final s = _session;
    final guid = _effectiveGuid;
    if (s == null || s.isDemo || guid.isEmpty || lesson.testMaterials.isEmpty) {
      return;
    }
    final map = await _api.fetchLrsResultsForLesson(
      s,
      lesson: lesson,
      personGuid: guid,
    );
    if (map.isEmpty) return;
    final dayList = _lessonsByDate[lesson.date];
    if (dayList != null) {
      final idx = dayList.indexWhere((l) => l.id == lesson.id);
      if (idx >= 0) {
        dayList[idx] = dayList[idx].copyWith(
          lrsResults: {...dayList[idx].lrsResults, ...map},
        );
        notifyListeners();
      }
    }
  }

  Future<MarkDetails?> loadMarkDetails(MarkItem mark) async {
    final s = _session;
    if (s == null) return null;
    if (s.isDemo) return DemoData.markDetails(mark);
    final studentId = _effectiveStudentId;
    if (studentId <= 0) return null;
    return _api.fetchMarkDetails(s, markId: mark.id, studentId: studentId);
  }

  Future<String?> resolveCdzLaunchUrl(
    CdzMaterial material, {
    int? homeworkEntryId,
    LessonItem? parentLesson,
  }) async {
    final s = _session;
    if (s == null) return null;
    if (s.isDemo) {
      return material.launchUrl.isNotEmpty
          ? material.launchUrl
          : 'https://uchebnik.mos.ru/';
    }

    await NativeBridge.syncSessionCookies(
      token: s.token,
      cookieHeader: s.cookieHeader,
    );

    var entryId = material.homeworkEntryId ?? homeworkEntryId;
    if (entryId == null && parentLesson != null) {
      final enriched = await ensureLessonDetails(parentLesson);
      entryId = enriched.homeworkEntryId;
    }

    return _api.launchCdzMaterial(
      s,
      material: material,
      homeworkEntryId: entryId,
    );
  }

  Future<void> toggleHomeworkDone({
    required int? homeworkEntryStudentId,
    required bool targetDone,
    String? homeworkId,
    String? lessonDate,
    String? lessonId,
  }) async {
    // Optimistic update in Homeworks tab
    _homeworks = _homeworks.map((h) {
      final match = (homeworkId != null && h.id == homeworkId) ||
          (homeworkEntryStudentId != null &&
              h.homeworkEntryStudentId == homeworkEntryStudentId);
      return match ? h.copyWith(isDone: targetDone) : h;
    }).toList();

    // Optimistic update in Schedule tab
    if (lessonDate != null && lessonId != null) {
      final list = _lessonsByDate[lessonDate];
      if (list != null) {
        final idx = list.indexWhere((l) => l.id == lessonId);
        if (idx >= 0) {
          list[idx] = list[idx].copyWith(homeworkDone: targetDone);
        }
      }
    } else if (homeworkEntryStudentId != null) {
      for (final list in _lessonsByDate.values) {
        for (var i = 0; i < list.length; i++) {
          if (list[i].homeworkEntryStudentId == homeworkEntryStudentId) {
            list[i] = list[i].copyWith(homeworkDone: targetDone);
          }
        }
      }
    }
    notifyListeners();

    final s = _session;
    if (s != null && !s.isDemo && homeworkEntryStudentId != null) {
      try {
        await _api.setHomeworkDone(
          s,
          homeworkEntryStudentId: homeworkEntryStudentId,
          done: targetDone,
        );
      } catch (_) {}
    }
    unawaited(_persistCache());
  }

  Future<DownloadOutcome> downloadAttachment(
    LessonAttachment attachment, {
    required String subject,
    required String teacher,
  }) async {
    final s = _session;
    if (s == null) throw const MeshApiException('Не выполнен вход');

    final formatted = MeshUpFilenameFormatter.formatDownloadName(
      attachment.name,
      FilenameMeta(subject: subject, teacher: teacher),
      _settings.filename,
    );

    final Uint8List bytes;
    if (s.isDemo || attachment.url.isEmpty) {
      bytes = Uint8List.fromList(
        'Демо-файл МЭШап\nПредмет: $subject\nУчитель: $teacher\nИмя: $formatted\n'
            .codeUnits,
      );
    } else {
      bytes = await _api.downloadFileBytes(s, attachment.url);
    }

    final mime = NativeBridge.inferMimeType(formatted);
    final nativeRes = await NativeBridge.saveToDownloads(
      bytes: bytes,
      fileName: formatted,
      mimeType: mime,
      openAfter: true,
    );
    if (nativeRes != null && nativeRes.saved) {
      return DownloadOutcome(
        formattedName: formatted,
        displayPath: nativeRes.displayPath,
        opened: nativeRes.opened,
        shareFallbackPath: nativeRes.localPath,
      );
    }

    final dir = await getTemporaryDirectory();
    final localFile = File('${dir.path}/$formatted');
    await localFile.writeAsBytes(bytes, flush: true);
    return DownloadOutcome(
      formattedName: formatted,
      displayPath: formatted,
      opened: false,
      shareFallbackPath: localFile.path,
    );
  }

  Future<void> shareLocalFile(String path, String name) async {
    await Share.shareXFiles([XFile(path, name: name)], text: name);
  }

  // Virtual marks calculator (strictly integer weights 1..5)
  void addVirtualMark(int subjectId, int value, {int weight = 1}) {
    if (value < 2 || value > 5) return;
    final cleanWeight = weight.clamp(1, 5);
    final list = _virtualMarks.putIfAbsent(subjectId, () => []);
    list.add(VirtualMarkEntry(value: value, weight: cleanWeight));
    notifyListeners();
  }

  void removeVirtualMarkAt(int subjectId, int index) {
    final list = _virtualMarks[subjectId];
    if (list == null || index < 0 || index >= list.length) return;
    list.removeAt(index);
    notifyListeners();
  }

  void clearVirtualMarksForSubject(int subjectId) {
    if (_virtualMarks.remove(subjectId) != null) {
      notifyListeners();
    }
  }

  void clearAllVirtualMarks() {
    if (_virtualMarks.isNotEmpty) {
      _virtualMarks.clear();
      notifyListeners();
    }
  }

  Future<void> _persistCache({bool markSyncedNow = false}) async {
    if (isDemo) return;
    if (markSyncedNow || _lastSyncedAtMs == 0) {
      _lastSyncedAtMs = DateTime.now().millisecondsSinceEpoch;
    }
    if (!_settings.offlineCacheEnabled) return;
    final bytes = await _storage.saveCache(
      CachedDiarySnapshot(
        profile: _profile,
        lessonsByDate: _lessonsByDate,
        homeworks: _homeworks,
        subjects: _subjects,
        mealsByDate: _mealsByDate,
        mealBalance: _mealBalance,
        updatedAtMs: _lastSyncedAtMs,
      ),
    );
    if (bytes > 0 && bytes != _cacheSizeBytes) {
      _cacheSizeBytes = bytes;
      notifyListeners();
    }
  }
}

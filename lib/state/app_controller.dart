import '../core/services/olympiad_sync.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../core/models/app_settings.dart';
import '../core/models/auth_session.dart';
import '../core/models/custom_event.dart';
import '../core/models/mesh_models.dart';
import '../core/models/schedule_freshness.dart';
import '../core/models/native_section.dart';
import '../core/models/olympiad_models.dart';
import '../core/models/pinned_material.dart';
import '../core/services/app_updater_service.dart';
import '../core/services/app_diagnostics.dart';
import '../core/services/demo_data.dart';
import '../core/services/mesh_api_client.dart';
import '../core/services/native_bridge.dart';
import '../core/services/settings_service.dart';
import '../core/services/watch_schedule_exporter.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/filename_formatter.dart';
import '../core/utils/virtual_marks_math.dart';
import '../features/local_reader/reader_model.dart';
import '../features/local_reader/reader_store.dart';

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

enum SignOutState { idle, erasing, failed }

class AppController extends ChangeNotifier {
  SignOutState _signOut = SignOutState.idle;
  SignOutState get signOut => _signOut;
  // Editing is transient. Only the resulting UI preferences enter backups.
  StudioMode _studioMode=StudioMode.off;
  StudioMode get studioMode=>_studioMode;
  void setStudioMode(StudioMode mode) { _studioMode=mode; notifyListeners(); }
  final SettingsService _storage;
  final MeshApiClient _api;
  final AppUpdaterService _updater;

  final _nativeFeeds = <String, SectionSnapshot>{};
  int _nativeEpoch = 0;
  int _readerAttachmentEpoch = 0;
  void _invalidateReaderAttachmentAccess() {
    _readerAttachmentEpoch++;
    unawaited(ReaderStore.revokeAttachmentAccess());
  }

  /// Short-lived UI capability, never an auth token or external URL.
  int? get readerAttachmentTicket {
    final s=session;
    if(s==null || !s.isAuthenticated || signOut!=SignOutState.idle || isAppLocked) return null;
    if(!s.isDemo && (s.profileId<=0 || s.studentId<=0 || s.personGuid.isEmpty)) return null;
    return _readerAttachmentEpoch;
  }

  String? _readerPinFormat(PinnedMaterial pin) => readerAttachmentFormat(
      pin.originalFileName.isNotEmpty ? pin.originalFileName : pin.effectiveFileName);

  bool _isReaderPin(PinnedMaterial pin) =>
      _readerPinFormat(pin)!=null || pin.readerOwnerHash.isNotEmpty;

  // Native cache id for new reader pins also contains the owner. Never reuse
  // a pre-beta5 id or cache across students, even if a filename matches.
  String _pinCacheId(PinnedMaterial pin) =>
      _isReaderPin(pin) && pin.readerOwnerHash.isNotEmpty
          ? 'reader:${pin.readerOwnerHash}:${pin.id}' : pin.id;

  PinnedMaterial? _readerOwnedPin(PinnedMaterial item) {
    final owner=readerOwnerForSession(session);
    if(owner==null || item.readerOwnerHash!=owner || _readerPinFormat(item)==null) return null;
    final source=isDemo ? _demoPinnedMaterials : _pinnedMaterials;
    final sameId=source.where((p)=>p.id==item.id).toList();
    if(sameId.length!=1) return null;
    final saved=sameId.single;
    if(saved.readerOwnerHash!=owner || saved.url!=item.url ||
        saved.subjectKey!=item.subjectKey || saved.originalFileName!=item.originalFileName ||
        _readerPinFormat(saved)!=_readerPinFormat(item)) return null;
    return saved;
  }

  /// Legacy/imported reader pins have no trusted owner; re-pin the original
  /// from the selected student's lesson rather than trying to rebind a cache.
  bool canReadPinnedAttachment(PinnedMaterial item) =>
      readerAttachmentTicket!=null && _readerOwnedPin(item)!=null;

  bool readerAttachmentCurrent(int ticket,{PinnedMaterial? pinned}) =>
      readerAttachmentTicket==ticket && (pinned==null || _readerOwnedPin(pinned)!=null);

  /// No save, pin creation, public Downloads or external VIEW. Caller must
  /// explicitly choose how to open the result before requesting these bytes.
  Future<Uint8List> readReaderAttachment(int ticket, {
    required String owner,
    required String format,
    LessonAttachment? attachment,
    PinnedMaterial? pinned,
  }) async {
    final s=session;
    bool valid() => readerAttachmentCurrent(ticket,pinned:pinned) &&
        owner==readerOwnerForSession(s) && owner==readerOwnerForSession(session) &&
        (s?.isDemo!=true || identical(s,session));
    if(s==null || !valid() ||
        (attachment==null)==(pinned==null) ||
        !const {'txt','epub','fb2'}.contains(format)) {
      throw const MeshApiException('Материал недоступен');
    }
    final stored=pinned==null ? null : _readerOwnedPin(pinned);
    if(pinned!=null && stored==null) throw const MeshApiException('Закрепите файл из урока заново');
    final original=attachment?.name ?? (stored!.originalFileName.isNotEmpty
      ? stored.originalFileName : stored.effectiveFileName);
    if(readerAttachmentFormat(original)!=format) throw const MeshApiException('Формат изменился');
    final limit=readerAttachmentLimit(format);
    Uint8List? bytes;
    if(s.isDemo) {
      // Benign text/FB2 fixtures; demo has no actual EPUB attachment.
      if(format=='txt') bytes=Uint8List.fromList(utf8.encode('Демонстрационный текст МЭШапа.'));
      else if(format=='fb2') bytes=Uint8List.fromList(utf8.encode(
        '<FictionBook><body><section><title><p>Демо</p></title><p>Демонстрационный текст МЭШапа.</p></section></body></FictionBook>'));
      else throw const MeshApiException('В демо нет EPUB-вложения');
    } else {
      if(stored?.hasOfflineCopy==true) {
        bytes=await ReaderStore.readAttachmentPin(owner,stored!.id,limit);
        if(!valid()) throw const MeshApiException('Материал недоступен');
      }
      if(bytes==null) {
        if(!valid()) throw const MeshApiException('Материал недоступен');
        final url=attachment?.url ?? stored!.url;
        if(url.isEmpty) throw const MeshApiException('Нет исходной ссылки');
        bytes=await _api.downloadFileBytes(s,url,limit:limit);
      }
    }
    if(!valid() || bytes.isEmpty || bytes.length>limit) {
      throw const MeshApiException('Материал недоступен или превышает ограничение');
    }
    return bytes;
  }
  int _watchConsentEpoch = 0;
  int get watchConsentEpoch => _watchConsentEpoch;
  List<SchoolVisit> _visits = const [];
  List<SchoolVisit> get visits => List.unmodifiable(_visits);
  String visitsAsOf = '';
  String? visitsError;
  bool loadingVisits = false;
  void _resetNativeData() {
    _nativeEpoch++;
    _frogSchedule.invalidate();
    _invalidateReaderAttachmentAccess();
    _isOlympiadsLoading = false;
    _isLoadingMoreCatalog = false;
    _isLoading = false;
    _nativeFeeds.clear();
    _visits = const [];
    visitsAsOf = '';
    visitsError = null;
    loadingVisits = false;
  }

  void _clearChildDiary() {
    _verifiedHomeworkWindow=false;
    _watchConsentEpoch++;
    unawaited(NativeBridge.stopWatchSharing());
    _studioMode=StudioMode.off;
    _resetNativeData();
    _lessonsByDate.clear();
    _mealsByDate.clear();
    _subjects = [];
    _homeworks = [];
    _historyFrom = null;
    _mealBalance = null;
    _loadedWeeks.clear();
    _loadingWeeks.clear();
    _prefetchingDays.clear();
    _virtualMarks.clear();
    _olympiads = const OlympiadsSnapshot();
    _olympiadsError = null;
    _lastSyncedAtMs = 0;
    _cacheSizeBytes = 0;
    _scheduleError = null;
  }

  String _feedKey(MeshFeed f, DateTime date, int group, int page) =>
      '${_profile?.profileId}:${activeChild?.id}:${activeChild?.contingentGuid}:${f.name}:$group:$page:'
      '${const {
        MeshFeed.ranking,
        MeshFeed.subjectRanks,
        MeshFeed.rankHistory,
        MeshFeed.lessonMaterials,
        MeshFeed.dayControls
      }.contains(f) ? MeshDateUtils.toIsoDate(date) : ''}';
  SectionSnapshot? cachedFeed(MeshFeed f, DateTime date, int group, int page) =>
      _nativeFeeds[_feedKey(f, date, group, page)];
  Future<void> refreshNativeFeed(
      MeshFeed feed, DateTime date, int group, int page) async {
    final s = _session, child = activeChild, epoch = _nativeEpoch;
    if (s == null || child == null)
      throw const MeshApiException('Профиль ещё не загружен');
    final key = _feedKey(feed, date, group, page);
    final rows = feed == MeshFeed.help
        ? meshHelpEntries
        : s.isDemo
            ? DemoData.nativeFeed(feed, date, group)
            : await _api.fetchNativeFeed(s, child, feed,
                date: date, groupId: group, page: page);
    if (epoch != _nativeEpoch || key != _feedKey(feed, date, group, page))
      return;
    _nativeFeeds.remove(key);
    _nativeFeeds[key] = SectionSnapshot(
        rows.where((r) => r.title.isNotEmpty).toList(),
        DateTime.now().millisecondsSinceEpoch);
    if (_nativeFeeds.length > 72) _nativeFeeds.remove(_nativeFeeds.keys.first);
    notifyListeners();
    if (!s.isDemo) await _persistCache();
  }

  Future<List<GiftRecipient>> giftRecipients() async {
    final s = _session, child = activeChild, epoch = _nativeEpoch;
    if (s == null || child == null)
      throw const MeshApiException('Требуется вход в МЭШ');
    if (s.isDemo) return const [GiftRecipient(1, 'Демо-одноклассник')];
    final list = await _api.fetchGiftRecipients(s, child);
    if (epoch != _nativeEpoch || child.id != activeChild?.id) return [];
    return list;
  }

  Future<void> refreshSchoolVisits() async {
    final s = _session, child = activeChild, epoch = _nativeEpoch;
    if (s == null ||
        child == null ||
        loadingVisits ||
        !_settings.showProfileSchoolPassPill) return;
    final today = DateTime.now();
    loadingVisits = true;
    visitsError = null;
    notifyListeners();
    try {
      final fresh = s.isDemo
          ? DemoData.schoolVisits(today)
          : await _api.fetchSchoolVisits(s, child, today);
      if (epoch != _nativeEpoch || child.id != activeChild?.id) return;
      _visits = fresh;
      visitsAsOf = MeshDateUtils.toIsoDate(today);
      if (!s.isDemo) await _persistCache();
    } catch (_) {
      if (epoch == _nativeEpoch)
        visitsError = 'Не удалось обновить проходы в школу';
    } finally {
      if (epoch == _nativeEpoch) {
        loadingVisits = false;
        notifyListeners();
      }
    }
  }

  AppSettings _settings = const AppSettings();
  AuthSession? _session;
  StudentProfile? _profile;

  final _date = ValueNotifier(MeshDateUtils.dateOnly(DateTime.now()));
  DateTime get _selectedDate => _date.value;
  ValueListenable<DateTime> get dateChanges => _date;

  @override
  void dispose() {
    _date.dispose();
    super.dispose();
  }
  final _frogSchedule = ScheduleFreshness();
  int _frogDateSelection = 0;
  bool get _frogScheduleAllowed =>
      isAuthenticated && !isDemo && !isAppLocked &&
      signOut == SignOutState.idle &&
      _settings.frogPresence == FrogPresence.companion &&
      !_settings.frogLife.quiet;
  ScheduleFreshStamp? freshScheduleStamp(DateTime day) {
    if (!_frogScheduleAllowed ||
        MeshDateUtils.toIsoDate(day) != selectedIso) return null;
    return _frogSchedule.stamp(day, _frogDateSelection);
  }

  bool _isSelectedWeek(DateTime monday) =>
      MeshDateUtils.toIsoDate(monday) ==
      MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(_selectedDate));

  final Map<String, List<LessonItem>> _lessonsByDate = {};
  final Set<String> _loadedWeeks = {};
  final Set<String> _loadingWeeks = {};
  final Set<String> _prefetchingDays = {};
  List<HomeworkItem> _homeworks = [];
  bool _verifiedHomeworkWindow=false;
  bool get verifiedHomeworkWindow=>_verifiedHomeworkWindow;
  List<SubjectMarksSummary> _subjects = [];
  final Map<String, List<MealComplex>> _mealsByDate = {};
  MealBalance? _mealBalance;
  List<CustomEvent> _customEvents = [];
  OlympiadsSnapshot _olympiads = const OlympiadsSnapshot();
  List<TrackedOlympiad> _trackedOlympiads = [];
  List<TrackedOlympiad> _demoTrackedOlympiads = [];
  List<PinnedMaterial> _pinnedMaterials = [];
  List<PinnedMaterial> _demoPinnedMaterials = [];
  bool _isOlympiadsLoading = false;
  bool _isLoadingMoreCatalog = false;
  String? _olympiadsError;

  /// Ephemeral virtual marks keyed by `subjectId` (resets on logout / manual clear).
  final Map<int, List<VirtualMarkEntry>> _virtualMarks = {};

  bool _initialized = false;
  bool _isLoading = false;
  bool _isPreloadingCache = false;
  bool _isOfflineBanner = false;
  bool _authExpiredNotice = false;
  /// Deduplicates concurrent `/v2/token/refresh` calls (startup, resume, 401 retry).
  Future<bool>? _renewInFlight;
  int? _renewEpoch;
  int? _lastProactiveRenewalMs;
  int _lastSyncedAtMs = 0;
  int _cacheSizeBytes = 0;
  String? _scheduleError;
  String? _lastError;

  // App PIN & Android Biometric Lock state
  int pinLength = 4;
  bool _isPinEnabled = false;
  bool _isAppLocked = false;
  bool _isBiometricSupported = false;
  final _lifecycleClock=Stopwatch()..start();
  int? _pausedAtMs;
  bool _suppressLifecycleLock = false;

  // Notifications & Auto-updater state
  bool _osNotificationsGranted = false;
  int _scheduledRemindersCount = 0;
  UpdateCheckResult? _lastUpdateCheck;
  bool _updateAutoCheckRan = false;
  final DateTime Function() _updateCheckNow;
  final List<DateTime> _manualUpdateChecks = [];
  DateTime? _lastUpdateCheckStartedAt;
  Future<UpdateCheckResult>? _updateCheckInFlight;

  AppController({
    SettingsService? storage,
    MeshApiClient? api,
    AppUpdaterService? updater,
    DateTime Function()? updateCheckNow,
  })  : _storage = storage ?? SettingsService(),
        _api = api ?? MeshApiClient(),
        _updater = updater ?? AppUpdaterService(),
        _updateCheckNow = updateCheckNow ?? DateTime.now;

  bool get initialized => _initialized;
  bool get isLoading => _isLoading;
  bool get isPreloadingCache => _isPreloadingCache;
  bool get isOfflineBanner => _isOfflineBanner;
  bool get authExpiredNotice => _authExpiredNotice;
  String? get scheduleError => _scheduleError;
  String? get lastError => _lastError;

  // App lock getters
  bool get isPinEnabled => _isPinEnabled;
  bool get isAppLocked => _isPinEnabled && _isAppLocked && isAuthenticated;
  bool get isBiometricSupported => _isBiometricSupported;
  bool get canUseBiometricUnlock =>
      _isPinEnabled && _isBiometricSupported && _settings.biometricUnlockEnabled;

  // Notifications & updater getters
  bool get osNotificationsGranted => _osNotificationsGranted;
  int get scheduledRemindersCount => _scheduledRemindersCount;
  UpdateCheckResult? get lastUpdateCheck => _lastUpdateCheck;
  Duration get manualUpdateCheckCooldown =>
      _updateCheckCooldownAt(_updateCheckNow());
  bool get showUpdateRateLimitWarning {
    final cutoff = _updateCheckNow().subtract(const Duration(hours: 1));
    return _manualUpdateChecks.where((time) => time.isAfter(cutoff)).length >=
        30;
  }
  List<NavTabId> get activeNavTabs => _settings.navTabs;
  List<SchoolTileId> get activeSchoolTiles => _settings.schoolTiles;
  List<CustomEvent> get customEvents => List.unmodifiable(_customEvents);

  // Subject-scoped pinned reference materials
  List<PinnedMaterial> get pinnedMaterials {
    final owner=readerOwnerForSession(session);
    final source=isDemo ? _demoPinnedMaterials : _pinnedMaterials;
    return List.unmodifiable(source.where((p)=>p.readerOwnerHash.isEmpty || p.readerOwnerHash==owner));
  }

  List<PinnedMaterial> pinnedMaterialsForSubject(String subject) {
    final key = PinnedMaterial.normalizeSubjectKey(subject);
    if (key.isEmpty) return const [];
    return pinnedMaterials.where((m) => m.subjectKey == key).toList();
  }

  bool isAttachmentPinned({
    required String subject,
    required LessonAttachment attachment,
  }) {
    return findPinnedAttachment(subject: subject, attachment: attachment) !=
        null;
  }

  PinnedMaterial? findPinnedAttachment({
    required String subject,
    required LessonAttachment attachment,
  }) {
    final source = isDemo ? _demoPinnedMaterials : _pinnedMaterials;
    final format=readerAttachmentFormat(attachment.name);
    final owner=readerOwnerForSession(session);
    for (final m in source) {
      if(format!=null) {
        if(owner==null || m.readerOwnerHash!=owner || _readerPinFormat(m)!=format || _readerOwnedPin(m)==null) continue;
      } else if(_isReaderPin(m)) {
        continue;
      }
      if (m.matchesAttachment(
        subject: subject,
        attachmentUrl: attachment.url,
        attachmentTitle: attachment.name,
      )) {
        return m;
      }
    }
    return null;
  }

  /// Estimates average weekly lesson hours for [subject] from cached schedule
  /// (supports 1 hr / 2 weeks = 0.5, 1 hr/wk, 2 hrs/wk, 3+ hrs/wk).
  double? estimateWeeklyHours(String subject) {
    final targetKey = PinnedMaterial.normalizeSubjectKey(subject);
    if (targetKey.isEmpty || _lessonsByDate.isEmpty) return null;
    final weekTotalLessons = <String, int>{};
    final weekSubjectLessons = <String, int>{};
    _lessonsByDate.forEach((iso, lessons) {
      final dt = DateTime.tryParse(iso);
      if (dt == null) return;
      final mondayIso = MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(dt));
      for (final l in lessons) {
        if (l.isExtraEvent) continue;
        weekTotalLessons[mondayIso] = (weekTotalLessons[mondayIso] ?? 0) + 1;
        if (PinnedMaterial.normalizeSubjectKey(l.subjectName) == targetKey) {
          weekSubjectLessons[mondayIso] =
              (weekSubjectLessons[mondayIso] ?? 0) + 1;
        }
      }
    });
    // Consider only regular school weeks with >= 10 lessons to ignore holidays.
    final activeWeeks = weekTotalLessons.entries
        .where((e) => e.value >= 10)
        .map((e) => e.key)
        .toList();
    if (activeWeeks.isEmpty) return null;
    var sum = 0;
    for (final w in activeWeeks) {
      sum += weekSubjectLessons[w] ?? 0;
    }
    if (sum == 0) return null;
    return sum / activeWeeks.length;
  }

  // Olympiads & tracked olympiads getters
  OlympiadsSnapshot get olympiads => _olympiads;
  List<TrackedOlympiad> get trackedOlympiads =>
      List.unmodifiable(isDemo ? _demoTrackedOlympiads : _trackedOlympiads);
  List<TrackedOlympiad> get activeTrackedOlympiads {
    final list = trackedOlympiads.where((t) => t.isActive()).toList()
      ..sort((a, b) {
        final d = a.dateIso.compareTo(b.dateIso);
        return d != 0 ? d : a.startTime.compareTo(b.startTime);
      });
    return list;
  }

  bool get isOlympiadsLoading => _isOlympiadsLoading;
  bool get isLoadingMoreCatalog => _isLoadingMoreCatalog;
  String? get olympiadsError => _olympiadsError;
  bool get canLoadMoreOlympiadCatalog =>
      !isDemo &&
      _olympiads.contestsAvailable &&
      _olympiads.catalogContests.length < _olympiads.catalogTotal;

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
      _mealBalance != null ||
      _olympiads.hasAnyData;
  bool get isSessionStoredInKeystore => _storage.isSessionStoredInKeystore;

  AppSettings get settings => _settings;
  AuthSession? get session => _session;
  bool get isAuthenticated => _session != null && _session!.isAuthenticated;
  bool get isDemo => _session?.isDemo == true;

  StudentProfile? get profile => _profile;
  ChildAccount? get activeChild => _profile?.activeChild;
  DateTime get selectedDate => _selectedDate;
  String get selectedIso => MeshDateUtils.toIsoDate(_selectedDate);

  List<HomeworkItem> get homeworks => _homeworks;
  DateTime? _historyFrom;
  DateTime get homeworkHistoryFrom =>
      _historyFrom ??
      MeshDateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 2));

  Future<void> loadEarlierHomework() async {
    final s = _session, child = activeChild, epoch = _nativeEpoch;
    if (s == null || child == null || s.isDemo) return;
    final end = homeworkHistoryFrom.subtract(const Duration(days: 1));
    final start = end.subtract(const Duration(days: 27));
    final fetched = await _api.fetchHomeworks(s,
        studentId: child.id,
        from: MeshDateUtils.toIsoDate(start),
        to: MeshDateUtils.toIsoDate(end));
    if (epoch != _nativeEpoch) return;
    _historyFrom = start;
    _homeworks = _mergeHomework(fetched, _homeworks);
    notifyListeners();
    await _persistCache();
  }

  List<HomeworkItem> _mergeHomework(
          Iterable<HomeworkItem> older, Iterable<HomeworkItem> fresh) =>
      {
        for (final h in [...older, ...fresh])
          (h.id.isNotEmpty
              ? h.id
              : '${h.subjectId}/${h.dueDate}/${h.description}'): h
      }.values.toList();

  /// Counts ONLY current & upcoming incomplete assignments (today and forward) —
  /// never inflates the tab badge with old past-week homework.
  int get pendingHomeworksCount {
    return homeworks.where(HomeworkView(DateTime.now()).pending).length;
  }

  List<SubjectMarksSummary> get subjects => _subjects;
  MealBalance? get mealBalance => _mealBalance;

  Iterable<LessonItem> get cachedLessons =>
      _lessonsByDate.values.expand((day) => day);

  Map<String, List<String>> _dayOrders = {};
  String get dayOrderOwner =>
      isDemo ? 'demo' : '${_profile?.profileId}:${activeChild?.id}';
  List<String> orderForDay(String iso) =>
      _dayOrders['$dayOrderOwner/$iso'] ?? const [];
  Future<void> setDayOrder(String owner, String iso, List<String> keys) async {
    if (owner != dayOrderOwner || activeChild == null) return;
    final key = '$owner/$iso';
    final next = Map.of(_dayOrders)..remove(key);
    if (keys.isNotEmpty) next[key] = List.of(keys);
    if (next.length > 120) next.remove(next.keys.first);
    _dayOrders = next;
    notifyListeners();
    await _storage.saveDayOrders(next);
  }

  List<LessonItem> lessonsForDate(String isoDate) {
    final raw = _lessonsByDate[isoDate] ?? const [];
    if (raw.isEmpty) return const [];
    final hideAllExtras = !_settings.showMeshExtraEvents;
    final hiddenKeys = _settings.hiddenAfterSchoolKeys;
    if (!hideAllExtras && hiddenKeys.isEmpty) return raw;
    return raw.where((l) {
      if (!l.isExtraEvent) return true;
      if (hideAllExtras) return false;
      return !hiddenKeys.contains(l.hideSignature);
    }).toList();
  }

  /// Payload for the Xiaomi Band 10 quick-app (7 days starting today).
  Map<String, dynamic> buildWatchSchedulePayload({DateTime? now}) =>
      WatchScheduleExporter.build(
        now: now ?? DateTime.now(),
        lessonsForDate: lessonsForDate,
        homeworks: _homeworks,
      );

  static Future<Map<String, dynamic>?> backgroundWatchSchedule(
      AuthSession session, http.Client client) async {
    if (!session.isAuthenticated || session.isDemo || session.studentId <= 0 ||
        session.personGuid.isEmpty) return null;
    final ctrl = AppController(api: MeshApiClient(httpClient: client));
    try {
      if (await ctrl._storage.accountErasePending()) return null;
      ctrl._settings = await ctrl._storage.loadSettings();
      ctrl._session = session;
      final result = await ctrl.prepareWatchSchedule();
      // Keep the last complete watch copy if homework retrieval failed.
      return result?['homeworkPartial'] == true ? null : result;
    } finally {
      ctrl.dispose();
    }
  }

  // Ask the calendar for the exact interval, independently of diary navigation.
  Future<Map<String, dynamic>?> prepareWatchSchedule() async {
    final now = DateTime.now();
    final s = _session;
    final epoch = _nativeEpoch;
    final guid = _effectiveGuid;
    if (s == null || !s.isAuthenticated) return null;
    if (s.isDemo) return buildWatchSchedulePayload(now: now);
    if (guid.isEmpty) return null;
    final start = MeshDateUtils.dateOnly(now);
    final student = _effectiveStudentId;
    final from = MeshDateUtils.toIsoDate(start);
    final to = MeshDateUtils.toIsoDate(start.add(const Duration(days: 6)));
    try {
      final assignments = student <= 0 ? Future<List<HomeworkItem>?>.value(null) :
          _api.fetchHomeworks(s, studentId: student, from: from, to: to)
              .timeout(const Duration(seconds: 15))
              .then<List<HomeworkItem>?>((items) => items, onError: (_) => null);
      final events = await _api.fetchEvents(
        s,
        personGuid: guid,
        beginDate: from,
        endDate: to,
      ).timeout(const Duration(seconds: 25));
      final fresh = await assignments;
      if (epoch != _nativeEpoch || guid != _effectiveGuid ||
          _session?.token != s.token) return null;
      // An unexpectedly empty calendar must not wipe a populated watch.
      if (events.isEmpty) return null;
      final tasks = fresh ?? _homeworks;
      final byDay = <String, List<LessonItem>>{};
      for (final e in events) {
        if (e.date.compareTo(from) < 0 || e.date.compareTo(to) > 0) continue;
        if (e.isExtraEvent && (!_settings.showMeshExtraEvents ||
            _settings.hiddenAfterSchoolKeys.contains(e.hideSignature))) continue;
        byDay.putIfAbsent(e.date, () => []).add(e);
      }
      final pending = <LessonItem>[];
      for (final day in byDay.values) {
        final texts = WatchScheduleExporter.homeworkForDay(day, tasks);
        for (final l in day) {
          if (l.isCanceled || l.scheduleItemId.isEmpty || texts[l]!.isNotEmpty ||
              !const {'PLAN', 'AE', 'EC'}.contains(l.source)) continue;
          if (fresh == null || l.homeworkEntryId != null ||
              l.homeworkEntryStudentId != null || l.hwCountExecute + l.hwCountLearn > 0 ||
              tasks.any((h) => h.dueDate == l.date &&
                  ((h.subjectId > 0 && h.subjectId == l.subjectId) ||
                  h.subjectName.trim().toLowerCase() == l.subjectName.trim().toLowerCase()))) {
            pending.add(l);
          }
        }
      }
      final detailTimer = Stopwatch()..start();
      var partial = fresh == null;
      for (var i = 0; student > 0 && i < pending.length; i += 3) {
        if (detailTimer.elapsed >= const Duration(seconds: 9)) {
          partial = true;
          break;
        }
        if (epoch != _nativeEpoch || _session?.token != s.token) return null;
        await Future.wait(pending.skip(i).take(3).map((l) async {
          final rich = await _api.fetchLessonDetails(s, l, studentId: student,
              personGuid: guid, loadLrs: false)
              .timeout(const Duration(seconds: 4))
              .catchError((_) { partial = true; return l; });
          final day = byDay[l.date]!;
          if (rich.homeworkText.trim().isEmpty &&
              (l.homeworkEntryId != null || l.homeworkEntryStudentId != null ||
               l.hwCountExecute + l.hwCountLearn > 0)) partial = true;
          day[day.indexOf(l)] = rich;
        }));
      }
      if (epoch != _nativeEpoch || guid != _effectiveGuid ||
          _session?.token != s.token) return null;
      final payload = WatchScheduleExporter.build(now: now,
          lessonsForDate: (date) => byDay[date] ?? const [], homeworks: tasks);
      if (partial) payload['homeworkPartial'] = true;
      if ((payload['days'] as List).every((day) => (day['lessons'] as List).isEmpty)) {
        return null;
      }
      return payload;
    } catch (_) {
      return null;
    }
  }

  /// Silently refreshes the copy kept by the Android interconnect bridge, so
  /// the watch receives the latest data when it asks (`need_schedule`).
  String? get watchShareOwner {
    final s = _session;
    if (s == null || s.isDemo || !s.isAuthenticated || _isAppLocked ||
        _signOut != SignOutState.idle || s.profileId <= 0 || s.studentId <= 0 || s.personGuid.isEmpty) return null;
    return '${s.profileId}:${s.studentId}:${s.personGuid}';
  }

  Future<void> syncWatchCache() async {
    final owner = watchShareOwner;
    if (owner == null) return;
    final today = MeshDateUtils.dateOnly(DateTime.now());
    for (var i = 0; i < 7; i++) {
      final iso = MeshDateUtils.toIsoDate(today.add(Duration(days: i)));
      if (!_lessonsByDate.containsKey(iso)) return;
    }
    try {
      await NativeBridge.cacheWatchSchedule(
        jsonEncode(buildWatchSchedulePayload()), owner,
      );
    } catch (_) {}
  }

  /// Builds a fresh payload and pushes it to the watch via Android bridge.
  Future<Map<String, dynamic>> sendWatchSchedule(String owner, String node, int consentEpoch) async {
    final epoch = _nativeEpoch;
    if (owner != watchShareOwner || node.isEmpty || consentEpoch != _watchConsentEpoch) return {'ok': false, 'message': 'Профиль или браслет изменились'};
    final payload = await prepareWatchSchedule();
    if (payload == null || epoch != _nativeEpoch || owner != watchShareOwner || consentEpoch != _watchConsentEpoch) {
      return {'ok': false, 'message': 'Не удалось загрузить 7 дней. Проверь интернет и вход в МЭШ.'};
    }
    return NativeBridge.sendWatchSchedule(jsonEncode(payload), owner, node);
  }

  Future<Map<String, dynamic>> watchSyncStatus() =>
      NativeBridge.watchSyncStatus();

  List<CustomEvent> customEventsForDate(DateTime date) {
    final matches = _customEvents.where((e) => e.occursOn(date)).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return matches;
  }

  List<MealComplex> mealsForDate(String isoDate) =>
      _mealsByDate[isoDate] ?? const [];

  /// An empty unknown day is not evidence that the student is free.
  bool hasScheduleEvidence(DateTime day) =>
      _lessonsByDate.containsKey(MeshDateUtils.toIsoDate(day)) ||
      _loadedWeeks.contains(MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(day)));

  bool isWeekLoading(DateTime anchor) =>
      _loadingWeeks.contains(MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(anchor)));

  List<VirtualMarkEntry> virtualMarksFor(int subjectId) =>
      List.unmodifiable(_virtualMarks[subjectId] ?? const []);

  bool get hasAnyVirtualMarks =>
      _virtualMarks.values.any((list) => list.isNotEmpty);

  int get _effectiveStudentId {
    final p = _profile;
    if (p != null) return p.effectiveStudentId;
    final s = _session;
    if (s == null) return 0;
    return s.studentId > 0 ? s.studentId : s.profileId;
  }

  String get _effectiveGuid {
    return _profile?.effectiveGuid ?? _session?.personGuid ?? '';
  }

  Future<void> init() async {
    _settings = await _storage.loadSettings();
    if (await _storage.accountErasePending()) {
      await logout(); // Resume an interrupted wipe before reading either vault.
      if (_signOut == SignOutState.failed) {
        _initialized = true;
        notifyListeners();
        return;
      }
    }

    final localLists = await Future.wait<Object>([
      _storage.loadCustomEvents(),
      _storage.loadTrackedOlympiads(),
      _storage.loadPinnedMaterials(),
      _storage.loadDayOrders(),
    ]);
    _customEvents = localLists[0] as List<CustomEvent>;
    _trackedOlympiads = localLists[1] as List<TrackedOlympiad>;
    _pinnedMaterials = localLists[2] as List<PinnedMaterial>;
    _dayOrders = localLists[3] as Map<String, List<String>>;

    // Load security & OS status in parallel for instant startup
    final secResults = await Future.wait<Object?>([
      NativeBridge.hasAppPin(),
      NativeBridge.isBiometricAvailable(),
      NativeBridge.areNotificationsEnabled(),
      _storage.loadSession(),
    ]);
    _isPinEnabled = secResults[0] == true;
    if (_isPinEnabled) pinLength = await NativeBridge.pinLength();
    _isBiometricSupported = secResults[1] == true;
    _osNotificationsGranted = secResults[2] == true;
    _session = secResults[3] as AuthSession?;

    if (!_settings.offlineCacheEnabled || _session == null || _session!.isDemo) await _storage.clearCache();
    // Engage PIN lock immediately on cold start if a PIN is configured
    _isAppLocked = _isPinEnabled && (_session?.isAuthenticated == true);
    _syncWindowSecureFlag();

    if (_session != null && _session!.isAuthenticated) {
      if (_session!.isDemo) {
        _populateDemoData(_selectedDate);
      } else {
        if (_settings.offlineCacheEnabled) {
          final cache = await _storage.loadCache();
          if (cache.matchesSession(_session!)) {
            _profile = cache.profile;
            _nativeFeeds.addAll(cache.nativeFeeds);
            _visits = cache.visits;
            visitsAsOf = cache.visitsAsOf;
            _lessonsByDate.addAll(cache.lessonsByDate);
            _homeworks = cache.homeworks;
            _subjects = cache.subjects;
            _mealsByDate.addAll(cache.mealsByDate);
            _mealBalance = cache.mealBalance;
            _olympiads = cache.olympiads;
            _lastSyncedAtMs = cache.updatedAtMs;
            _cacheSizeBytes = cache.sizeBytes;
          }
        }
      }
    }

    _initialized = true;
    notifyListeners();

    unawaited(_syncEventNotifications());
    unawaited(_maybeAutoCheckForUpdates());
    if (_lessonsByDate.values.any((day) => day.isNotEmpty)) {
      unawaited(syncWatchCache());
    }

    if (_session != null && _session!.isAuthenticated && !_session!.isDemo) {
      unawaited(refreshAll());
    }
  }

  bool get screenshotProtectionEnabled => _settings.hideInRecents ||
      (_isPinEnabled && !_settings.allowScreenshotsWithPin);

  void _syncWindowSecureFlag() {
    if (_isAppLocked || _signOut != SignOutState.idle) {
      _invalidateReaderAttachmentAccess();
      _frogSchedule.invalidate();
      _watchConsentEpoch++;
      unawaited(NativeBridge.stopWatchSharing());
    }
    final shouldSecure = screenshotProtectionEnabled || _isAppLocked ||
        _signOut != SignOutState.idle;
    unawaited(NativeBridge.setSecureScreen(shouldSecure));
  }

  Future<void> updateSettings(AppSettings next) async {
    if (_signOut != SignOutState.idle) return;
    final passEnabled =
        !_settings.showProfileSchoolPassPill && next.showProfileSchoolPassPill;
    final foodToggledOn = !_settings.food.enabled && next.food.enabled;
    final secureChanged = _settings.hideInRecents != next.hideInRecents ||
        _settings.allowScreenshotsWithPin != next.allowScreenshotsWithPin;
    final notifChanged =
        _settings.notificationsEnabled != next.notificationsEnabled ||
        _settings.privateReminders != next.privateReminders ||
        _settings.showLockScreenNotificationText !=
            next.showLockScreenNotificationText;
    final forgetWebCookies =
        _settings.keepWebViewCookies && !next.keepWebViewCookies;
    final cacheDisabled =
        _settings.offlineCacheEnabled && !next.offlineCacheEnabled;
    final cacheEnabled =
        !_settings.offlineCacheEnabled && next.offlineCacheEnabled;
    if (_settings.frogPresence != next.frogPresence ||
        _settings.frogLife.quiet != next.frogLife.quiet) {
      _frogSchedule.invalidate();
    }
    _settings = next;
    notifyListeners();
    await _storage.saveSettings(next);
    if (forgetWebCookies) {
      await clearWebCookiesOnly();
    }
    if (secureChanged) {
      _syncWindowSecureFlag();
    }
    if (notifChanged) {
      unawaited(_syncEventNotifications());
    }
    if (cacheDisabled) {
      await clearOfflineCache();
    } else if (cacheEnabled && isAuthenticated && !isDemo) {
      unawaited(_persistCache(markSyncedNow: false));
    }
    if (passEnabled) unawaited(refreshSchoolVisits());
    if (foodToggledOn && isAuthenticated && !isDemo) {
      unawaited(_loadMealsForWeek(_selectedDate));
    }
  }

  // ---------------- BOTTOM BAR & AFTER-SCHOOL CUSTOMIZATION ----------------

  Future<void> setNavTabEnabled(NavTabId tab, bool enabled) async {
    if (tab == NavTabId.profile) return; // Always keep Settings reachable
    final current = List<NavTabId>.from(_settings.navTabs);
    if (enabled) {
      if (!current.contains(tab)) {
        // Insert just before Profile so Profile stays comfortably on the right
        final profIdx = current.indexOf(NavTabId.profile);
        if (profIdx >= 0) {
          current.insert(profIdx, tab);
        } else {
          current.add(tab);
        }
      }
    } else {
      if (current.length <= 2) return;
      current.remove(tab);
    }
    await updateSettings(_settings.copyWith(navTabs: current));
  }

  Future<void> moveNavTab(int index, int delta) async {
    final current = List<NavTabId>.from(_settings.navTabs);
    final target = index + delta;
    if (index < 0 ||
        index >= current.length ||
        target < 0 ||
        target >= current.length) {
      return;
    }
    final item = current.removeAt(index);
    current.insert(target, item);
    await updateSettings(_settings.copyWith(navTabs: current));
  }

  Future<void> applyNavPreset(List<NavTabId> preset) async {
    await updateSettings(_settings.copyWith(navTabs: preset));
  }

  Future<void> hideAfterSchoolLesson(LessonItem lesson) async {
    if (!lesson.isExtraEvent) return;
    final next = <String>{
      ..._settings.hiddenAfterSchoolKeys,
      lesson.hideSignature,
    }.toList();
    await updateSettings(_settings.copyWith(hiddenAfterSchoolKeys: next));
  }

  Future<void> restoreAllHiddenAfterSchoolLessons() async {
    await updateSettings(
      _settings.copyWith(
        hiddenAfterSchoolKeys: const [],
        showMeshExtraEvents: true,
      ),
    );
  }

  // ---------------- PERSONAL EVENTS & NOTIFICATIONS ----------------

  Future<void> saveCustomEvent(CustomEvent event) async {
    final next = List<CustomEvent>.from(_customEvents);
    final idx = next.indexWhere((e) => e.id == event.id);
    if (idx >= 0) {
      next[idx] = event;
    } else {
      next.add(event);
    }
    _customEvents = next;
    notifyListeners();
    await _storage.saveCustomEvents(next);

    if (event.reminderEnabled && _settings.notificationsEnabled) {
      if (!_osNotificationsGranted) {
        await requestNotificationPermission();
      }
    }
    await _syncEventNotifications();
  }

  Future<void> deleteCustomEvent(String eventId) async {
    _customEvents = _customEvents.where((e) => e.id != eventId).toList();
    notifyListeners();
    await _storage.saveCustomEvents(_customEvents);
    await _syncEventNotifications();
  }

  Future<void> skipCustomEventOccurrence(String eventId, String dateIso) async {
    final idx = _customEvents.indexWhere((e) => e.id == eventId);
    if (idx < 0) return;
    final target = _customEvents[idx];
    if (!target.isRecurring) {
      await deleteCustomEvent(eventId);
      return;
    }
    final nextExcluded = <String>{...target.excludedDates, dateIso}.toList()
      ..sort();
    await saveCustomEvent(target.copyWith(excludedDates: nextExcluded));
  }

  Future<void> toggleCustomEventEnabled(String eventId, bool enabled) async {
    final idx = _customEvents.indexWhere((e) => e.id == eventId);
    if (idx < 0) return;
    await saveCustomEvent(_customEvents[idx].copyWith(enabled: enabled));
  }

  Future<bool> requestNotificationPermission() async {
    _suppressLifecycleLock = true;
    try {
      final granted = await NativeBridge.requestNotificationPermission();
      _osNotificationsGranted = granted;
      notifyListeners();
      if (granted) {
        await _syncEventNotifications();
      }
      return granted;
    } finally {
      _suppressLifecycleLock = false;
    }
  }

  Future<void> refreshNotificationPermission() async {
    _osNotificationsGranted = await NativeBridge.areNotificationsEnabled();
    notifyListeners();
  }

  Future<bool> sendTestNotification() async {
    if (!_osNotificationsGranted) {
      final ok = await requestNotificationPermission();
      if (!ok) return false;
    }
    return NativeBridge.showTestNotification();
  }

  Future<void> _syncEventNotifications() async {
    if (_signOut != SignOutState.idle) return;
    unawaited(NativeBridge.setLockScreenNotificationText(
      _settings.showLockScreenNotificationText,
    ));
    if (!_settings.notificationsEnabled ||
        (_customEvents.isEmpty && _trackedOlympiads.isEmpty)) {
      _scheduledRemindersCount = 0;
      await NativeBridge.cancelAllNotifications();
      notifyListeners();
      return;
    }
    final eventPayloads =
        CustomEvent.buildUpcomingReminders(_customEvents, maxTotal: 50);
    final olympiadPayloads = TrackedOlympiad.buildUpcomingReminders(
      _trackedOlympiads,
      maxTotal: 35,
    );
    final byId = <int, ScheduledNotifPayload>{
      for (final p in eventPayloads) p.id: p,
      for (final p in olympiadPayloads) p.id: p,
    };
    final merged = byId.values.toList()
      ..sort((a, b) => a.triggerAtMs.compareTo(b.triggerAtMs));
    final capped = merged.length > 80 ? merged.sublist(0, 80) : merged;
    if (capped.isEmpty) {
      _scheduledRemindersCount = 0;
      await NativeBridge.cancelAllNotifications();
      notifyListeners();
      return;
    }
    _scheduledRemindersCount = capped.length;
    await NativeBridge.scheduleNotifications(_settings.privateReminders ? [for(final p in capped)
      ScheduledNotifPayload(id:p.id,triggerAtMs:p.triggerAtMs,title:'Напоминание МЭШап',body:'Откройте дневник, чтобы посмотреть подробности.')]:capped);
    notifyListeners();
  }

  // ---------------- OLYMPIADS & PERSONAL OLYMPIAD TRACKER ----------------

  TrackedOlympiad? trackedForMeshContest(String contestId) {
    if (contestId.isEmpty) return null;
    for (final t in trackedOlympiads) {
      if (t.meshContestId == contestId) return t;
    }
    return null;
  }

  bool isMeshContestTracked(String contestId) =>
      trackedForMeshContest(contestId) != null;

  Future<void> saveTrackedOlympiad(TrackedOlympiad item) async {
    if (isDemo) {
      final next = List<TrackedOlympiad>.from(_demoTrackedOlympiads);
      final idx = next.indexWhere((e) => e.id == item.id);
      if (idx >= 0) {
        next[idx] = item;
      } else {
        next.add(item);
      }
      _demoTrackedOlympiads = next;
      notifyListeners();
      return;
    }

    final next = List<TrackedOlympiad>.from(_trackedOlympiads);
    final idx = next.indexWhere((e) => e.id == item.id);
    if (idx >= 0) {
      next[idx] = item;
    } else {
      next.add(item);
    }
    _trackedOlympiads = next;
    notifyListeners();
    await _storage.saveTrackedOlympiads(next);

    if (item.reminderEnabled &&
        !item.completed &&
        _settings.notificationsEnabled &&
        !_osNotificationsGranted) {
      await requestNotificationPermission();
    }
    await _syncEventNotifications();
  }

  Future<void> deleteTrackedOlympiad(String id) async {
    if (isDemo) {
      _demoTrackedOlympiads =
          _demoTrackedOlympiads.where((e) => e.id != id).toList();
      notifyListeners();
      return;
    }
    _trackedOlympiads = _trackedOlympiads.where((e) => e.id != id).toList();
    notifyListeners();
    await _storage.saveTrackedOlympiads(_trackedOlympiads);
    await _syncEventNotifications();
  }

  Future<void> toggleTrackedOlympiadCompleted(
    String id,
    bool completed,
  ) async {
    final source = isDemo ? _demoTrackedOlympiads : _trackedOlympiads;
    final idx = source.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    await saveTrackedOlympiad(source[idx].copyWith(completed: completed));
  }

  Future<int> Function(List<PortfolioOlympiadEvent>)
      olympiadWebImportForCurrentProfile() {
    final session = _session;
    final guid = _effectiveGuid;
    final epoch = _nativeEpoch;
    return (events) async {
      if (session == null || session.isDemo || guid.isEmpty ||
          _session?.token != session.token || guid != _effectiveGuid ||
          epoch != _nativeEpoch) return 0;
      final merged = [..._olympiads.portfolioEvents];
      var changed = 0;
      for (final event in events) {
        final index = merged.indexWhere((item) => item.matchesWebResult(event));
        if (index < 0) {
          merged.add(event);
        } else {
          final current = merged[index];
          if (!current.isWebResult &&
              (current.effectiveScore != null || event.effectiveScore == null)) continue;
          if (current.isWebResult && current.name == event.name &&
              current.score == event.score && current.maxScore == event.maxScore &&
              current.resultText == event.resultText && current.resultUrl == event.resultUrl &&
              current.startDate == event.startDate) continue;
          if (!current.id.startsWith('mesh-web:')) {
            final enriched = current.toJson()
              ..['score'] = event.score
              ..['maxScore'] = event.maxScore ?? current.maxScore
              ..['importedWebScore'] = true;
            merged[index] = PortfolioOlympiadEvent.fromJson(enriched);
            changed++;
            continue;
          }
          merged[index] = event;
        }
        changed++;
      }
      if (changed > 0) {
        final before = _olympiads;
        _olympiads = _olympiads.copyWith(portfolioEvents: merged);
        _notifyOlympiadScores(before);
        notifyListeners();
        await _persistCache();
      }
      return changed;
    };
  }

  String get _scoreWatchPrefix => '$_effectiveGuid:';

  Set<String> get _watchedOlympiadScores => _effectiveGuid.isEmpty
      ? const {}
      : {
          for (final key in _settings.olympiadScoreWatchKeys)
            if (key.startsWith(_scoreWatchPrefix))
              key.substring(_scoreWatchPrefix.length),
        };

  bool watchesOlympiadScore(String contestId) =>
      _watchedOlympiadScores.contains(contestId);

  Future<bool> toggleOlympiadScoreWatch(String contestId) async {
    if (isDemo ||
        _effectiveGuid.isEmpty ||
        !OlympiadParsing.isSafePathSegmentId(contestId)) return false;
    final key = '$_scoreWatchPrefix$contestId';
    final watching = watchesOlympiadScore(contestId);
    final epoch = _nativeEpoch;
    if (!watching) {
      if (!_settings.notificationsEnabled) return false;
      if (!_osNotificationsGranted && !await requestNotificationPermission()) {
        return false;
      }
    }
    if (_nativeEpoch != epoch || key != '$_scoreWatchPrefix$contestId') {
      return false;
    }
    final keys = _settings.olympiadScoreWatchKeys.toSet();
    if (watching) {
      keys.remove(key);
    } else {
      keys.add(key);
    }
    await updateSettings(_settings.copyWith(olympiadScoreWatchKeys: keys.toList()));
    return true;
  }

  Set<String> get _plannedOlympiadIds =>
      trackedOlympiads.map((item) => item.meshContestId).whereType<String>().toSet();

  void _notifyOlympiadScores(OlympiadsSnapshot before) {
    if (!_osNotificationsGranted || !_settings.notificationsEnabled) return;
    if (scoreChanges(
          before,
          _olympiads,
          _settings.olympiadScoreAlerts,
          _plannedOlympiadIds,
          watched: _watchedOlympiadScores,
        ) > 0) {
      unawaited(NativeBridge.showTestNotification(
        title: 'МЭШап · Олимпиады',
        body: 'Появились или обновились баллы. Открой «Олимпиады → Результаты».',
      ));
    }
  }

  Future<void> refreshOlympiads({bool silent = false}) async {
    final s = _session;
    if (s == null || !s.isAuthenticated) return;
    if (s.isDemo) {
      _olympiads = DemoData.olympiadsSnapshot(_selectedDate);
      notifyListeners();
      return;
    }
    if (_isOlympiadsLoading || _isLoadingMoreCatalog) return;

    _isOlympiadsLoading = true;
    if (!silent) {
      _olympiadsError = null;
      notifyListeners();
    }

    final epoch = _nativeEpoch;
    try {
      final guid = _effectiveGuid;
      final fresh = await _api.fetchOlympiadsSnapshot(
        s,
        personGuid: guid,
        previous: _olympiads,
        scoreWatchIds: {
          ..._watchedOlympiadScores,
          if (_settings.olympiadScoreAlerts == 3) ..._plannedOlympiadIds,
        },
      );
      if (epoch != _nativeEpoch || _session?.token != s.token) return;
      final before = _olympiads;
      final merged = [...fresh.portfolioEvents];
      for (final event in _olympiads.portfolioEvents.where((e) => e.isWebResult)) {
        final index = merged.indexWhere((item) => item.matchesWebResult(event));
        if (index < 0) {
          merged.add(event);
        } else if (merged[index].effectiveScore == null && event.effectiveScore != null) {
          final native = merged[index];
          merged[index] = PortfolioOlympiadEvent.fromJson(native.toJson()
            ..['score'] = event.effectiveScore
            ..['maxScore'] = event.effectiveMaxScore ?? native.maxScore
            ..['importedWebScore'] = true);
        }
      }
      _olympiads = fresh.copyWith(portfolioEvents: merged);
      _notifyOlympiadScores(before);
      if (!fresh.contestsAvailable &&
          !fresh.portfolioAvailable &&
          !fresh.hasAnyData) {
        _olympiadsError = _isOfflineBanner
            ? 'Нет подключения к интернету — данные олимпиад ещё не сохранены в кэше.'
            : 'Сервис олимпиад МЭШ временно не ответил. Потяните вниз для повтора.';
      } else {
        _olympiadsError = null;
      }
      unawaited(_persistCache());
    } catch (_) {
      if (!silent && !_olympiads.hasAnyData) {
        _olympiadsError =
            'Не удалось обновить олимпиады МЭШ. Проверьте подключение к сети.';
      }
    } finally {
      if (epoch == _nativeEpoch) {
        _isOlympiadsLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreOlympiadCatalog() async {
    final s = _session;
    if (s == null ||
        s.isDemo ||
        _isLoadingMoreCatalog ||
        _isOlympiadsLoading ||
        !canLoadMoreOlympiadCatalog) {
      return;
    }

    final epoch = _nativeEpoch;
    _isLoadingMoreCatalog = true;
    notifyListeners();
    try {
      final nextPage = _olympiads.catalogPage + 1;
      final res = await _api.fetchContestsOverview(
        s,
        pageNumber: nextPage,
        pageSize: 10,
      );
      if (epoch != _nativeEpoch || _session?.token != s.token) return;
      if (res.ok && res.items.isNotEmpty) {
        final seen = <String>{
          for (final c in _olympiads.catalogContests) c.contestId,
        };
        final appended = <OlympiadContestItem>[
          ..._olympiads.catalogContests,
          for (final c in res.items)
            if (seen.add(c.contestId)) c,
        ];
        _olympiads = _olympiads.copyWith(
          catalogContests: appended,
          catalogPage: nextPage,
          catalogTotal: appended.length > _olympiads.catalogContests.length &&
                  res.total >= appended.length
              ? res.total
              : appended.length,
        );
        unawaited(_persistCache());
      } else if (res.ok && res.items.isEmpty) {
        _olympiads = _olympiads.copyWith(
          catalogTotal: _olympiads.catalogContests.length,
        );
      } else {
        _olympiadsError = 'Не удалось загрузить следующую страницу каталога';
      }
    } catch (_) {
      if (epoch == _nativeEpoch)
        _olympiadsError = 'Не удалось загрузить следующую страницу каталога';
    } finally {
      if (epoch == _nativeEpoch) {
        _isLoadingMoreCatalog = false;
        notifyListeners();
      }
    }
  }

  Future<bool> refreshContestRegistrations(
      Iterable<OlympiadContestItem> catalog) async {
    final s = _session, epoch = _nativeEpoch;
    if (s == null || s.isDemo) return true;
    final rows = catalog.where((c) => c.isMeshContest).toList();
    final updates = <String, OlympiadContestItem?>{};
    var complete = true;
    for (var i = 0; i < rows.length; i += 4) {
      if (epoch != _nativeEpoch) return false;
      await Future.wait(rows.skip(i).take(4).map((c) async {
        try {
          updates[c.contestId] = await _api.isContestRegistered(s, c.contestId)
              ? c.copyWith(isMyContest: true)
              : null;
        } catch (_) {
          complete = false;
        }
      }));
    }
    if (epoch != _nativeEpoch || _session?.token != s.token) return false;
    final merged = {for (final c in _olympiads.myContests) c.contestId: c};
    for (final e in updates.entries) {
      if (e.value == null) {
        merged.remove(e.key);
      } else {
        merged[e.key] = e.value!;
      }
    }
    _olympiads = _olympiads.copyWith(myContests: merged.values.toList());
    notifyListeners();
    await _persistCache();
    return complete;
  }

  Future<OlympiadContestDetail?> loadContestDetail(
    String contestId, {
    bool force = false,
  }) async {
    if (contestId.isEmpty || !OlympiadParsing.isSafePathSegmentId(contestId)) {
      return null;
    }
    final epoch = _nativeEpoch;
    final cached = _olympiads.cachedDetails[contestId];
    final s = _session;
    if (s == null || !s.isAuthenticated) return cached;
    if (s.isDemo) return cached;
    if (!force && cached != null) {
      final ageMs = DateTime.now().millisecondsSinceEpoch - cached.loadedAtMs;
      if (ageMs < 5 * 60 * 1000) return cached;
    }

    try {
      final detail = await _api.fetchContestDetail(s, contestId);
      if (epoch != _nativeEpoch || _session?.token != s.token) return null;
      if (detail.resultUnavailable && cached?.result != null) return cached;
      final before = _olympiads;
      _olympiads = _olympiads.withCachedDetail(detail);
      _notifyOlympiadScores(before);
      notifyListeners();
      unawaited(_persistCache());
      return detail;
    } catch (_) {
      return epoch == _nativeEpoch && _session?.token == s.token
          ? cached
          : null;
    }
  }

  Future<void> prepareMeshWebSession() async {
    final s = _session;
    if (s == null || s.isDemo || s.token.isEmpty) return;
    await NativeBridge.syncSessionCookies(
      token: s.token,
      cookieHeader: s.cookieHeader,
    );
  }

  Future<String?> resolveOlympiadDetailsLink({
    required String contestId,
    required String resultId,
    String detailsUrl = '',
  }) async {
    final s = _session;
    if (s == null) return null;
    if (s.isDemo) {
      final clean = OlympiadParsing.sanitizeHttpUrl(detailsUrl);
      return clean.isNotEmpty ? clean : 'https://всош.цпм.рф';
    }
    try {
      final resolved = await _api.resolveContestResultDetailsUrl(
        s,
        contestId: contestId,
        resultId: resultId,
        detailsUrl: detailsUrl,
      );
      if (resolved != null && resolved.isNotEmpty) return resolved;
    } catch (_) {}
    return null;
  }

  // ---------------- SECURE APP PIN & ANDROID BIOMETRICS ----------------

  Future<bool> setupOrChangePin(String newPin) async {
    final saved = await NativeBridge.setAppPin(newPin);
    if (!saved) return false;
    pinLength = newPin.length;
    _isPinEnabled = true;
    _isAppLocked = false;
    _isBiometricSupported = await NativeBridge.isBiometricAvailable();
    _syncWindowSecureFlag();
    notifyListeners();
    return true;
  }

  Future<bool> disablePin() async {
    try {
      await NativeBridge.clearAppPin();
    } catch (_) {
      return false;
    }
    _isPinEnabled = false;
    _isAppLocked = false;
    _pausedAtMs = null;
    if (_settings.biometricUnlockEnabled) {
      _settings = _settings.copyWith(biometricUnlockEnabled: false);
      await _storage.saveSettings(_settings);
    }
    _syncWindowSecureFlag();
    notifyListeners();
    return true;
  }

  Future<PinVerifyResult> verifyPin(
    String pin, {
    bool unlockOnSuccess = false,
  }) async {
    final res = await NativeBridge.verifyAppPin(pin);
    if (res.ok && unlockOnSuccess) {
      _isAppLocked = false;
      _syncWindowSecureFlag();
      _pausedAtMs = null;
      notifyListeners();
    }
    return res;
  }

  Future<int> getPinLockoutSeconds() => NativeBridge.getPinLockoutSec();

  Future<bool> unlockWithBiometric() async {
    if (!canUseBiometricUnlock) return false;
    _suppressLifecycleLock = true;
    try {
      final ok = await NativeBridge.authenticateBiometric(
        title: 'Вход в МЭШап',
        subtitle: 'Подтвердите отпечаток пальца для разблокировки',
        negativeText: 'Ввести ПИН-код',
      );
      if (ok) {
        _isAppLocked = false;
        _syncWindowSecureFlag();
        _pausedAtMs = null;
        notifyListeners();
      }
      return ok;
    } finally {
      _suppressLifecycleLock = false;
    }
  }

  Future<bool> toggleBiometricUnlock(bool enable) async {
    if (!_isPinEnabled) return false;
    if (!enable) {
      await updateSettings(_settings.copyWith(biometricUnlockEnabled: false));
      return true;
    }
    final avail = await NativeBridge.isBiometricAvailable();
    _isBiometricSupported = avail;
    if (!avail) {
      notifyListeners();
      return false;
    }
    _suppressLifecycleLock = true;
    try {
      final verified = await NativeBridge.authenticateBiometric(
        title: 'Подключение отпечатка пальца',
        subtitle: 'Приложите палец, чтобы включить вход по биометрии',
        negativeText: 'Отмена',
      );
      if (verified) {
        await updateSettings(_settings.copyWith(biometricUnlockEnabled: true));
      }
      return verified;
    } finally {
      _suppressLifecycleLock = false;
    }
  }

  void lockAppNow() {
    if (!_isPinEnabled || !isAuthenticated) return;
    _isAppLocked = true;
    _syncWindowSecureFlag();
    notifyListeners();
  }

  void handleLifecyclePaused() {
    if (!_isPinEnabled || !isAuthenticated || _suppressLifecycleLock) return;
    _pausedAtMs ??= _lifecycleClock.elapsedMilliseconds;
    if (_settings.autoLockSeconds <= 0 && !_isAppLocked) {
      _isAppLocked = true;
      _syncWindowSecureFlag();
      notifyListeners();
    }
  }

  void handleLifecycleResumed() {
    unawaited(refreshNotificationPermission().then((_) async {
      if (isAuthenticated && !isDemo && _settings.notificationsEnabled &&
          (_settings.olympiadScoreAlerts > 0 || _watchedOlympiadScores.isNotEmpty) &&
          DateTime.now().millisecondsSinceEpoch - _olympiads.syncedAtMs >= 300000) {
        await refreshOlympiads(silent: true);
      }
    }));
    // Returning to the app is a cheap moment to top up a nearly expired token,
    // so the 2-day MESH session does not lapse while the app sits in the background.
    if (isAuthenticated && !isDemo) unawaited(renewSessionToken());
    if (!_isPinEnabled || !isAuthenticated || _suppressLifecycleLock) return;
    final paused = _pausedAtMs;
    _pausedAtMs = null;
    if (paused == null || _isAppLocked) return;
    final elapsedSec =
        (_lifecycleClock.elapsedMilliseconds - paused) ~/ 1000;
    if (elapsedSec >= _settings.autoLockSeconds) {
      _isAppLocked = true;
      _syncWindowSecureFlag();
      notifyListeners();
    }
  }

  /// Safe PIN recovery: wipes PIN AND completely logs out (erases encrypted
  /// mos.ru token, cookies, and offline cache) so no stranger can bypass PIN.
  Future<void> forgotPinResetAll() async {
    await logout(); // Wipe the session before removing its unlock barrier.
  }

  // ---------------- GITHUB RELEASES AUTO-UPDATER ----------------

  /// Silent one-shot availability check on cold start (best effort; result is
  /// surfaced on Profile → Обновления приложения, zero UI blockers).
  Future<void> _maybeAutoCheckForUpdates() async {
    if (_updateAutoCheckRan || !_settings.autoCheckUpdates) return;
    if (_session != null && _session!.isDemo) return; // demo — не ходим в сеть.
    _updateAutoCheckRan = true;
    try {
      await checkForAppUpdates();
    } catch (_) {
      // Network/parse problems must never disturb startup.
    }
  }

  Duration _updateCheckCooldownAt(DateTime now) {
    final startedAt = _lastUpdateCheckStartedAt;
    if (startedAt == null) return Duration.zero;
    final remaining = startedAt.add(const Duration(seconds: 10)).difference(now);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<UpdateCheckResult>? checkForAppUpdatesManually() {
    final now = _updateCheckNow();
    if (_updateCheckInFlight != null ||
        _updateCheckCooldownAt(now) > Duration.zero) {
      return null;
    }

    final cutoff = now.subtract(const Duration(hours: 1));
    _manualUpdateChecks.removeWhere((time) => !time.isAfter(cutoff));
    _manualUpdateChecks.add(now);
    return checkForAppUpdates();
  }

  Future<UpdateCheckResult> checkForAppUpdates() {
    final inFlight = _updateCheckInFlight;
    if (inFlight != null) return inFlight;

    _lastUpdateCheckStartedAt = _updateCheckNow();
    return _updateCheckInFlight = _performAppUpdateCheck().whenComplete(() {
      _updateCheckInFlight = null;
    });
  }

  Future<UpdateCheckResult> _performAppUpdateCheck() async {
    final res = await _updater.checkForUpdates(
      channel: _settings.updateChannel,
    );
    _lastUpdateCheck = res;
    notifyListeners();
    return res;
  }

  Future<void> resetInterfaceSettings() async {
    await updateSettings(_settings.resetInterfaceDefaults());
  }

  Future<void> resetAllSettings() async {
    await updateSettings(const AppSettings());
  }

  Future<void> clearOfflineCache() async {
    _resetNativeData();
    await _storage.clearCache();
    _cacheSizeBytes = 0;
    notifyListeners();
  }

  Future<T> withWebView<T>(Future<T> Function() open) async {
    final epoch = _nativeEpoch;
    if (!_settings.keepWebViewCookies) {
      // Clear any cookies left by process death before opening a fresh WebView.
      await clearWebCookiesOnly();
    }
    if (epoch != _nativeEpoch || _signOut != SignOutState.idle) {
      throw StateError('Сессия изменилась');
    }
    try {
      return await open();
    } finally {
      if (epoch == _nativeEpoch &&
          _signOut == SignOutState.idle &&
          !_settings.keepWebViewCookies) {
        await clearWebCookiesOnly();
      }
    }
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
      await refreshOlympiads(silent: true);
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
    if (_signOut != SignOutState.idle) return;
    _resetNativeData();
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
    final now = DateTime.now();
    _lastSyncedAtMs = now.millisecondsSinceEpoch;
    _visits = DemoData.schoolVisits(now);
    visitsAsOf = MeshDateUtils.toIsoDate(now);
    _lessonsByDate
      ..clear()
      ..addAll(DemoData.weekLessons(anchor));
    _homeworks = DemoData.homeworks();_verifiedHomeworkWindow=true;
    _subjects = DemoData.subjects();
    _mealsByDate
      ..clear()
      ..addAll(DemoData.weekMeals(anchor));
    _mealBalance = DemoData.balance();
    _olympiads = DemoData.olympiadsSnapshot(anchor);
    if (_demoTrackedOlympiads.isEmpty) {
      _demoTrackedOlympiads = DemoData.trackedOlympiads(anchor);
    }
    if (_demoPinnedMaterials.isEmpty) {
      _demoPinnedMaterials = DemoData.pinnedMaterials();
    }
    _olympiadsError = null;
    _loadedWeeks.add(MeshDateUtils.toIsoDate(MeshDateUtils.mondayOf(anchor)));
  }

  Future<void> loginWithSession(AuthSession newSession) async {
    if (_signOut != SignOutState.idle) return;
    final journal = AppDiagnostics.instance;
    journal.record(DiagnosticEvent.loginStarted);
    var epoch = _nativeEpoch;
    _isLoading = true;
    _lastError = null;
    _scheduleError = null;
    _authExpiredNotice = false;
    _isOfflineBanner = false;
    notifyListeners();

    try {
      final prof = await _api.fetchProfile(newSession);
      if (epoch != _nativeEpoch) return;
      final enriched = newSession.copyWith(
        profileId: prof.profileId > 0 ? prof.profileId : newSession.profileId,
        role: prof.role,
        studentId: prof.effectiveStudentId,
        personGuid: prof.effectiveGuid,
      );
      _clearChildDiary();
      epoch = _nativeEpoch;
      _session = enriched;
      _profile = prof;
      await _storage.clearCache();
      if (epoch != _nativeEpoch) return;
      await _storage.saveSession(enriched);
      if (epoch != _nativeEpoch) return;
      journal.record(DiagnosticEvent.loginReady);
      notifyListeners();

      await refreshAll(skipProfileReload: true);
    } catch (e) {
      journal.record(DiagnosticEvent.loginFailed);
      _isLoading = false;
      _lastError = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> logout() async {
    if (_signOut == SignOutState.erasing) return;
    _signOut = SignOutState.erasing;
    _settings = _settings.withoutAccountData();
    _syncWindowSecureFlag();
    _clearChildDiary();
    _session = null;
    _profile = null;
    _customEvents = [];
    _trackedOlympiads = [];
    _demoTrackedOlympiads = [];
    _demoPinnedMaterials = [];
    _pinnedMaterials = [];
    _dayOrders = {};
    _scheduledRemindersCount = 0;
    _authExpiredNotice = false;
    _isOfflineBanner = false;
    _isAppLocked = false;
    _pausedAtMs = null;
    _lastSyncedAtMs = 0;
    _cacheSizeBytes = 0;
    _scheduleError = null;
    _lastError = null;
    notifyListeners();

    try {
      await _storage.eraseLocalAccount();
      _isPinEnabled = false;
      _signOut = SignOutState.idle;
      _syncWindowSecureFlag();
      AppDiagnostics.instance.record(DiagnosticEvent.logoutFinished);
    } catch (_) {
      // Stay signed out in memory, do not open login or a previous route.
      _signOut = SignOutState.failed;
      AppDiagnostics.instance.record(DiagnosticEvent.logoutFailed);
    }
    notifyListeners();
  }

  Future<void> selectChild(int index) async {
    final p = _profile;
    if (p == null || index < 0 || index >= p.children.length) return;
    if (index == p.selectedChildIndex) return;
    _clearChildDiary();
    final epoch = _nativeEpoch;
    _profile = p.copyWith(selectedChildIndex: index);
    final child = _profile!.activeChild;
    _session = _session?.copyWith(
        studentId: child?.id ?? 0, personGuid: child?.contingentGuid ?? '');
    notifyListeners();
    await _storage.clearCache();
    if (epoch != _nativeEpoch) return;
    await _storage.saveSession(_session);
    if (epoch != _nativeEpoch) return;
    await refreshAll(skipProfileReload: true);
  }

  Future<void> selectDate(DateTime date) async {
    final target = MeshDateUtils.dateOnly(date);
    // A cached day only changes the calendar and school menu.
    if (target != _selectedDate) _frogDateSelection++;
    _date.value = target;
    final nextIso = selectedIso;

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

  /// Renews an expiring token or retries once when the diary rejects it.
  Future<bool> renewSessionToken({bool force = false}) {
    final session = _session;
    if (session == null || session.isDemo || session.token.isEmpty) {
      return Future.value(false);
    }
    final epoch = _nativeEpoch;
    final pending = _renewInFlight;
    if (pending != null && _renewEpoch == epoch) return pending;
    final now = _lifecycleClock.elapsedMilliseconds;
    if (!force) {
      final expiry = session.jwtExpiry;
      if (expiry == null ||
          expiry.difference(DateTime.now()) >= const Duration(hours: 12)) {
        return Future.value(false);
      }
      if (_renewEpoch == epoch && _lastProactiveRenewalMs != null &&
          now - _lastProactiveRenewalMs! < const Duration(minutes: 1).inMilliseconds) {
        return Future.value(false);
      }
      _lastProactiveRenewalMs = now;
    }
    _renewEpoch = epoch;
    final future = _renewSessionToken(session, epoch);
    _renewInFlight = future;
    return future.whenComplete(() {
      if (identical(_renewInFlight, future)) _renewInFlight = null;
    });
  }

  Future<bool> _renewSessionToken(AuthSession session, int epoch) async {
    final renewed = await _api.refreshSessionToken(session);
    final current = _session;
    if (renewed == null || current == null || epoch != _nativeEpoch ||
        current.token != session.token) {
      return false;
    }
    // A profile request may have filled in metadata while renewal was in flight.
    final updated = current.copyWith(
      token: renewed.token,
      cookieHeader: renewed.cookieHeader,
      savedAtMs: renewed.savedAtMs,
    );
    _session = updated;
    try {
      await _storage.saveSession(updated);
    } catch (_) {
      // The fresh session remains available in memory if persistence failed.
    }
    if (epoch != _nativeEpoch || _session?.token != updated.token) return false;
    _authExpiredNotice = false;
    notifyListeners();
    return true;
  }

  Future<bool> _recoverFromUnauthorized(AuthSession rejected, int epoch) async {
    if (epoch != _nativeEpoch || _session == null) return false;
    if (_session!.token != rejected.token) return true;
    if (await renewSessionToken(force: true)) return epoch == _nativeEpoch;
    final current = _session;
    if (current == null || epoch != _nativeEpoch) return false;
    if (current.token != rejected.token) return true;
    final alive = await _api.verifySessionAlive(current);
    if (!alive && epoch == _nativeEpoch && _session?.token == current.token) {
      _authExpiredNotice = true;
      notifyListeners();
    }
    return false;
  }

  Future<void> refreshAll({bool skipProfileReload = false}) =>
      _refreshAll(skipProfileReload: skipProfileReload, allowAuthRetry: true);

  Future<void> _refreshAll({
    required bool skipProfileReload,
    required bool allowAuthRetry,
  }) async {
    final loaded = _session;
    if (loaded == null || !loaded.isAuthenticated) return;
    if (loaded.isDemo) {
      _populateDemoData(_selectedDate);
      notifyListeners();
      return;
    }

    // Renew a nearly expired token first, so this sync does not run into a 401.
    final loadedEpoch = _nativeEpoch;
    if (allowAuthRetry) await renewSessionToken();
    if (loadedEpoch != _nativeEpoch) return;
    final s = _session;
    if (s == null || !s.isAuthenticated || s.isDemo) return;

    final journal = AppDiagnostics.instance;
    journal.record(DiagnosticEvent.syncStarted);
    var epoch = _nativeEpoch;
    var requestSession = s;
    var retry = false;
    _isLoading = true;
    _lastError = null;
    _scheduleError = null;
    notifyListeners();

    try {
      if (!skipProfileReload || _profile == null || _effectiveGuid.isEmpty) {
        final oldChild = activeChild;
        final freshProfile = await _api.fetchProfile(s);
        if (epoch != _nativeEpoch) return;
        final match = freshProfile.children
            .indexWhere((c) => c.id == (oldChild?.id ?? s.studentId));
        final selected =
            freshProfile.copyWith(selectedChildIndex: match < 0 ? 0 : match);
        if (oldChild != null &&
            (oldChild.id != selected.activeChild?.id ||
                oldChild.contingentGuid !=
                    selected.activeChild?.contingentGuid)) {
          _clearChildDiary();
          epoch = _nativeEpoch;
        }
        _profile = selected;
        final current = _session!;
        final activeSession = current.copyWith(
          profileId: _profile!.profileId > 0 ? _profile!.profileId : current.profileId,
          role: _profile!.role,
          studentId: _effectiveStudentId,
          personGuid: _effectiveGuid,
        );
        _session = activeSession;
        await _storage.saveSession(activeSession);
        if (epoch != _nativeEpoch) return;
        _authExpiredNotice = false;
      }

      unawaited(refreshSchoolVisits());
      final activeSession = _session!;
      requestSession = activeSession;
      final studentId = _effectiveStudentId;
      final guid = _effectiveGuid;

      final monday = MeshDateUtils.mondayOf(_selectedDate);
      final sunday = monday.add(const Duration(days: 6));
      final monStr = MeshDateUtils.toIsoDate(monday);
      final sunStr = MeshDateUtils.toIsoDate(sunday);

      final now = DateTime.now();
      final hwFrom = MeshDateUtils.toIsoDate(now.subtract(const Duration(days: 2)));
      final hwTo = MeshDateUtils.toIsoDate(now.add(const Duration(days: 18)));

      // Run all data loads independently so one endpoint error never breaks others.
      final frogTicket = _frogSchedule.begin();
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
            if (epoch != _nativeEpoch) return;
            if (res.isNotEmpty || _subjects.isEmpty) {
              _subjects = res;
            }
          } catch (_) {}
        }(),
        () async {
          if (studentId <= 0) return;
          try {
            _verifiedHomeworkWindow=false;
            final res = await _api.fetchHomeworks(
              activeSession,
              studentId: studentId,
              from: hwFrom,
              to: hwTo,
            );
            if (epoch != _nativeEpoch) return;
            _verifiedHomeworkWindow=true;
            _homeworks = _mergeHomework(
                _homeworks.where((h) => h.dueDate.compareTo(hwFrom) < 0), res);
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
            if (epoch != _nativeEpoch) return;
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
            if (epoch != _nativeEpoch) return;
            if (bal != null) _mealBalance = bal;
          } catch (_) {}
        }(),
      ];

      await Future.wait(futures);
      if (epoch != _nativeEpoch) return;

      final weekError = eventsErr;
      if (weekError is MeshApiException && weekError.isUnauthorized) {
        throw weekError;
      }
      var anyNetworkSuccess = !skipProfileReload;
      if (eventsResult != null) {
        anyNetworkSuccess = true;
        if (_frogScheduleAllowed && _isSelectedWeek(monday) && guid == _effectiveGuid) {
          _frogSchedule.commit(frogTicket, monday, eventsResult!);
        }
        _storeWeekEvents(monday, eventsResult!);
        _loadedWeeks.add(monStr);
        _scheduleError = null;
      } else if (eventsErr != null) {
        if (_isSelectedWeek(monday)) _frogSchedule.invalidate();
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
      if (!_isOfflineBanner) {
        unawaited(refreshOlympiads(silent: true));
      }
    } on MeshApiException catch (e) {
      journal.record(DiagnosticEvent.syncFailed);
      if (epoch != _nativeEpoch) return;
      _frogSchedule.invalidate();
      if (e.isUnauthorized) {
        if (allowAuthRetry) {
          retry = await _recoverFromUnauthorized(requestSession, epoch);
        } else if (_session?.token == requestSession.token) {
          final alive = await _api.verifySessionAlive(requestSession);
          if (!alive && epoch == _nativeEpoch &&
              _session?.token == requestSession.token) {
            _authExpiredNotice = true;
          }
        }
      } else {
        _isOfflineBanner = true;
        if (!MeshApiClient.isNetworkError(e)) {
          _lastError = e.message;
        }
      }
    } catch (_) {
      journal.record(DiagnosticEvent.syncFailed);
      if (epoch != _nativeEpoch) return;
      _frogSchedule.invalidate();
      _isOfflineBanner = true;
    } finally {
      journal.record(DiagnosticEvent.syncFinished);
      if (epoch == _nativeEpoch) {
        _isLoading = false;
        notifyListeners();
        unawaited(syncWatchCache());
      }
    }
    if (retry && epoch == _nativeEpoch) {
      await _refreshAll(skipProfileReload: false, allowAuthRetry: false);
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

  void _storeWeekEvents(DateTime firstDay, List<LessonItem> events) {
    final range = <String>{};
    final prevByDay = <String, Map<String, LessonItem>>{};
    for (var i = 0; i < 7; i++) {
      final dIso = MeshDateUtils.toIsoDate(firstDay.add(Duration(days: i)));
      range.add(dIso);
      final existing = _lessonsByDate[dIso];
      if (existing != null && existing.isNotEmpty) {
        prevByDay[dIso] = {for (final l in existing) l.id: l};
      }
      _lessonsByDate[dIso] = [];
    }

    for (final ev in events) {
      if (!range.contains(ev.date)) continue;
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
    final s = _session, epoch = _nativeEpoch;
    if (s == null || !s.isAuthenticated || s.isDemo) return;

    final monday = MeshDateUtils.mondayOf(anchor);
    final sunday = monday.add(const Duration(days: 6));
    final monStr = MeshDateUtils.toIsoDate(monday);
    final sunStr = MeshDateUtils.toIsoDate(sunday);

    if (!force && _loadingWeeks.contains(monStr)) return;
    _loadingWeeks.add(monStr);
    final frogTicket = _frogSchedule.begin();
    var frogCommitted = false;
    _scheduleError = null;
    notifyListeners();

    try {
      var guid = _effectiveGuid;
      if (guid.isEmpty) {
        final profile = await _api.fetchProfile(s);
        if (epoch != _nativeEpoch) return;
        final selected =
            profile.children.indexWhere((c) => c.id == s.studentId);
        if (s.studentId > 0 && selected < 0) {
          _scheduleError = 'Состав профиля изменился. Обновите дневник.';
          return;
        }
        final fresh =
            profile.copyWith(selectedChildIndex: selected < 0 ? 0 : selected);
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
      if (epoch != _nativeEpoch) return;

      if (_frogScheduleAllowed && _isSelectedWeek(monday) && guid == _effectiveGuid) {
        _frogSchedule.commit(frogTicket, monday, events);
        frogCommitted = true;
      }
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
      unawaited(syncWatchCache());
    } on MeshApiException catch (e) {
      if (epoch != _nativeEpoch) return;
      if (MeshApiClient.isNetworkError(e)) {
        _isOfflineBanner = true;
        final anchorIso = MeshDateUtils.toIsoDate(anchor);
        final hasCached = _lessonsByDate[anchorIso]?.isNotEmpty ?? false;
        _scheduleError = hasCached
            ? null
            : 'Нет подключения к интернету — расписание на эту неделю не сохранено в офлайн-кэше.';
      } else {
        _scheduleError = _friendlyScheduleError(e);
        if (e.isUnauthorized) {
          unawaited(_recoverFromUnauthorized(s, epoch).then((recovered) async {
            if (recovered && epoch == _nativeEpoch) {
              await _refreshAll(skipProfileReload: false, allowAuthRetry: false);
            }
          }));
        }
      }
    } catch (e) {
      if (epoch != _nativeEpoch) return;
      _isOfflineBanner = true;
      final anchorIso = MeshDateUtils.toIsoDate(anchor);
      final hasCached = _lessonsByDate[anchorIso]?.isNotEmpty ?? false;
      _scheduleError = hasCached
          ? null
          : 'Нет подключения к интернету — расписание на эту неделю не сохранено в офлайн-кэше.';
    } finally {
      if (epoch == _nativeEpoch) {
        if (!frogCommitted && _isSelectedWeek(monday)) {
          _frogSchedule.invalidate();
        }
        _loadingWeeks.remove(monStr);
        notifyListeners();
      }
    }
  }

  Future<void> _loadMealsForWeek(DateTime anchor) async {
    final s = _session, epoch = _nativeEpoch;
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
    if (epoch == _nativeEpoch && meals.isNotEmpty) {
      _mealsByDate.addAll(meals);
      notifyListeners();
      await _persistCache();
    }
  }

  /// Automatically enriches lessons of [isoDate] in the background (max 3 at a time)
  /// so teachers, inline ЦДЗ launch buttons, LRS scores, and attachments show up on cards.
  Future<void> prefetchDayLessonDetails(String isoDate) async {
    final s = _session, epoch = _nativeEpoch;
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
        if (epoch != _nativeEpoch || _session?.token != s.token) return;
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
        if (epoch != _nativeEpoch) return;
        final dayList = _lessonsByDate[isoDate];
        if (dayList != null) {
          for (final rich in enrichedChunk) {
            final idx = dayList.indexWhere((x) => x.id == rich.id);
            if (idx >= 0) {
              dayList[idx] = rich;
              anyUpdated = true;
            }
          }
        }
      }
      if (anyUpdated) {
        notifyListeners();
        unawaited(_persistCache());
        unawaited(syncWatchCache());
      }
    } finally {
      if (epoch == _nativeEpoch) _prefetchingDays.remove(isoDate);
    }
  }

  Future<LessonItem> ensureLessonDetails(LessonItem lesson) async {
    final s = _session, epoch = _nativeEpoch;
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
    if (epoch != _nativeEpoch) return lesson;
    final dayList = _lessonsByDate[lesson.date];
    if (dayList != null) {
      final idx = dayList.indexWhere((l) => l.id == lesson.id);
      if (idx >= 0) {
        dayList[idx] = rich;
        notifyListeners();
        unawaited(_persistCache());
        unawaited(syncWatchCache());
      }
    }
    return rich;
  }

  Future<void> refreshLessonLrs(LessonItem lesson) async {
    final s = _session, epoch = _nativeEpoch;
    final guid = _effectiveGuid;
    if (s == null || s.isDemo || guid.isEmpty || lesson.testMaterials.isEmpty) {
      return;
    }
    final map = await _api.fetchLrsResultsForLesson(
      s,
      lesson: lesson,
      personGuid: guid,
    );
    if (epoch != _nativeEpoch || map.isEmpty) return;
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

  // ---------------- SUBJECT PINNED REFERENCE MATERIALS ----------------

  Future<PinnedMaterial> pinAttachment(
    LessonAttachment attachment, {
    required String subject,
    String teacher = '',
    String sourceDateIso = '',
    String? customTitle,
    bool cacheOffline = true,
  }) async {
    if (!isAuthenticated || _signOut != SignOutState.idle || _isAppLocked) {
      throw const MeshApiException('Откройте профиль перед закреплением');
    }
    final format=readerAttachmentFormat(attachment.name);
    final supported=format!=null;
    final readerOwner=supported ? readerOwnerForSession(session) : null;
    if(supported && readerOwner==null) throw const MeshApiException('Профиль для чтения недоступен');
    final existing =
        findPinnedAttachment(subject: subject, attachment: attachment);
    if (existing != null) {
      if (customTitle != null && customTitle.trim().isNotEmpty) {
        await renamePinnedMaterial(existing.id, customTitle.trim());
      }
      return existing;
    }

    final cleanSubject = subject.trim().isNotEmpty ? subject.trim() : 'Предмет';
    final key = PinnedMaterial.normalizeSubjectKey(cleanSubject);
    final rawTitle = (customTitle != null && customTitle.trim().isNotEmpty)
        ? customTitle.trim()
        : attachment.name.trim();
    final displayTitle = rawTitle.isNotEmpty ? rawTitle : 'Материал';
    final cleanUrl = OlympiadParsing.sanitizeHttpUrl(attachment.url);
    final mime = NativeBridge.inferMimeType(
      attachment.name.isNotEmpty ? attachment.name : displayTitle,
    );

    final created = PinnedMaterial(
      id: 'pin_${DateTime.now().microsecondsSinceEpoch}',
      subjectKey: key,
      subjectName: cleanSubject,
      title: displayTitle,
      originalFileName: format!=null ? readerAttachmentName(attachment.name,format) :
          (attachment.name.isNotEmpty ? attachment.name : displayTitle),
      url: cleanUrl,
      mimeType: mime,
      readerOwnerHash: readerOwner ?? '',
      sourceDateIso: MeshDateUtils.normalizeIsoDate(sourceDateIso),
      teacherName: teacher.trim(),
      pinnedAtMs: DateTime.now().millisecondsSinceEpoch,
    );

    if (isDemo) {
      _demoPinnedMaterials = [created, ..._demoPinnedMaterials];
      notifyListeners();
      return created;
    }

    _pinnedMaterials = [created, ..._pinnedMaterials];
    notifyListeners();
    await _storage.savePinnedMaterials(_pinnedMaterials);

    // Background-save an offline copy so the textbook opens instantly without network.
    if (cacheOffline && cleanUrl.isNotEmpty) {
      unawaited(_cachePinnedMaterialOffline(created));
    }
    return created;
  }

  bool _hasPin(PinnedMaterial p) => pinnedMaterials.any((m) =>
      m.id == p.id && m.url == p.url && m.subjectKey == p.subjectKey);

  Future<String?> _cachePinnedMaterialOffline(PinnedMaterial item) async {
    final s = _session;
    bool currentPin()=>_isReaderPin(item) ? _readerOwnedPin(item)!=null : _hasPin(item);
    if (s == null || s.isDemo || item.url.isEmpty || !currentPin()) return null;
    final epoch = _nativeEpoch;
    try {
      final format=_readerPinFormat(item);
      final bytes = format==null ? await _api.downloadFileBytes(s,item.url) :
          await _api.downloadFileBytes(s,item.url,limit:readerAttachmentLimit(format));
      if (epoch != _nativeEpoch || !currentPin()) return null;
      if (!await NativeBridge.savePrivatePin(_pinCacheId(item), bytes)) return null;
      if (epoch != _nativeEpoch || !currentPin()) return null;
      final idx = _pinnedMaterials.indexWhere((m) => m.id == item.id);
      _pinnedMaterials[idx] = _pinnedMaterials[idx].copyWith(localUri: PinnedMaterial.privateCopy);
      await _storage.savePinnedMaterials(_pinnedMaterials);
      if (epoch != _nativeEpoch) return null;
      notifyListeners();
      return PinnedMaterial.privateCopy;
    } catch (_) {
      // A failed private write must never fall back to a public Downloads copy.
      return null;
    }
  }

  Future<DownloadOutcome> openPinnedMaterial(PinnedMaterial item) async {
    if(_isReaderPin(item)) throw const MeshApiException('Выберите способ чтения из закреплённых файлов');
    final s = _session;
    final epoch = _nativeEpoch;
    if (s == null || _isAppLocked || !_hasPin(item)) throw const MeshApiException('Закрепление недоступно');
    final name = item.effectiveFileName;
    final mime = item.mimeType.isNotEmpty ? item.mimeType : NativeBridge.inferMimeType(name);
    Future<bool> open() async => epoch == _nativeEpoch && _hasPin(item) &&
        await NativeBridge.openPrivatePin(item.id, mime);
    bool opened = item.hasOfflineCopy && await open();
    if (!opened) {
      if (s.isDemo) {
        final bytes = Uint8List.fromList(utf8.encode('Демо-файл МЭШап: ${item.title}'));
        if (epoch != _nativeEpoch || !_hasPin(item) || !await NativeBridge.savePrivatePin(item.id, bytes)) {
          throw const MeshApiException('Не удалось сохранить закрытую копию');
        }
      } else if (item.url.isEmpty) {
        throw const MeshApiException('Нет исходной ссылки. Закрепите файл из урока заново');
      } else if (await _cachePinnedMaterialOffline(item) == null) {
        throw const MeshApiException('Закрытая копия недоступна. Проверьте соединение и свободное место');
      }
      opened = await open();
    }
    if (!opened) throw const MeshApiException('Не удалось открыть файл в приложении для просмотра');
    return DownloadOutcome(formattedName: name, displayPath: 'Закрытый кэш МЭШапа', opened: true);
  }

  Future<void> renamePinnedMaterial(String id, String newTitle) async {
    if(!pinnedMaterials.any((p)=>p.id==id)) return;
    final clean = newTitle.trim();
    if (clean.isEmpty) return;
    final trimmed = clean.length > 160 ? clean.substring(0, 160) : clean;
    if (isDemo) {
      _demoPinnedMaterials = _demoPinnedMaterials
          .map((m) => m.id == id ? m.copyWith(title: trimmed) : m)
          .toList();
      notifyListeners();
      return;
    }
    _pinnedMaterials = _pinnedMaterials
        .map((m) => m.id == id ? m.copyWith(title: trimmed) : m)
        .toList();
    notifyListeners();
    await _storage.savePinnedMaterials(_pinnedMaterials);
  }

  Future<bool> unpinMaterial(String id) async {
    final epoch = _nativeEpoch;
    final demo = isDemo;
    final list = isDemo ? _demoPinnedMaterials : _pinnedMaterials;
    if (!list.any((m) => m.id == id)) return true;
    final oldPin=list.firstWhere((m)=>m.id==id);
    if(oldPin.readerOwnerHash.isNotEmpty && oldPin.readerOwnerHash!=readerOwnerForSession(session)) return false;
    final next = list.where((m) => m.id != id).toList();
    if (isDemo) { _demoPinnedMaterials = next; } else { _pinnedMaterials = next; }
    // Remove from memory first: late network completions cannot create an orphan.
    notifyListeners();
    try {
      await NativeBridge.removePrivatePin(_pinCacheId(oldPin));
      if (epoch == _nativeEpoch && !demo) await _storage.savePinnedMaterials(_pinnedMaterials);
      return true;
    } catch (_) {
      if (epoch == _nativeEpoch) {
        final old = list.firstWhere((m) => m.id == id);
        if (demo) { _demoPinnedMaterials = [old, ..._demoPinnedMaterials]; }
        else { _pinnedMaterials = [old, ..._pinnedMaterials]; }
        notifyListeners();
      }
      return false;
    }
  }

  Future<void> clearAllPinnedMaterials() async {
    // When a parent switches students, a visible shelf reset must not delete
    // owner-bound reader pins belonging to another selected student.
    final source=isDemo ? _demoPinnedMaterials : _pinnedMaterials;
    final owner=readerOwnerForSession(session);
    final foreign=source.where((p)=>p.readerOwnerHash.isNotEmpty && p.readerOwnerHash!=owner).toList();
    if(foreign.isNotEmpty){
      final epoch=_nativeEpoch;
      for(final p in List.of(pinnedMaterials)) {
        if(epoch!=_nativeEpoch) throw StateError('Профиль изменился');
        if(!await unpinMaterial(p.id)) throw StateError('Не удалось удалить закреплённый файл');
      }
      return;
    }
    if (isDemo) { _demoPinnedMaterials = []; } else { _pinnedMaterials = []; }
    notifyListeners();
    await NativeBridge.clearPrivatePins();
    if (!isDemo) await _storage.savePinnedMaterials(_pinnedMaterials);
  }

  // ---------------- SCHOOL TILES, MESH EXTRAS & ATTESTATION ----------------

  Future<void> setSchoolTileEnabled(SchoolTileId tile, bool enabled) async {
    final next = List<SchoolTileId>.from(_settings.schoolTiles);
    if (enabled) {
      if (!next.contains(tile)) next.add(tile);
    } else {
      next.remove(tile);
    }
    await updateSettings(_settings.copyWith(schoolTiles: next));
  }

  Future<void> reorderSchoolTiles(int oldIndex, int newIndex) async {
    final next = List<SchoolTileId>.from(_settings.schoolTiles);
    if (oldIndex < 0 || oldIndex >= next.length) return;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    target = target.clamp(0, next.length - 1);
    final moved = next.removeAt(oldIndex);
    next.insert(target, moved);
    await updateSettings(_settings.copyWith(schoolTiles: next));
  }

  Future<void> resetSchoolTiles() async {
    await updateSettings(
      _settings.copyWith(schoolTiles: AppSettings.defaultSchoolTiles),
    );
  }

  Future<void> setMeshExtraEnabled(String id, bool enabled) async {
    if (!MeshExtraShortcut.validIds.contains(id)) return;
    final next = List<String>.from(_settings.enabledMeshExtras);
    if (enabled) {
      if (!next.contains(id)) next.add(id);
    } else {
      next.remove(id);
    }
    await updateSettings(_settings.copyWith(enabledMeshExtras: next));
  }

  Future<void> disableAllOptionalMeshFeatures() async {
    final coreOnly = _settings.schoolTiles
        .where((t) => !t.isOptionalMeshExtra)
        .toList();
    await updateSettings(
      _settings.copyWith(
        enabledMeshExtras: const [],
        schoolTiles: coreOnly,
      ),
    );
  }

  Future<void> setSubjectAttestationOverride(
    String subjectName,
    int? minMarks,
  ) async {
    final key = PinnedMaterial.normalizeSubjectKey(subjectName);
    if (key.isEmpty) return;
    final next = Map<String, int>.from(_settings.subjectAttestationOverrides);
    if (minMarks == null) {
      next.remove(key);
    } else {
      next[key] = minMarks.clamp(1, 10);
    }
    await updateSettings(
      _settings.copyWith(subjectAttestationOverrides: next),
    );
  }

  Future<void> clearAllAttestationOverrides() async {
    await updateSettings(
      _settings.copyWith(subjectAttestationOverrides: const {}),
    );
  }

  // ---------------- SETTINGS EXPORT & IMPORT ----------------

  SettingsBackupBundle buildSettingsBackup({
    bool includeEvents = true,
    bool includeOlympiads = true,
    bool includePinned = true,
  }) {
    return SettingsBackupBundle(
      appVersion: AppUpdaterService.currentVersion,
      exportedAt: DateTime.now().toIso8601String(),
      settings: _settings,
      customEvents: includeEvents ? List.of(_customEvents) : null,
      trackedOlympiads: includeOlympiads
          ? List.of(isDemo ? _demoTrackedOlympiads : _trackedOlympiads)
          : null,
      pinnedMaterials: includePinned
          ? List.of(pinnedMaterials)
          : null,
    );
  }

  Future<SaveDownloadResult> exportSettingsToFile({
    bool includeEvents = true,
    bool includeOlympiads = true,
    bool includePinned = true,
    bool shareAfter = false,
  }) async {
    final bundle = buildSettingsBackup(
      includeEvents: includeEvents,
      includeOlympiads: includeOlympiads,
      includePinned: includePinned,
    );
    final jsonText = bundle.toPrettyJson();
    final bytes = Uint8List.fromList(utf8.encode(jsonText));
    final dateTag = MeshDateUtils.toIsoDate(DateTime.now());
    final fileName = 'MEShUp-settings-$dateTag.json';

    final res = await NativeBridge.saveToDownloads(
      bytes: bytes,
      fileName: fileName,
      mimeType: 'application/json',
      openAfter: false,
      shareAfter: shareAfter,
    );
    if (res != null && res.saved) {
      return res;
    }

    // Fallback: write to temp directory and open OS share sheet.
    final dir = await getTemporaryDirectory();
    final local = File('${dir.path}/$fileName');
    await local.writeAsBytes(bytes, flush: true);
    if (shareAfter) {
      await shareLocalFile(local.path, fileName);
    }
    return SaveDownloadResult(
      saved: true,
      opened: false,
      shared: shareAfter,
      displayPath: fileName,
      localPath: local.path,
    );
  }

  Future<void> applySettingsBackup(
    SettingsBackupBundle bundle, {
    bool mergeLists = true,
  }) async {
    final epoch = _nativeEpoch;
    bool sameAccount() => epoch == _nativeEpoch && _signOut == SignOutState.idle;
    if (!sameAccount()) return;
    await updateSettings(bundle.settings.copyWith(
      olympiadScoreWatchKeys: _settings.olympiadScoreWatchKeys,
      keepWebViewCookies: _settings.keepWebViewCookies,
      allowScreenshotsWithPin: _settings.allowScreenshotsWithPin,
      showLockScreenNotificationText: _settings.showLockScreenNotificationText,
    ));

    if (!sameAccount()) return;
    if (bundle.customEvents != null) {
      if (mergeLists) {
        final byId = {for (final e in _customEvents) e.id: e};
        for (final incoming in bundle.customEvents!) {
          byId[incoming.id] = incoming;
        }
        _customEvents = byId.values.toList();
      } else {
        _customEvents = List.of(bundle.customEvents!);
      }
      await _storage.saveCustomEvents(_customEvents);
    }

    if (!sameAccount()) return;
    if (bundle.trackedOlympiads != null) {
      if (isDemo) {
        _demoTrackedOlympiads = mergeLists
            ? {
                for (final t in _demoTrackedOlympiads) t.id: t,
                for (final t in bundle.trackedOlympiads!) t.id: t,
              }.values.toList()
            : List.of(bundle.trackedOlympiads!);
      } else {
        _trackedOlympiads = mergeLists
            ? {
                for (final t in _trackedOlympiads) t.id: t,
                for (final t in bundle.trackedOlympiads!) t.id: t,
              }.values.toList()
            : List.of(bundle.trackedOlympiads!);
        await _storage.saveTrackedOlympiads(_trackedOlympiads);
      }
    }

    if (!sameAccount()) return;
    if (bundle.pinnedMaterials != null) {
      final target = isDemo ? _demoPinnedMaterials : _pinnedMaterials;
      // Never restore a file grant from JSON, or map a filename/id to a different source.
      final known = {for (final p in target) p.id: p};
      final hydrated = bundle.pinnedMaterials!.map((m) {
        final old = known[m.id];
        if(mergeLists && old!=null && old.readerOwnerHash.isNotEmpty) return old;
        final readerRelated=_isReaderPin(m) || (old!=null && _isReaderPin(old));
        final keep = !readerRelated && old != null && old.url.isNotEmpty && old.url == m.url &&
            old.subjectKey == m.subjectKey && old.hasOfflineCopy;
        return m.copyWith(localUri: keep ? PinnedMaterial.privateCopy : '',readerOwnerHash:'');
      }).toList();

      final owner=readerOwnerForSession(session);
      final foreign=target.where((p)=>p.readerOwnerHash.isNotEmpty && p.readerOwnerHash!=owner).toList();
      final foreignIds=foreign.map((p)=>p.id).toSet();
      final merged = mergeLists
          ? {
              for (final m in target) m.id: m,
              for (final m in hydrated.where((p)=>!foreignIds.contains(p.id))) m.id: m,
            }.values.toList()
          : [...foreign,...hydrated.where((p)=>!foreignIds.contains(p.id))];

      final retained = {for (final m in merged) m.id: m};
      final obsolete = target.where((old) {
        final next = retained[old.id];
        return next == null || next.url != old.url || next.subjectKey != old.subjectKey ||
            ((_isReaderPin(old) || _isReaderPin(next)) && (next.readerOwnerHash!=old.readerOwnerHash || _readerPinFormat(next)!=_readerPinFormat(old) ||
              (old.hasOfflineCopy && !next.hasOfflineCopy)));
      }).toList();
      if (isDemo) {
        _demoPinnedMaterials = merged;
      } else {
        _pinnedMaterials = merged;
        await _storage.savePinnedMaterials(_pinnedMaterials);
      }
      if (!sameAccount()) return;
      for (final m in obsolete) {
        await NativeBridge.removePrivatePin(_pinCacheId(m));
      }
    }

    notifyListeners();
    if (!sameAccount()) return;
    unawaited(_syncEventNotifications());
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
    if (!isAuthenticated || isDemo) return;
    if (markSyncedNow) {
      _lastSyncedAtMs = DateTime.now().millisecondsSinceEpoch;
    }
    if (!_settings.offlineCacheEnabled) return;
    final bytes = await _storage.saveCache(
      CachedDiarySnapshot(
        profile: _profile,
        lessonsByDate: Map.of(_lessonsByDate),
        homeworks: _homeworks,
        subjects: _subjects,
        mealsByDate: _settings.food.enabled?Map.of(_mealsByDate):const {},
        mealBalance: _settings.food.enabled?_mealBalance:null,
        olympiads: _olympiads,
        nativeFeeds: Map.of(_nativeFeeds),
        visits: _settings.showProfileSchoolPassPill?_visits:const [],
        visitsAsOf: _settings.showProfileSchoolPassPill?visitsAsOf:'',
        updatedAtMs: _lastSyncedAtMs,
      ),
    );
    if (bytes > 0 && bytes != _cacheSizeBytes) {
      _cacheSizeBytes = bytes;
      notifyListeners();
    }
  }
}

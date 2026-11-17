import 'dart:async';
import 'dart:convert';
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

class AttachmentDownloadOutcome {
  final String formattedName;
  final String displayPath;
  final bool opened;
  final String? shareFallbackPath;

  const AttachmentDownloadOutcome({
    required this.formattedName,
    required this.displayPath,
    required this.opened,
    this.shareFallbackPath,
  });
}

class AppController extends ChangeNotifier {
  final SettingsService _settingsService;
  final MeshApiClient _api;

  AppSettings _settings = const AppSettings();
  AuthSession? _session;
  StudentProfile? _profile;
  Map<String, List<LessonItem>> _lessonsByDate = {};
  List<HomeworkItem> _homeworks = [];
  List<SubjectMarksSummary> _subjects = [];
  Map<String, List<MealComplex>> _mealsByDate = {};
  MealBalance? _mealBalance;

  final Map<int, List<VirtualMarkEntry>> _virtualMarks = {};
  final Set<String> _enrichingDates = {};
  DateTime _selectedDate = MeshDateUtils.dateOnly(DateTime.now());

  bool _initialized = false;
  bool _isLoading = false;
  bool _isOfflineOrStale = false;
  bool _authExpiredNotice = false;
  String? _lastError;

  AppController({
    SettingsService? settingsService,
    MeshApiClient? apiClient,
  })  : _settingsService = settingsService ?? SettingsService(),
        _api = apiClient ?? MeshApiClient();

  AppSettings get settings => _settings;
  AuthSession? get session => _session;
  StudentProfile? get profile => _profile;
  DateTime get selectedDate => _selectedDate;
  String get selectedDateIso => MeshDateUtils.toIsoDate(_selectedDate);
  bool get initialized => _initialized;
  bool get isAuthenticated => _session?.isAuthenticated == true;
  bool get isDemo => _session?.isDemo == true;
  bool get isLoading => _isLoading;
  bool get isOfflineOrStale => _isOfflineOrStale;
  bool get authExpiredNotice => _authExpiredNotice;
  String? get lastError => _lastError;

  List<LessonItem> lessonsForDate(String dateIso) => _lessonsByDate[dateIso] ?? const [];
  List<MealComplex> mealsForDate(String dateIso) => _mealsByDate[dateIso] ?? const [];
  List<HomeworkItem> get homeworks => _homeworks;
  List<SubjectMarksSummary> get subjects => _subjects;
  MealBalance? get mealBalance => _mealBalance;

  List<VirtualMarkEntry> virtualMarksFor(int subjectId) =>
      _virtualMarks[subjectId] ?? const [];

  bool get hasAnyVirtualMarks => _virtualMarks.values.any((list) => list.isNotEmpty);

  int get activeStudentId {
    final childId = _profile?.activeChild?.id ?? 0;
    if (childId > 0) return childId;
    return _session?.studentId ?? 0;
  }

  String get activePersonGuid {
    final guid = _profile?.activeChild?.contingentGuid ?? '';
    if (guid.isNotEmpty) return guid;
    return _session?.personGuid ?? '';
  }

  Future<void> init() async {
    _settings = await _settingsService.loadSettings();
    _session = await _settingsService.loadSession();

    if (_session != null && _session!.isAuthenticated) {
      if (_session!.isDemo) {
        _loadDemoState();
      } else {
        final cache = await _settingsService.loadCache();
        _profile = cache.profile;
        _lessonsByDate = Map<String, List<LessonItem>>.from(cache.lessonsByDate);
        _homeworks = List<HomeworkItem>.from(cache.homeworks);
        _subjects = List<SubjectMarksSummary>.from(cache.subjects);
        _mealsByDate = Map<String, List<MealComplex>>.from(cache.mealsByDate);
        _mealBalance = cache.mealBalance;
      }
    }

    _initialized = true;
    notifyListeners();

    if (_session != null && _session!.isAuthenticated && !_session!.isDemo) {
      unawaited(refreshAll());
    }
  }

  Future<void> updateSettings(AppSettings updated) async {
    _settings = updated;
    notifyListeners();
    await _settingsService.saveSettings(updated);
  }

  void _loadDemoState() {
    final now = DateTime.now();
    _profile = DemoData.profile();
    _lessonsByDate = DemoData.weekLessons(now);
    _homeworks = DemoData.homeworks();
    _subjects = DemoData.subjectMarks();
    _mealsByDate = DemoData.meals(now);
    _mealBalance = DemoData.mealBalance();
    _isOfflineOrStale = false;
    _authExpiredNotice = false;
    _lastError = null;
  }

  Future<void> enterDemoMode() async {
    _session = AuthSession(
      token: 'demo-token',
      role: 'student',
      profileId: 900001,
      studentId: 900001,
      personGuid: 'demo-guid-0001',
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
      isDemo: true,
    );
    _virtualMarks.clear();
    _loadDemoState();
    await _settingsService.saveSession(_session);
    notifyListeners();
  }

  Future<void> loginWithSession(AuthSession rawSession) async {
    _isLoading = true;
    _lastError = null;
    _authExpiredNotice = false;
    notifyListeners();

    try {
      final profile = await _api.fetchProfile(rawSession);
      final child = profile.activeChild;
      final enrichedSession = rawSession.copyWith(
        profileId: profile.profileId > 0 ? profile.profileId : rawSession.profileId,
        studentId: child?.id ?? rawSession.studentId,
        personGuid: child?.contingentGuid ?? rawSession.personGuid,
        isDemo: false,
      );
      _session = enrichedSession;
      _profile = profile;
      _virtualMarks.clear();
      await _settingsService.saveSession(enrichedSession);
      await refreshAll();
    } catch (e) {
      _lastError = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> logout() async {
    _session = null;
    _profile = null;
    _lessonsByDate = {};
    _homeworks = [];
    _subjects = [];
    _mealsByDate = {};
    _mealBalance = null;
    _virtualMarks.clear();
    _isOfflineOrStale = false;
    _authExpiredNotice = false;
    _lastError = null;
    await _settingsService.saveSession(null);
    await _settingsService.clearCache();
    await NativeBridge.clearAndroidCookies();
    notifyListeners();
  }

  Future<void> selectChild(int index) async {
    final prof = _profile;
    if (prof == null || index < 0 || index >= prof.children.length) return;
    _profile = prof.copyWith(selectedChildIndex: index);
    final child = _profile!.activeChild;
    if (_session != null && child != null) {
      _session = _session!.copyWith(
        studentId: child.id,
        personGuid: child.contingentGuid,
      );
      await _settingsService.saveSession(_session);
    }
    _virtualMarks.clear();
    _lessonsByDate = {};
    _homeworks = [];
    _subjects = [];
    _mealsByDate = {};
    notifyListeners();
    await refreshAll();
  }

  Future<void> selectDate(DateTime date) async {
    final normalized = MeshDateUtils.dateOnly(date);
    final prevWeekMonday = MeshDateUtils.mondayOf(_selectedDate);
    final nextWeekMonday = MeshDateUtils.mondayOf(normalized);
    _selectedDate = normalized;
    notifyListeners();

    if (isDemo) {
      final iso = MeshDateUtils.toIsoDate(normalized);
      if (!_lessonsByDate.containsKey(iso)) {
        _lessonsByDate.addAll(DemoData.weekLessons(normalized));
        _mealsByDate.addAll(DemoData.meals(normalized));
        notifyListeners();
      }
      return;
    }

    if (prevWeekMonday != nextWeekMonday || !_lessonsByDate.containsKey(selectedDateIso)) {
      await loadWeek(normalized);
    } else {
      unawaited(enrichDayLessons(selectedDateIso));
    }
  }

  Future<void> refreshAll() async {
    final sess = _session;
    if (sess == null || !sess.isAuthenticated) return;
    if (sess.isDemo) {
      _loadDemoState();
      notifyListeners();
      return;
    }

    _isLoading = true;
    _lastError = null;
    notifyListeners();

    try {
      final prof = await _api.fetchProfile(sess);
      final selectedIdx = (_profile?.selectedChildIndex ?? 0)
          .clamp(0, prof.children.isEmpty ? 0 : prof.children.length - 1);
      _profile = prof.copyWith(selectedChildIndex: selectedIdx);
      final child = _profile!.activeChild;
      final updatedSess = sess.copyWith(
        profileId: prof.profileId > 0 ? prof.profileId : sess.profileId,
        studentId: child?.id ?? sess.studentId,
        personGuid: child?.contingentGuid ?? sess.personGuid,
      );
      _session = updatedSess;
      await _settingsService.saveSession(updatedSess);

      final anchor = _selectedDate;
      final monday = MeshDateUtils.mondayOf(anchor);
      final sunday = monday.add(const Duration(days: 6));
      final weekAgo = MeshDateUtils.toIsoDate(DateTime.now().subtract(const Duration(days: 7)));
      final twoWeeksAhead = MeshDateUtils.toIsoDate(DateTime.now().add(const Duration(days: 14)));
      final beginIso = MeshDateUtils.toIsoDate(monday);
      final endIso = MeshDateUtils.toIsoDate(sunday);

      final guid = activePersonGuid;
      final sid = activeStudentId;

      final results = await Future.wait([
        _api
            .fetchEvents(updatedSess, personGuid: guid, beginDate: beginIso, endDate: endIso)
            .catchError((_) => <LessonItem>[]),
        _api
            .fetchHomeworks(updatedSess, studentId: sid, from: weekAgo, to: twoWeeksAhead)
            .catchError((_) => <HomeworkItem>[]),
        _api
            .fetchSubjectMarks(updatedSess, studentId: sid)
            .catchError((_) => <SubjectMarksSummary>[]),
        _api
            .fetchMealsMenu(updatedSess, personGuid: guid, from: beginIso, to: endIso)
            .catchError((_) => <String, List<MealComplex>>{}),
        _api
            .fetchMealBalance(updatedSess, personGuid: guid)
            .catchError((_) => null),
      ]);

      final events = results[0] as List<LessonItem>;
      if (events.isNotEmpty) {
        for (var i = 0; i < 7; i++) {
          _lessonsByDate[MeshDateUtils.toIsoDate(monday.add(Duration(days: i)))] = [];
        }
        for (final ev in events) {
          _lessonsByDate.putIfAbsent(ev.date, () => []).add(ev);
        }
      }

      final hwList = results[1] as List<HomeworkItem>;
      if (hwList.isNotEmpty) {
        _homeworks = hwList;
      }

      final subjList = results[2] as List<SubjectMarksSummary>;
      if (subjList.isNotEmpty) {
        _subjects = subjList;
      }

      final mealsMap = results[3] as Map<String, List<MealComplex>>;
      if (mealsMap.isNotEmpty) {
        _mealsByDate.addAll(mealsMap);
      }

      final bal = results[4] as MealBalance?;
      if (bal != null) {
        _mealBalance = bal;
      }

      _isOfflineOrStale = false;
      _authExpiredNotice = false;
      _isLoading = false;
      notifyListeners();

      unawaited(_persistCache());
      unawaited(enrichDayLessons(selectedDateIso));
    } on MeshApiException catch (e) {
      if (e.isUnauthorized) {
        _authExpiredNotice = true;
      }
      _isOfflineOrStale = true;
      _lastError = e.message;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isOfflineOrStale = true;
      _lastError = 'Не удалось обновить данные. Показан кэш.';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadWeek(DateTime anchor) async {
    final sess = _session;
    if (sess == null || sess.isDemo) return;
    final guid = activePersonGuid;
    if (guid.isEmpty) return;

    final monday = MeshDateUtils.mondayOf(anchor);
    final sunday = monday.add(const Duration(days: 6));
    final beginIso = MeshDateUtils.toIsoDate(monday);
    final endIso = MeshDateUtils.toIsoDate(sunday);

    try {
      final results = await Future.wait([
        _api.fetchEvents(sess, personGuid: guid, beginDate: beginIso, endDate: endIso),
        _api.fetchMealsMenu(sess, personGuid: guid, from: beginIso, to: endIso),
      ]);
      final events = results[0] as List<LessonItem>;
      final mealsMap = results[1] as Map<String, List<MealComplex>>;

      for (var i = 0; i < 7; i++) {
        _lessonsByDate[MeshDateUtils.toIsoDate(monday.add(Duration(days: i)))] = [];
      }
      for (final ev in events) {
        _lessonsByDate.putIfAbsent(ev.date, () => []).add(ev);
      }
      _mealsByDate.addAll(mealsMap);
      _isOfflineOrStale = false;
      notifyListeners();
      unawaited(_persistCache());
      unawaited(enrichDayLessons(MeshDateUtils.toIsoDate(anchor)));
    } on MeshApiException catch (e) {
      if (e.isUnauthorized) {
        _authExpiredNotice = true;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> enrichDayLessons(String dateIso) async {
    final sess = _session;
    if (sess == null || sess.isDemo) return;
    if (_enrichingDates.contains(dateIso)) return;
    final list = _lessonsByDate[dateIso];
    if (list == null || list.isEmpty) return;
    if (list.every((l) => l.detailsLoaded)) return;

    _enrichingDates.add(dateIso);
    try {
      final sid = activeStudentId;
      final guid = activePersonGuid;
      final updated = List<LessonItem>.from(list);

      // Process in batches of 4 to stay gentle on MESH API
      for (var i = 0; i < updated.length; i += 4) {
        final batchIndices = [
          for (var j = i; j < i + 4 && j < updated.length; j++)
            if (!updated[j].detailsLoaded) j,
        ];
        if (batchIndices.isEmpty) continue;
        final fetched = await Future.wait(
          batchIndices.map(
            (idx) => _api
                .fetchLessonDetails(sess, updated[idx], studentId: sid, personGuid: guid)
                .catchError((_) => updated[idx].copyWith(detailsLoaded: true)),
          ),
        );
        for (var k = 0; k < batchIndices.length; k++) {
          updated[batchIndices[k]] = fetched[k];
        }
        _lessonsByDate[dateIso] = List<LessonItem>.from(updated);
        notifyListeners();
      }
      unawaited(_persistCache());
    } finally {
      _enrichingDates.remove(dateIso);
    }
  }

  Future<LessonItem> ensureLessonDetails(LessonItem lesson) async {
    final sess = _session;
    if (sess == null || sess.isDemo || lesson.detailsLoaded) return lesson;
    try {
      final rich = await _api.fetchLessonDetails(
        sess,
        lesson,
        studentId: activeStudentId,
        personGuid: activePersonGuid,
      );
      final dayList = _lessonsByDate[lesson.date];
      if (dayList != null) {
        final idx = dayList.indexWhere((l) => l.id == lesson.id);
        if (idx >= 0) {
          final copy = List<LessonItem>.from(dayList);
          copy[idx] = rich;
          _lessonsByDate[lesson.date] = copy;
          notifyListeners();
        }
      }
      return rich;
    } catch (_) {
      return lesson;
    }
  }

  Future<String?> resolveCdzLaunchUrl(
    CdzMaterial material, {
    int? homeworkEntryId,
  }) async {
    final sess = _session;
    if (sess == null) return null;
    if (sess.isDemo) {
      return 'https://uchebnik.mos.ru/';
    }
    return _api.launchCdzMaterial(
      sess,
      material: material,
      homeworkEntryId: homeworkEntryId,
    );
  }

  Future<void> refreshLessonLrs(LessonItem lesson) async {
    final sess = _session;
    if (sess == null || sess.isDemo) return;
    final ctxIds = <String>{
      lesson.id,
      if (lesson.homeworkEntryId != null) '${lesson.homeworkEntryId}',
      if (lesson.homeworkEntryStudentId != null) '${lesson.homeworkEntryStudentId}',
    };
    final merged = Map<String, LrsResult>.from(lesson.lrsResults);
    for (final ctx in ctxIds) {
      final list = await _api.fetchLrsResults(sess, ctx);
      for (final r in list) {
        if (r.materialId.isNotEmpty) merged[r.materialId] = r;
      }
    }
    final dayList = _lessonsByDate[lesson.date];
    if (dayList != null) {
      final idx = dayList.indexWhere((l) => l.id == lesson.id);
      if (idx >= 0) {
        final copy = List<LessonItem>.from(dayList);
        copy[idx] = copy[idx].copyWith(lrsResults: merged);
        _lessonsByDate[lesson.date] = copy;
        notifyListeners();
        unawaited(_persistCache());
      }
    }
  }

  Future<bool> toggleHomeworkDone({
    int? homeworkEntryStudentId,
    required bool targetDone,
    String? homeworkId,
    String? lessonDate,
    String? lessonId,
  }) async {
    final sess = _session;
    if (sess == null) return false;

    void applyLocal(bool val) {
      _homeworks = _homeworks.map((h) {
        final match = (homeworkId != null && h.id == homeworkId) ||
            (homeworkEntryStudentId != null &&
                h.homeworkEntryStudentId == homeworkEntryStudentId);
        return match ? h.copyWith(isDone: val) : h;
      }).toList();

      if (lessonDate != null && lessonId != null) {
        final list = _lessonsByDate[lessonDate];
        if (list != null) {
          _lessonsByDate[lessonDate] = list
              .map((l) => l.id == lessonId ? l.copyWith(homeworkDone: val) : l)
              .toList();
        }
      }
      notifyListeners();
    }

    applyLocal(targetDone);
    if (sess.isDemo || homeworkEntryStudentId == null) {
      return true;
    }

    try {
      final ok = await _api.setHomeworkDone(
        sess,
        homeworkEntryStudentId: homeworkEntryStudentId,
        done: targetDone,
      );
      if (!ok) {
        applyLocal(!targetDone);
        return false;
      }
      unawaited(_persistCache());
      return true;
    } catch (_) {
      applyLocal(!targetDone);
      return false;
    }
  }

  Future<AttachmentDownloadOutcome> downloadAttachment(
    LessonAttachment attachment, {
    required String subject,
    required String teacher,
  }) async {
    final formattedName = MeshUpFilenameFormatter.formatDownloadName(
      attachment.name,
      FilenameMeta(subject: subject, teacher: teacher),
      _settings.filename,
    );
    final mime = NativeBridge.inferMimeType(formattedName);

    final Uint8List bytes;
    if (_session == null || _session!.isDemo || attachment.url.isEmpty) {
      final demoText = 'МЭШап — демо-файл вложения\n'
          'Исходное имя: ${attachment.name}\n'
          'Сформированное имя: $formattedName\n'
          'Предмет: $subject\n'
          'Учитель: $teacher\n';
      bytes = Uint8List.fromList(utf8.encode(demoText));
    } else {
      bytes = await _api.downloadFileBytes(_session!, attachment.url);
    }

    final savedRes = await NativeBridge.saveToDownloads(
      bytes: bytes,
      fileName: formattedName,
      mimeType: mime,
      openAfter: true,
    );

    if (savedRes != null && savedRes.saved && savedRes.opened) {
      return AttachmentDownloadOutcome(
        formattedName: formattedName,
        displayPath: savedRes.displayPath,
        opened: true,
      );
    }

    // Write temp file so user can immediately open/share via Android Share Sheet
    final dir = await getTemporaryDirectory();
    final tempFile = File('${dir.path}/$formattedName');
    await tempFile.writeAsBytes(bytes, flush: true);

    return AttachmentDownloadOutcome(
      formattedName: formattedName,
      displayPath: savedRes?.displayPath ?? tempFile.path,
      opened: false,
      shareFallbackPath: tempFile.path,
    );
  }

  Future<void> shareLocalFile(String path, String title) async {
    await Share.shareXFiles([XFile(path)], text: title);
  }

  Future<MarkDetails?> loadMarkDetails(MarkItem mark) async {
    final sess = _session;
    if (sess == null) return null;
    if (sess.isDemo) {
      return MarkDetails(
        id: mark.id,
        controlFormName: mark.controlFormName.isNotEmpty ? mark.controlFormName : 'Ответ на уроке',
        comment: mark.comment.isNotEmpty ? mark.comment : 'Демонстрационная детализация оценки',
        createdAt: '${mark.date} 14:25:10',
        previousValue: mark.hasCorrection ? '•' : null,
        isPoint: mark.isPoint,
        pointDate: mark.pointDate,
        classDistribution: const [
          ClassMarkDistribution(markValue: 5, count: 11),
          ClassMarkDistribution(markValue: 4, count: 10),
          ClassMarkDistribution(markValue: 3, count: 4),
          ClassMarkDistribution(markValue: 2, count: 1),
        ],
      );
    }
    return _api.fetchMarkDetails(sess, markId: mark.id, studentId: activeStudentId);
  }

  // --- Virtual marks calculator ---

  void addVirtualMark(int subjectId, int value, {double weight = 1.0}) {
    final list = _virtualMarks.putIfAbsent(subjectId, () => []);
    list.add(VirtualMarkEntry(value: value.clamp(2, 5), weight: weight));
    notifyListeners();
  }

  void removeVirtualMarkAt(int subjectId, int index) {
    final list = _virtualMarks[subjectId];
    if (list == null || index < 0 || index >= list.length) return;
    list.removeAt(index);
    notifyListeners();
  }

  void clearVirtualMarksForSubject(int subjectId) {
    _virtualMarks.remove(subjectId);
    notifyListeners();
  }

  void clearAllVirtualMarks() {
    _virtualMarks.clear();
    notifyListeners();
  }

  Future<void> _persistCache() async {
    await _settingsService.saveCache(
      CachedDiarySnapshot(
        profile: _profile,
        lessonsByDate: _lessonsByDate,
        homeworks: _homeworks,
        subjects: _subjects,
        mealsByDate: _mealsByDate,
        mealBalance: _mealBalance,
      ),
    );
  }
}

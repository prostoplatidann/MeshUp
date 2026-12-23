import 'olympiad_sync.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/auth_session.dart';
import '../models/mesh_models.dart';
import '../models/native_section.dart';
import '../models/olympiad_models.dart';
import '../utils/date_utils.dart';

part 'native_sections_api.dart';

class MeshApiException implements Exception {
  final int? statusCode;
  final String message;

  const MeshApiException(this.message, {this.statusCode});

  /// True only for HTTP 401 (expired/invalid token).
  /// HTTP 403 in MESH frequently indicates a role/subsystem mismatch on a single endpoint,
  /// NOT an expired mos.ru session.
  bool get isUnauthorized => statusCode == 401;

  bool get isAuthOrForbidden => statusCode == 401 || statusCode == 403;

  @override
  String toString() => statusCode != null ? '[$statusCode] $message' : message;
}

class MeshApiClient {
  static const String baseUrl = 'https://school.mos.ru';
  static const String _contestsBase = '$baseUrl/api/contests/exec/v1';
  static const String _eventExpandFull =
      'marks,homework,absence_reason_id,health_status,nonattendance_reason_id';
  static const String _eventSourceTypes =
      'PLAN,AE,EC,EVENTS,AFISHA,ORGANIZER,OLYMPIAD,PROF';
  static final RegExp _uuidStrictRe = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final http.Client _http;
  int? _workingOverviewShapeIdx;

  MeshApiClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  /// Strict UUID validation before interpolating `personGuid` into URL paths.
  static bool isValidPersonUuid(String value) =>
      _uuidStrictRe.hasMatch(value.trim());

  /// Navigation is distinct from permission to send a diary credential.
  static bool safeHttps(Uri uri) => uri.scheme == 'https' && uri.host.isNotEmpty &&
      !uri.authority.contains('@') && uri.port == 443;
  static bool isDiaryOrigin(Uri uri) => safeHttps(uri) && uri.host == 'school.mos.ru';
  static bool isTrustedMeshUri(Uri uri) => isDiaryOrigin(uri) ||
      safeHttps(uri) && uri.host == 'uchebnik.mos.ru';
  static bool _libraryApi(Uri uri) => safeHttps(uri) && uri.host == 'uchebnik.mos.ru' &&
      ['/cms/api/', '/search/api/', '/gateway/77/ej/plan/'].any(uri.path.startsWith);
  static Map<String,String> _apiHeaders(Uri uri, Map<String,String> headers) {
    if (isDiaryOrigin(uri)) return headers;
    if (_libraryApi(uri)) return {for (final e in headers.entries)
      if (const {'Authorization','Accept','Content-Type','X-Mes-Subsystem'}.contains(e.key)) e.key:e.value};
    throw const MeshApiException('Адрес не предназначен для запросов с сессией');
  }

  /// Identifies connectivity / offline errors so the app keeps showing cached data
  /// with an offline banner instead of dropping session state.
  static bool isNetworkError(Object error) {
    if (error is SocketException ||
        error is HandshakeException ||
        error is TimeoutException ||
        error is http.ClientException) {
      return true;
    }
    if (error is MeshApiException) {
      final code = error.statusCode;
      return code == null || code == 502 || code == 503 || code == 504;
    }
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('timed out');
  }

  Map<String, String> _headers(
    AuthSession session, {
    String? subsystem = 'familyweb',
    String? mesRole,
    bool includeAuthToken = true,
    bool includeBearer = true,
    bool includeProfileHeaders = true,
    bool includeCookies = true,
    bool mobileClientType = false,
    bool jsonBody = false,
  }) {
    final headers = <String, String>{
      'Accept': 'application/json, text/plain, */*',
    };
    if (includeBearer && session.token.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${session.token}';
    }
    if (includeAuthToken && session.token.isNotEmpty) {
      headers['Auth-Token'] = session.token;
    }
    if (subsystem != null && subsystem.isNotEmpty) {
      headers['X-Mes-Subsystem'] = subsystem;
    }
    if (mesRole != null && mesRole.isNotEmpty) {
      headers['X-Mes-Role'] = mesRole;
    }
    if (includeProfileHeaders) {
      final pid = session.profileId > 0 ? session.profileId : session.studentId;
      if (pid > 0) {
        headers['Profile-Id'] = '$pid';
      }
      headers['Profile-Type'] = session.normalizedRole;
      if (session.roleId.isNotEmpty) {
        headers['X-Mes-RoleId'] = session.roleId;
      }
    }
    if (mobileClientType) {
      headers['Client-Type'] = 'diary-mobile';
    }
    if (includeCookies && session.cookieHeader.isNotEmpty) {
      headers['Cookie'] = session.cookieHeader;
    }
    if (jsonBody) {
      headers['Content-Type'] = 'application/json;charset=UTF-8';
    }
    return headers;
  }

  Future<dynamic> _getJsonWithHeaders(
    Uri uri,
    Map<String, String> headers, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (!isTrustedMeshUri(uri)) {
      throw const MeshApiException(
        'Заблокирован запрос с токеном на недоверенный домен',
      );
    }
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers.addAll(_apiHeaders(uri, headers));
    final resp = await _http
        .send(request)
        .then(http.Response.fromStream)
        .timeout(timeout);
    if (resp.statusCode == 401) {
      throw const MeshApiException(
        'Сессия истекла, выполните вход заново',
        statusCode: 401,
      );
    }
    if (resp.statusCode == 403) {
      throw const MeshApiException(
        'Доступ к разделу ограничен (403)',
        statusCode: 403,
      );
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw MeshApiException(
        'Ошибка ответа МЭШ (${resp.statusCode})',
        statusCode: resp.statusCode,
      );
    }
    if (resp.bodyBytes.isEmpty) return null;
    final text = utf8.decode(resp.bodyBytes).trim();
    if (text.isEmpty) return null;
    return jsonDecode(text);
  }

  Future<dynamic> _getJson(
    Uri uri,
    AuthSession session, {
    String? subsystem = 'familyweb',
    String? mesRole,
    bool includeAuthToken = true,
    bool includeProfileHeaders = true,
    bool includeCookies = true,
    bool mobileClientType = false,
  }) {
    return _getJsonWithHeaders(
      uri,
      _headers(
        session,
        subsystem: subsystem,
        mesRole: mesRole,
        includeAuthToken: includeAuthToken,
        includeProfileHeaders: includeProfileHeaders,
        includeCookies: includeCookies,
        mobileClientType: mobileClientType,
      ),
    );
  }

  /// Verifies whether the user's token is genuinely expired (true = still alive, false = 401).
  /// Returns true on transient network errors so offline users are never falsely logged out.
  Future<bool> verifySessionAlive(AuthSession session) async {
    if (session.isDemo) return true;
    if (session.token.isEmpty) return false;
    if (session.isExpired) return false;
    try {
      await fetchProfile(session);
      return true;
    } on MeshApiException catch (e) {
      if (e.statusCode == 401) return false;
      return true;
    } catch (_) {
      return true;
    }
  }

  /// Renews the MESH `aupd_token` the same way the official web client does:
  /// `GET /v2/token/refresh?roleId=<id>&subsystem=<code>` with the current token
  /// as a Bearer credential. MESH answers with the **new JWT as plain text** in
  /// the body (no JSON, no `Set-Cookie`), which the browser then stores in the
  /// `aupd_token` cookie.
  ///
  /// Returns `null` when MESH refuses to renew (401/403), the answer is not a
  /// JWT, or the network is unavailable. Callers must keep the old session then.
  Future<AuthSession?> refreshSessionToken(
    AuthSession session, {
    String subsystem = 'familyweb',
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (session.isDemo || session.token.isEmpty) return null;

    final params = <String, String>{'subsystem': subsystem};
    final roleId = session.roleId.trim();
    if (RegExp(r'^[0-9]{1,12}$').hasMatch(roleId)) params['roleId'] = roleId;
    final uri = Uri.https(
      'school.mos.ru',
      '/v2/token/refresh',
      params,
    );

    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers.addAll(<String, String>{
        'Accept': 'application/json, text/plain, */*',
        'Authorization': 'Bearer ${session.token}',
        if (session.cookieHeader.isNotEmpty) 'Cookie': session.cookieHeader,
        'X-Mes-Subsystem': subsystem,
        if (session.roleId.isNotEmpty) 'X-Mes-RoleId': session.roleId,
        'Profile-Type': session.normalizedRole,
        if (session.profileId > 0) 'Profile-Id': '${session.profileId}',
      });

    final http.Response resp;
    try {
      resp = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } catch (_) {
      return null; // Offline / timeout: keep the current session untouched.
    }
    if (resp.statusCode != 200) return null;

    final token = _extractRenewedToken(utf8.decode(resp.bodyBytes, allowMalformed: true));
    if (token.isEmpty || token == session.token) return null;

    final renewed = session.copyWith(
      token: token,
      cookieHeader: _replaceCookieValue(session.cookieHeader, 'aupd_token', token),
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    final expiry = renewed.jwtExpiry;
    final previousExpiry = session.jwtExpiry;
    if (expiry == null || !expiry.isAfter(DateTime.now()) ||
        (previousExpiry != null && !expiry.isAfter(previousExpiry))) {
      return null;
    }
    return renewed;
  }

  /// MESH returns a bare JWT, but tolerate a JSON envelope (`{"token": "..."}`)
  /// in case the regional node changes its answer shape.
  static String _extractRenewedToken(String raw) {
    final text = raw.trim();
    if (text.isEmpty || text.length > 16384) return '';
    if (text.startsWith('{')) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) {
          for (final key in const ['token', 'aupd_token', 'accessToken', 'access_token']) {
            final candidate = decoded[key]?.toString().trim() ?? '';
            if (_looksLikeJwt(candidate)) return candidate;
          }
        }
      } catch (_) {}
      return '';
    }
    final unquoted = text.replaceAll('"', '').trim();
    return _looksLikeJwt(unquoted) ? unquoted : '';
  }

  static bool _looksLikeJwt(String value) =>
      value.length >= 40 &&
      value.length <= 16384 &&
      !RegExp(r'[\x00-\x20\x7f;]').hasMatch(value) &&
      value.split('.').length == 3;

  /// Rewrites one cookie inside a `name=value; name2=value2` header without
  /// touching the other cookies (the WebView keeps its own copy in sync later).
  static String _replaceCookieValue(
    String cookieHeader,
    String name,
    String value,
  ) {
    if (cookieHeader.isEmpty) return '$name=$value';
    final parts = cookieHeader
        .split(';')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    var replaced = false;
    for (var i = 0; i < parts.length; i++) {
      final idx = parts[i].indexOf('=');
      if (idx <= 0) continue;
      if (parts[i].substring(0, idx).trim() == name) {
        parts[i] = '$name=$value';
        replaced = true;
      }
    }
    if (!replaced) parts.add('$name=$value');
    return parts.join('; ');
  }

  StudentProfile? _tryParseProfile(dynamic decoded) {
    if (decoded is Map) {
      final p = StudentProfile.fromJson(Map<String, dynamic>.from(decoded));
      if (p.profileId > 0 || p.children.isNotEmpty) return p;
    } else if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      final p =
          StudentProfile.fromJson(Map<String, dynamic>.from(decoded.first as Map));
      if (p.profileId > 0 || p.children.isNotEmpty) return p;
    }
    return null;
  }

  Future<StudentProfile> fetchProfile(AuthSession session) async {
    StudentProfile? best;
    MeshApiException? lastAuthError;

    final attempts = <Future<dynamic> Function()>[
      () => _getJson(
            Uri.parse('$baseUrl/api/family/web/v1/profile'),
            session,
            subsystem: 'familyweb',
            includeAuthToken: false,
          ),
      () => _getJson(
            Uri.parse('$baseUrl/api/family/mobile/v1/profile'),
            session,
            subsystem: 'familymp',
            mobileClientType: true,
          ),
      () => _getJson(
            Uri.parse('$baseUrl/api/ej/core/family/v1/profile'),
            session,
            subsystem: 'familyweb',
          ),
    ];

    for (final run in attempts) {
      try {
        final decoded = await run();
        final parsed = _tryParseProfile(decoded);
        if (parsed != null) {
          if (best == null) {
            best = parsed;
          } else if (best.profileId == parsed.profileId &&
              best.role == parsed.role) {
            // The mobile and web endpoints need not order children identically.
            // Only fill a missing identifier from the *same* child's record.
            final byId = {
              for (final c in parsed.children)
                if (c.id > 0) c.id: c.contingentGuid
            };
            best = best.copyWith(children: [
              for (final c in best.children)
                if (c.contingentGuid.isEmpty && byId[c.id]?.isNotEmpty == true)
                  c.copyWith(contingentGuid: byId[c.id])
                else
                  c
            ]);
          }
          if (best.effectiveGuid.isNotEmpty && best.effectiveStudentId > 0) {
            return best;
          }
        }
      } on MeshApiException catch (e) {
        if (e.isAuthOrForbidden) lastAuthError = e;
      } catch (_) {}
    }

    // Fallback to OAuth userinfo or session.personGuid if profile omitted contingent_guid
    if (best != null && best.role == 'student' && best.effectiveGuid.isEmpty) {
      var fallbackGuid = session.normalizedRole == 'student' &&
              (session.studentId == 0 ||
                  session.studentId == best.effectiveStudentId)
          ? session.personGuid
          : '';
      if (fallbackGuid.isEmpty) {
        fallbackGuid = await _fetchUserInfoGuid(session);
      }
      if (fallbackGuid.isNotEmpty) {
        best = _injectGuid(best, fallbackGuid);
      }
      return best;
    }

    if (best != null) return best;
    if (lastAuthError != null) throw lastAuthError;
    throw const MeshApiException('Не удалось загрузить профиль МЭШ');
  }

  StudentProfile _injectGuid(StudentProfile prof, String guid) {
    final updatedChildren = prof.children
        .map((c) => c.id == prof.effectiveStudentId && c.contingentGuid.isEmpty
            ? c.copyWith(contingentGuid: guid)
            : c)
        .toList();
    return prof.copyWith(profileGuid: guid, children: updatedChildren);
  }

  Future<String> _fetchUserInfoGuid(AuthSession session) async {
    try {
      final decoded = await _getJson(
        Uri.parse('$baseUrl/v1/oauth/userinfo'),
        session,
        subsystem: 'familyweb',
        includeAuthToken: false,
      );
      if (decoded is Map) {
        for (final key in const [
          'mesh_id',
          'person_id',
          'contingent_guid',
          'guid',
        ]) {
          final v = (decoded[key] ?? '').toString().trim();
          if (v.length > 8 && v.contains('-')) return v;
        }
      }
    } catch (_) {}
    return '';
  }

  /// Parses `/api/eventcalendar/v1/api/events` JSON into sorted [LessonItem] list.
  static List<LessonItem> parseEventsPayload(
    dynamic decoded, {
    required String fallbackDate,
  }) {
    final List list;
    if (decoded is Map && decoded['response'] is List) {
      list = decoded['response'] as List;
    } else if (decoded is List) {
      list = decoded;
    } else {
      return const [];
    }

    final lessons = <LessonItem>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final ev = Map<String, dynamic>.from(raw);

      final startIso = (ev['start_at'] ?? ev['begin_at'] ?? '').toString().trim();
      final finishIso = (ev['finish_at'] ?? ev['end_at'] ?? '').toString().trim();
      final rawDate = (ev['date'] ?? '').toString().trim();

      final dateKey = startIso.length >= 10
          ? startIso.substring(0, 10)
          : (rawDate.length >= 10 ? rawDate.substring(0, 10) : fallbackDate);
      final startTime = startIso.length >= 16
          ? startIso.substring(11, 16)
          : (ev['begin_time'] ?? '').toString().trim();
      final endTime = finishIso.length >= 16
          ? finishIso.substring(11, 16)
          : (ev['end_time'] ?? '').toString().trim();

      final subjectRaw =
          (ev['subject_name'] ?? ev['title'] ?? ev['name'] ?? '').toString().trim();
      if (subjectRaw.isEmpty) continue;

      final roomNumber = _cleanNullable(ev['room_number']);
      final roomName = _cleanNullable(ev['room_name']);
      String room = '';
      if (roomNumber.isNotEmpty) {
        room = roomNumber.toLowerCase().startsWith('каб')
            ? roomNumber
            : 'каб. $roomNumber';
      } else if (roomName.isNotEmpty) {
        room = RegExp(r'^\d+[а-яa-z]?$', caseSensitive: false).hasMatch(roomName)
            ? 'каб. $roomName'
            : roomName;
      }

      final teacherMap = ev['teacher'] is Map
          ? Map<String, dynamic>.from(ev['teacher'] as Map)
          : (ev['author'] is Map
              ? Map<String, dynamic>.from(ev['author'] as Map)
              : null);
      final teacherName = formatTeacherFromMap(teacherMap);

      final hwMap = ev['homework'] is Map
          ? Map<String, dynamic>.from(ev['homework'] as Map)
          : null;
      final descs = (hwMap?['descriptions'] as List? ?? const [])
          .map((d) => _cleanNullable(d))
          .where((d) => d.isNotEmpty)
          .toList();

      int? hwEntryId;
      int? hwEntryStudentId;
      final attachments = <LessonAttachment>[];
      final entries = hwMap?['entries'] as List? ?? const [];
      for (final e in entries) {
        if (e is Map) {
          hwEntryId ??= (e['homework_entry_id'] as num?)?.toInt();
          hwEntryStudentId ??= (e['homework_entry_student_id'] as num?)?.toInt();
          final d = _cleanNullable(e['description']);
          if (d.isNotEmpty && !descs.contains(d)) descs.add(d);
          for (final att in (e['attachments'] as List? ?? const [])) {
            if (att is Map) {
              attachments.add(
                LessonAttachment.fromJson(
                  Map<String, dynamic>.from(att),
                  homeworkEntryStudentId: hwEntryStudentId,
                ),
              );
            }
          }
        }
      }

      final totalCnt = (hwMap?['total_count'] as num?)?.toInt() ?? 0;
      final execCnt = (hwMap?['execute_count'] as num?)?.toInt() ?? 0;

      int countExecute = 0;
      int countLearn = 0;
      final hwMats = hwMap?['materials'];
      if (hwMats is Map) {
        countExecute = (hwMats['count_execute'] as num?)?.toInt() ?? 0;
        countLearn = (hwMats['count_learn'] as num?)?.toInt() ?? 0;
      }

      final subjectId = (ev['subject_id'] as num?)?.toInt() ?? 0;
      final marksList = <MarkItem>[];
      final rawMarks = ev['marks'];
      if (rawMarks is List) {
        for (final m in rawMarks) {
          if (m is Map) {
            final mapCopy = Map<String, dynamic>.from(m);
            mapCopy.putIfAbsent('date', () => dateKey);
            marksList.add(
              MarkItem.fromJson(
                mapCopy,
                fallbackSubject: subjectRaw,
                fallbackSubjectId: subjectId,
              ),
            );
          }
        }
        marksList.sort(MarkItem.compareChronological);
      }

      final lessonType = _cleanNullable(ev['lesson_type']).toUpperCase();
      final isReplaced = ev['replaced'] == true ||
          ev['is_replacement'] == true ||
          lessonType == 'REPLACED';
      // IMPORTANT: `is_missed_lesson` means student absence, NOT lesson cancellation!
      final isCanceled = ev['cancelled'] == true || ev['is_cancelled'] == true;
      final isMissed = !isCanceled &&
          (ev['is_missed_lesson'] == true ||
              ev['absence_reason_id'] != null ||
              ev['nonattendance_reason_id'] != null);

      final idStr = _cleanNullable(ev['id']);
      final sourceIdStr = _cleanNullable(ev['source_id']);

      // Fresh timetable comparisons require explicit PLAN and same-day wire
      // timestamps; the normal UI still tolerates legacy fallback fields.
      final explicitDateTime = RegExp(
        r'^\d{4}-\d{2}-\d{2}[T ](?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?(?:Z|[+-](?:0\d|1[0-4]):?[0-5]\d)?$',
      );
      final explicitClock = RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$');
      final explicitTimes =
          (explicitDateTime.hasMatch(startIso) &&
              explicitDateTime.hasMatch(finishIso) &&
              startIso.substring(0, 10) == finishIso.substring(0, 10)) ||
          (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rawDate) &&
              startIso.isEmpty && finishIso.isEmpty &&
              explicitClock.hasMatch(startTime) && explicitClock.hasMatch(endTime));
      final officialTimetableEvidence =
          _cleanNullable(ev['source']) == 'PLAN' && explicitTimes;

      lessons.add(
        LessonItem(
          id: idStr.isNotEmpty ? idStr : sourceIdStr,
          sourceId: sourceIdStr.isNotEmpty ? sourceIdStr : idStr,
          subjectId: subjectId,
          subjectName: subjectRaw,
          date: dateKey,
          startTime: startTime,
          endTime: endTime,
          room: room,
          address: _cleanNullable(ev['building_name'] ?? ev['address']),
          teacherName: teacherName,
          isReplacement: isReplaced,
          isCanceled: isCanceled,
          isMissed: isMissed,
          source: _cleanNullable(ev['source']).isNotEmpty
              ? _cleanNullable(ev['source'])
              : 'PLAN',
          courseLessonType: _cleanNullable(ev['course_lesson_type']),
          linkToJoin: _cleanNullable(ev['link_to_join']),
          homeworkText: descs.join('\n'),
          homeworkEntryId: hwEntryId,
          homeworkEntryStudentId: hwEntryStudentId,
          homeworkDone: totalCnt > 0 && execCnt >= totalCnt,
          hwCountExecute: countExecute,
          hwCountLearn: countLearn,
          attachments: attachments,
          marks: marksList,
          officialTimetableEvidence: officialTimetableEvidence,
        ),
      );
    }

    lessons.sort((a, b) {
      final d = a.date.compareTo(b.date);
      if (d != 0) return d;
      final s = a.startTime.compareTo(b.startTime);
      if (s != 0) return s;
      return a.endTime.compareTo(b.endTime);
    });
    return lessons;
  }

  /// Loads student schedule via `/api/eventcalendar/v1/api/events`.
  /// Sends mandatory `X-Mes-Role` and matches exact `school.mos.ru` query contracts,
  /// with automatic fallback across `familyweb` and `familymp` header sets.
  Future<List<LessonItem>> fetchEvents(
    AuthSession session, {
    required String personGuid,
    required String beginDate,
    required String endDate,
  }) async {
    final cleanGuid = personGuid.trim();
    if (cleanGuid.isEmpty) {
      throw const MeshApiException('Не найден идентификатор ученика (person_id)');
    }

    final fullUri = Uri.parse('$baseUrl/api/eventcalendar/v1/api/events').replace(
      queryParameters: {
        'person_ids': cleanGuid,
        'begin_date': beginDate,
        'end_date': endDate,
        'expand': _eventExpandFull,
        'source_types': _eventSourceTypes,
      },
    );

    final mobileUri =
        Uri.parse('$baseUrl/api/eventcalendar/v1/api/events').replace(
      queryParameters: {
        'person_ids': cleanGuid,
        'begin_date': beginDate,
        'end_date': endDate,
        'expand': 'marks,homework',
      },
    );

    final candidates = <({Uri uri, Map<String, String> headers})>[
      // 1. Exact browser `school.mos.ru` + `schoolmospy` contract (`X-Mes-Role: student`)
      (
        uri: fullUri,
        headers: _headers(
          session,
          subsystem: 'familyweb',
          mesRole: 'student',
          includeAuthToken: false,
        ),
      ),
      // 2. Parent accounts may require `X-Mes-Role: parent` on `familyweb`
      if (session.normalizedRole == 'parent')
        (
          uri: fullUri,
          headers: _headers(
            session,
            subsystem: 'familyweb',
            mesRole: 'parent',
            includeAuthToken: false,
          ),
        ),
      // 3. Official mobile `familymp` contract (`Bearer` + `X-Mes-Role: student` + `Client-Type: diary-mobile`)
      (
        uri: fullUri,
        headers: _headers(
          session,
          subsystem: 'familymp',
          mesRole: 'student',
          includeAuthToken: false,
          includeProfileHeaders: false,
          includeCookies: false,
          mobileClientType: true,
        ),
      ),
      // 4. Minimal expand query fallback (`familymp` + `familyweb`)
      (
        uri: mobileUri,
        headers: _headers(
          session,
          subsystem: 'familymp',
          mesRole: session.normalizedRole,
          includeAuthToken: false,
          includeProfileHeaders: false,
          includeCookies: false,
          mobileClientType: true,
        ),
      ),
      (
        uri: mobileUri,
        headers: _headers(
          session,
          subsystem: 'familyweb',
          mesRole: session.normalizedRole,
          includeAuthToken: true,
        ),
      ),
    ];

    Object? lastError;
    for (final candidate in candidates) {
      try {
        final decoded = await _getJsonWithHeaders(candidate.uri, candidate.headers);
        if (decoded is Map && decoded.containsKey('response')) {
          return parseEventsPayload(decoded, fallbackDate: beginDate);
        }
        if (decoded is List) {
          return parseEventsPayload(decoded, fallbackDate: beginDate);
        }
      } catch (e) {
        lastError = e;
      }
    }

    if (lastError != null) throw lastError;
    return const [];
  }

  /// Parses `/api/family/web/v1/lesson_schedule_items/{id}` and merges into [base].
  static LessonItem mergeLessonDetailsJson(
    LessonItem base,
    Map<String, dynamic> detailMap,
  ) {
    final teacherObj = detailMap['teacher'] is Map
        ? Map<String, dynamic>.from(detailMap['teacher'] as Map)
        : null;
    final fullTeacher = formatTeacherFromMap(teacherObj);

    final lessonHws = detailMap['lesson_homeworks'] as List? ?? const [];
    int? hwEntryId = base.homeworkEntryId;
    int? hwEntryStudentId = base.homeworkEntryStudentId;
    bool hwDone = base.homeworkDone;
    final hwTexts = <String>[];
    final attachments = <LessonAttachment>[];
    final seenAttKeys = <String>{};
    final materials = <CdzMaterial>[];
    final seenMatKeys = <String>{};

    void addAttachment(LessonAttachment a) {
      final k = '${a.id}|${a.url}|${a.name}';
      if (seenAttKeys.add(k)) attachments.add(a);
    }

    void addMaterial(CdzMaterial m) {
      final k = m.uuid.isNotEmpty ? m.uuid : '${m.id}|${m.title}';
      if (k.isNotEmpty && seenMatKeys.add(k)) materials.add(m);
    }

    for (final hwRaw in lessonHws) {
      if (hwRaw is! Map) continue;
      final hw = Map<String, dynamic>.from(hwRaw);
      final curEntryId = (hw['homework_entry_id'] as num?)?.toInt();
      final curStuId = (hw['homework_entry_student_id'] as num?)?.toInt();
      hwEntryId ??= curEntryId;
      hwEntryStudentId ??= curStuId;
      if (hw['is_done'] == true) hwDone = true;

      final txt = _cleanNullable(hw['homework'] ?? hw['description']);
      if (txt.isNotEmpty && !hwTexts.contains(txt)) hwTexts.add(txt);

      for (final att in (hw['attachments'] as List? ?? const [])) {
        if (att is Map) {
          addAttachment(
            LessonAttachment.fromJson(
              Map<String, dynamic>.from(att),
              homeworkEntryStudentId: curStuId ?? hwEntryStudentId,
            ),
          );
        }
      }

      void ingestAdditionalMaterial(
        Map<String, dynamic> m, {
        int? entryId,
        int? stuId,
        String? fallbackMode,
        required String fallbackPurpose,
      }) {
        final nestedItems = m['items'];
        if (nestedItems is List && nestedItems.isNotEmpty) {
          for (final subRaw in nestedItems) {
            if (subRaw is! Map) continue;
            final mergedItem = <String, dynamic>{
              if (m['type'] != null) 'type': m['type'],
              if (m['type_name'] != null) 'type_name': m['type_name'],
              if (m['action_id'] != null) 'action_id': m['action_id'],
              if (m['action_name'] != null) 'action_name': m['action_name'],
              if (m['selected_mode'] != null) 'selected_mode': m['selected_mode'],
              ...Map<String, dynamic>.from(subRaw),
            };
            if (CdzMaterial.isAttachmentEntry(mergedItem)) {
              addAttachment(
                LessonAttachment.fromJson(
                  mergedItem,
                  homeworkEntryStudentId: stuId,
                ),
              );
            } else {
              final parsed = CdzMaterial.fromJson(
                mergedItem,
                homeworkEntryId: entryId,
                homeworkEntryStudentId: stuId,
                fallbackMode: fallbackMode,
                fallbackPurpose: fallbackPurpose,
              );
              if (parsed.uuid.isNotEmpty || parsed.title.isNotEmpty) {
                addMaterial(parsed);
              }
            }
          }
          return;
        }

        if (CdzMaterial.isAttachmentEntry(m)) {
          addAttachment(
            LessonAttachment.fromJson(
              m,
              homeworkEntryStudentId: stuId,
            ),
          );
        } else {
          final parsed = CdzMaterial.fromJson(
            m,
            homeworkEntryId: entryId,
            homeworkEntryStudentId: stuId,
            fallbackMode: fallbackMode,
            fallbackPurpose: fallbackPurpose,
          );
          if (parsed.uuid.isNotEmpty || parsed.title.isNotEmpty) {
            addMaterial(parsed);
          }
        }
      }

      // In real MESH, teacher files arrive in `additional_materials` with `type: "attachments"`
      // (either flat in `familyweb` or grouped under `items[]` in `familymp`).
      final rawAdd = (hw['additional_materials'] as List?) ??
          (hw['materials'] as List?) ??
          const [];
      for (final matRaw in rawAdd) {
        if (matRaw is! Map) continue;
        ingestAdditionalMaterial(
          Map<String, dynamic>.from(matRaw),
          entryId: curEntryId ?? hwEntryId,
          stuId: curStuId ?? hwEntryStudentId,
          fallbackPurpose: 'for_home',
        );
      }
    }

    // Extract topic, ЕГЭ/ОГЭ task numbers, and lesson-level materials from `details`
    String topic = '';
    final egeTasks = <String>[];
    final detailsObj = detailMap['details'] is Map
        ? Map<String, dynamic>.from(detailMap['details'] as Map)
        : null;
    if (detailsObj != null) {
      topic = _cleanNullable(detailsObj['lesson_topic']);
      final theme = detailsObj['theme'] is Map
          ? Map<String, dynamic>.from(detailsObj['theme'] as Map)
          : null;
      if (theme != null) {
        if (topic.isEmpty) {
          topic = _cleanNullable(theme['title']);
        }
        final frames = theme['theme_frames'] as List? ?? const [];
        final frameTitles = <String>[];
        for (final f in frames) {
          if (f is! Map) continue;
          final ft = _cleanNullable(f['title']);
          if (ft.isNotEmpty && !frameTitles.contains(ft)) frameTitles.add(ft);
          for (final taskField in const ['ege_task_name', 'oge_task_name']) {
            final rawTasks = f[taskField];
            if (rawTasks is List) {
              for (final t in rawTasks) {
                final ts = _cleanNullable(t);
                if (ts.isNotEmpty && !egeTasks.contains(ts)) egeTasks.add(ts);
              }
            }
          }
        }
        if (topic.isEmpty && frameTitles.isNotEmpty) {
          topic = frameTitles.join(' · ');
        }
      }

      for (final matRaw
          in (detailsObj['additional_materials'] as List? ?? const [])) {
        if (matRaw is! Map) continue;
        final m = Map<String, dynamic>.from(matRaw);
        if (CdzMaterial.isAttachmentEntry(m)) {
          addAttachment(
            LessonAttachment.fromJson(
              m,
              homeworkEntryStudentId: hwEntryStudentId,
            ),
          );
        } else {
          final parsed = CdzMaterial.fromJson(
            m,
            homeworkEntryId: hwEntryId,
            homeworkEntryStudentId: hwEntryStudentId,
            fallbackMode: 'learn',
            fallbackPurpose: 'for_lesson',
          );
          if (parsed.uuid.isNotEmpty || parsed.title.isNotEmpty) {
            addMaterial(parsed);
          }
        }
      }
    }

    if (topic.isEmpty) {
      final progMap = detailMap['lesson_education_program'] as Map?;
      topic = _cleanNullable(
        progMap?['theme_title'] ?? detailMap['lesson_topic'] ?? detailMap['topic'],
      );
    }

    // Merge marks if lesson details contain any
    var mergedMarks = base.marks;
    if (mergedMarks.isEmpty && detailMap['marks'] is List) {
      final parsed = (detailMap['marks'] as List)
          .whereType<Map>()
          .map((m) {
            final copy = Map<String, dynamic>.from(m);
            copy.putIfAbsent('date', () => base.date);
            return MarkItem.fromJson(
              copy,
              fallbackSubject: base.subjectName,
              fallbackSubjectId: base.subjectId,
            );
          })
          .toList()
        ..sort(MarkItem.compareChronological);
      if (parsed.isNotEmpty) mergedMarks = parsed;
    }

    final roomNum = _cleanNullable(detailMap['room_number']);
    final building = _cleanNullable(detailMap['building_name'] ?? detailMap['address']);
    final lessonType = _cleanNullable(detailMap['lesson_type']).toUpperCase();
    final courseType = _cleanNullable(detailMap['course_lesson_type']);

    return base.copyWith(
      teacherName: fullTeacher.isNotEmpty ? fullTeacher : base.teacherName,
      isReplacement: detailMap['replaced'] == true ||
          lessonType == 'REPLACED' ||
          base.isReplacement,
      room: roomNum.isNotEmpty ? 'каб. $roomNum' : base.room,
      address: building.isNotEmpty ? building : base.address,
      courseLessonType:
          courseType.isNotEmpty ? courseType : base.courseLessonType,
      lessonTopic: topic.isNotEmpty ? topic : base.lessonTopic,
      egeTasks: egeTasks.isNotEmpty ? egeTasks : base.egeTasks,
      homeworkText: hwTexts.isNotEmpty ? hwTexts.join('\n\n') : base.homeworkText,
      homeworkEntryId: hwEntryId,
      homeworkEntryStudentId: hwEntryStudentId,
      homeworkDone: hwDone,
      attachments: attachments.isNotEmpty ? attachments : base.attachments,
      materials: materials.isNotEmpty ? materials : base.materials,
      marks: mergedMarks,
      detailsLoaded: true,
    );
  }

  Future<LessonItem> fetchLessonDetails(
    AuthSession session,
    LessonItem base, {
    required int studentId,
    required String personGuid,
    bool loadLrs = true,
  }) async {
    final itemId = base.scheduleItemId;
    if (itemId.isEmpty || studentId <= 0) {
      return base.copyWith(detailsLoaded: true);
    }

    final mappedType =
        base.source == 'EC' ? 'EC' : (base.source == 'AE' ? 'AE' : 'OO');
    final candidateTypes =
        mappedType == 'OO' ? const ['OO'] : <String>[mappedType, 'OO'];

    Map<String, dynamic>? detailMap;
    for (final t in candidateTypes) {
      try {
        final uri =
            Uri.parse('$baseUrl/api/family/web/v1/lesson_schedule_items/$itemId')
                .replace(
          queryParameters: {
            'student_id': '$studentId',
            'type': t,
            if (personGuid.isNotEmpty) 'person_id': personGuid,
          },
        );
        final resp = await _getJson(
          uri,
          session,
          subsystem: 'familyweb',
          includeAuthToken: false,
        );
        if (resp is Map) {
          detailMap = Map<String, dynamic>.from(resp);
          break;
        }
      } catch (_) {}
    }

    if (detailMap == null) {
      try {
        final uri = Uri.parse(
          '$baseUrl/api/family/mobile/v1/lesson_schedule_items/$itemId',
        ).replace(queryParameters: {'student_id': '$studentId'});
        final resp = await _getJson(
          uri,
          session,
          subsystem: 'familymp',
          mobileClientType: true,
        );
        if (resp is Map) detailMap = Map<String, dynamic>.from(resp);
      } catch (_) {}
    }

    if (detailMap == null) return base.copyWith(detailsLoaded: true);

    var merged = mergeLessonDetailsJson(base, detailMap);

    // Enrich unresolved materials via `/api/family/materials/v1/additional_materials`
    final unresolved = merged.materials
        .where((m) => m.uuid.isNotEmpty && m.bestDirectUrl.isEmpty)
        .toList();
    if (unresolved.isNotEmpty) {
      final resolvedByUuid = await resolveAdditionalMaterials(session, unresolved);
      if (resolvedByUuid.isNotEmpty) {
        final enrichedMats = merged.materials.map((m) {
          final hit = resolvedByUuid[m.uuid];
          if (hit == null) return m;
          return m.copyWith(
            title: m.title.isEmpty || m.title == 'Материал ЦДЗ' ? hit.title : m.title,
            type: m.type.isEmpty ? hit.type : m.type,
            typeName: m.typeName.isEmpty ? hit.typeName : m.typeName,
            actionId: m.actionId == 0 ? hit.actionId : m.actionId,
            actionName: m.actionName.isEmpty ? hit.actionName : m.actionName,
            selectedMode:
                m.selectedMode.isEmpty ? hit.selectedMode : m.selectedMode,
            launchUrl: hit.launchUrl.isNotEmpty ? hit.launchUrl : m.launchUrl,
            viewUrl: hit.viewUrl.isNotEmpty ? hit.viewUrl : m.viewUrl,
          );
        }).toList();
        merged = merged.copyWith(materials: enrichedMats);
      }
    }

    // Fetch exact per-material LRS scores for ЦДЗ tests
    if (loadLrs && personGuid.isNotEmpty) {
      final tests = merged.testMaterials;
      if (tests.isNotEmpty) {
        final lrsMap = await fetchLrsResultsForLesson(
          session,
          lesson: merged,
          personGuid: personGuid,
        );
        if (lrsMap.isNotEmpty) {
          merged = merged.copyWith(
            lrsResults: {...merged.lrsResults, ...lrsMap},
          );
        }
      }
    }

    return merged;
  }

  /// Parses `POST /api/family/materials/v1/additional_materials` response
  /// (`additional_materials[].material_groups[].materials[]`), matching `mesh-api.json` & v2.2.0.
  static Map<String, CdzMaterial> parseAdditionalMaterialsResponse(dynamic data) {
    final out = <String, CdzMaterial>{};
    if (data is! Map) return out;
    final blocks = data['additional_materials'];
    if (blocks is! List) return out;

    for (final block in blocks) {
      if (block is! Map) continue;
      final purpose = _cleanNullable(block['purpose']).isNotEmpty
          ? _cleanNullable(block['purpose'])
          : 'for_home';
      final groups = block['material_groups'] as List? ?? const [];
      for (final grp in groups) {
        if (grp is! Map) continue;
        final mode = _cleanNullable(grp['selected_mode']);
        final hwStuId = (grp['homework_entry_student_id'] as num?)?.toInt();
        final mats = grp['materials'] as List? ?? const [];
        for (final rawM in mats) {
          if (rawM is! Map) continue;
          final m = Map<String, dynamic>.from(rawM);
          if (CdzMaterial.isAttachmentEntry(m)) continue;
          final parsed = CdzMaterial.fromJson(
            m,
            homeworkEntryStudentId: hwStuId,
            fallbackMode: mode,
            fallbackPurpose: purpose,
          );
          if (parsed.uuid.isNotEmpty) {
            out[parsed.uuid] = parsed;
          }
        }
      }
    }
    return out;
  }

  Future<Map<String, CdzMaterial>> resolveAdditionalMaterials(
    AuthSession session,
    List<CdzMaterial> items,
  ) async {
    final payloadItems = <Map<String, dynamic>>[];
    for (final it in items) {
      if (it.uuid.isEmpty) continue;
      final purpose =
          (it.purpose.isNotEmpty && it.purpose != 'for_homework')
              ? it.purpose
              : 'for_home';
      final entry = <String, dynamic>{
        'uuid': it.uuid,
        'purpose': purpose,
        'selected_mode': it.selectedMode.isNotEmpty
            ? it.selectedMode
            : (purpose == 'for_lesson' ? 'learn' : 'execute'),
      };
      if (purpose == 'for_home' &&
          it.homeworkEntryStudentId != null &&
          it.homeworkEntryStudentId! > 0) {
        entry['homework_entry_student_id'] = it.homeworkEntryStudentId;
      }
      payloadItems.add(entry);
    }
    if (payloadItems.isEmpty) return const {};

    try {
      final resp = await _http
          .post(
            Uri.parse('$baseUrl/api/family/materials/v1/additional_materials'),
            headers: _headers(
              session,
              subsystem: 'familyweb',
              includeAuthToken: false,
              jsonBody: true,
            ),
            body: jsonEncode({'materials': payloadItems}),
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode < 200 || resp.statusCode >= 300) return const {};
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      return parseAdditionalMaterialsResponse(decoded);
    } catch (_) {
      return const {};
    }
  }

  /// Parses signed launch URL text from `/api/ej/partners/v1/homeworks/launch`,
  /// including relative `/api/launcher/v1/launch?...&context=...&registration=...` URLs.
  static String? parseLaunchResponseText(String rawText) {
    var raw = rawText.trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith('"')) {
      try {
        final decoded = jsonDecode(raw);
        raw = decoded?.toString().trim() ?? '';
      } catch (_) {
        raw = raw.replaceAll(RegExp(r'^"|"$'), '').trim();
      }
    } else if (raw.startsWith('{')) {
      try {
        final obj = jsonDecode(raw);
        if (obj is Map) {
          raw = (obj['url'] ??
                  obj['launch_url'] ??
                  obj['launchUrl'] ??
                  obj['lrsLaunch'] ??
                  obj['redirect_url'] ??
                  obj['link'] ??
                  obj['data'] ??
                  '')
              .toString()
              .trim();
        }
      } catch (_) {
        return null;
      }
    }
    if (raw.isEmpty || raw == 'null') return null;
    if (raw.startsWith('/')) {
      raw = '$baseUrl$raw';
    }
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      return null;
    }
    return appendMeshUtmParams(raw);
  }

  static String appendMeshUtmParams(String rawUrl) {
    final resolved = rawUrl.startsWith('/') ? '$baseUrl$rawUrl' : rawUrl;
    try {
      final uri = Uri.parse(resolved);
      if (uri.scheme != 'http' && uri.scheme != 'https') return resolved;
      final qp = Map<String, String>.from(uri.queryParameters);
      qp.putIfAbsent('utm_source', () => 'familyw');
      qp.putIfAbsent('utm_medium', () => 'lesson');
      qp.putIfAbsent('utm_campaign', () => '1');
      return uri.replace(queryParameters: qp).toString();
    } catch (_) {
      return resolved;
    }
  }

  /// Launches a ЦДЗ test or study material using verified extension v2.2.0 contracts:
  /// captures HTTP 302 body/Location signed URLs without auto-redirecting,
  /// retries without `Auth-Token` and via `familymp`, and never opens unsigned `/exam/challenge/`.
  Future<String?> launchCdzMaterial(
    AuthSession session, {
    required CdzMaterial material,
    int? homeworkEntryId,
  }) async {
    // Secondary learn materials already expose `/api/launcher/v1/launch` via additional_materials
    if (material.isSecondaryMaterial && material.bestDirectUrl.isNotEmpty) {
      return appendMeshUtmParams(material.bestDirectUrl);
    }

    final entryId = material.homeworkEntryId ?? homeworkEntryId;
    final matUuid = material.uuid.isNotEmpty ? material.uuid : material.id;

    if (entryId != null && entryId > 0 && matUuid.isNotEmpty) {
      final uri =
          Uri.parse('$baseUrl/api/ej/partners/v1/homeworks/launch').replace(
        queryParameters: {
          'homework_entry_id': '$entryId',
          'material_id': matUuid,
        },
      );

      final headerAttempts = <Map<String, String>>[
        _headers(
          session,
          subsystem: 'familyweb',
          includeAuthToken: false,
          jsonBody: true,
        ),
        _headers(
          session,
          subsystem: 'familyweb',
          includeAuthToken: true,
          jsonBody: true,
        ),
        _headers(
          session,
          subsystem: 'familymp',
          includeAuthToken: true,
          mobileClientType: true,
        ),
      ];

      for (final hdrs in headerAttempts) {
        try {
          final req = http.Request('GET', uri)
            ..followRedirects = false
            ..headers.addAll(hdrs);
          final streamed =
              await _http.send(req).timeout(const Duration(seconds: 15));
          final resp = await http.Response.fromStream(streamed);
          // MESH returns HTTP 302 with signed URL in body (any 200..399 is valid)
          if (resp.statusCode >= 200 && resp.statusCode < 400) {
            final body = utf8.decode(resp.bodyBytes);
            final loc = resp.headers['location'] ?? '';
            final parsed =
                parseLaunchResponseText(body) ?? parseLaunchResponseText(loc);
            if (parsed != null && CdzMaterial.isSafeDirectUrl(parsed)) {
              return parsed;
            }
          }
        } catch (_) {}
      }
    }

    // Fallback to signed direct URL (never opens raw unsigned `/exam/challenge/...`)
    if (material.bestDirectUrl.isNotEmpty) {
      return appendMeshUtmParams(material.bestDirectUrl);
    }

    // Resolve via `/api/family/materials/v1/additional_materials` on demand
    if (material.uuid.isNotEmpty) {
      final resolved = await resolveAdditionalMaterials(session, [material]);
      final hit = resolved[material.uuid];
      if (hit != null && hit.bestDirectUrl.isNotEmpty) {
        return appendMeshUtmParams(hit.bestDirectUrl);
      }
    }

    return null;
  }

  /// Exact extension v2.2.0 LRS results request:
  /// `GET /api/lrs/v2/results?context={"material_id","person_id","work_type":"1","work_id"}&size=20`
  Future<LrsResult?> fetchLrsResultForMaterial(
    AuthSession session, {
    required String personGuid,
    required int homeworkEntryId,
    required String materialUuid,
  }) async {
    if (personGuid.isEmpty || homeworkEntryId <= 0 || materialUuid.isEmpty) {
      return null;
    }
    try {
      final contextJson = jsonEncode({
        'material_id': materialUuid,
        'person_id': personGuid,
        'work_type': '1',
        'work_id': homeworkEntryId,
      });
      final uri = Uri.parse('$baseUrl/api/lrs/v2/results').replace(
        queryParameters: {
          'context': contextJson,
          'size': '20',
        },
      );
      final decoded = await _getJson(
        uri,
        session,
        subsystem: 'familyweb',
        includeAuthToken: false,
      );
      return LrsResult.fromApiResponse(decoded, materialId: materialUuid);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, LrsResult>> fetchLrsResultsForLesson(
    AuthSession session, {
    required LessonItem lesson,
    required String personGuid,
  }) async {
    if (personGuid.isEmpty) return const {};
    final out = <String, LrsResult>{};
    final futures = <Future<void>>[];

    for (final mat in lesson.testMaterials) {
      final workId = mat.homeworkEntryId ?? lesson.homeworkEntryId;
      if (workId == null || workId <= 0 || mat.uuid.isEmpty) continue;
      futures.add(() async {
        final res = await fetchLrsResultForMaterial(
          session,
          personGuid: personGuid,
          homeworkEntryId: workId,
          materialUuid: mat.uuid,
        );
        if (res != null) {
          out[mat.lookupKey] = res;
        }
      }());
    }

    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
    return out;
  }

  /// Loads marks by subject via `/api/family/mobile/v1/subject_marks` (with full periods,
  /// targets, and exact lesson dates) and guarantees strict chronological order (oldest -> newest).
  Future<List<SubjectMarksSummary>> fetchSubjectMarks(
    AuthSession session, {
    required int studentId,
  }) async {
    if (studentId <= 0) return const [];

    // 1. Primary: full subject_marks with all attestation periods and exact mark dates
    try {
      final fullUri =
          Uri.parse('$baseUrl/api/family/mobile/v1/subject_marks').replace(
        queryParameters: {'student_id': '$studentId'},
      );
      final fullJson = await _getJson(
        fullUri,
        session,
        subsystem: 'familymp',
        mobileClientType: true,
      );
      if (fullJson is Map && fullJson['payload'] is List) {
        final subjects = (fullJson['payload'] as List)
            .whereType<Map>()
            .map((raw) =>
                SubjectMarksSummary.fromJson(Map<String, dynamic>.from(raw)))
            .toList();
        if (subjects.isNotEmpty) return subjects;
      }
    } catch (_) {}

    // 2. Fallback: combine flat marks list + `subject_marks/short`, sorted oldest -> newest
    final rawMarksById = <String, Map<String, dynamic>>{};
    final now = DateTime.now();
    final yearStart = now.month >= 8 ? now.year : now.year - 1;
    final fromStr = '$yearStart-08-01';
    final toStr = MeshDateUtils.toIsoDate(now.add(const Duration(days: 1)));

    for (final ep in const [
      (path: '/api/family/web/v1/marks', sub: 'familyweb', mob: false),
      (path: '/api/family/mobile/v1/marks', sub: 'familymp', mob: true),
    ]) {
      try {
        final marksUri = Uri.parse('$baseUrl${ep.path}').replace(
          queryParameters: {
            'student_id': '$studentId',
            'from': fromStr,
            'to': toStr,
          },
        );
        final marksJson = await _getJson(
          marksUri,
          session,
          subsystem: ep.sub,
          includeAuthToken: ep.mob,
          mobileClientType: ep.mob,
        );
        if (marksJson is Map && marksJson['payload'] is List) {
          for (final item in (marksJson['payload'] as List)) {
            if (item is Map && item['id'] != null) {
              rawMarksById[item['id'].toString()] =
                  Map<String, dynamic>.from(item);
            }
          }
          if (rawMarksById.isNotEmpty) break;
        }
      } catch (_) {}
    }

    try {
      final shortUri =
          Uri.parse('$baseUrl/api/family/mobile/v1/subject_marks/short').replace(
        queryParameters: {'student_id': '$studentId'},
      );
      final shortJson = await _getJson(
        shortUri,
        session,
        subsystem: 'familymp',
        mobileClientType: true,
      );
      if (shortJson is Map && shortJson['payload'] is List) {
        final list = shortJson['payload'] as List;
        return list.whereType<Map>().map((rawSubj) {
          final parsed = SubjectMarksSummary.fromJson(
            Map<String, dynamic>.from(rawSubj),
          );
          if (parsed.marks.isNotEmpty) {
            final chrono = List<MarkItem>.from(parsed.marks)
              ..sort(MarkItem.compareChronological);
            return SubjectMarksSummary(
              subjectId: parsed.subjectId,
              subjectName: parsed.subjectName,
              serverAverage: parsed.serverAverage,
              dynamicTrend: parsed.dynamicTrend,
              finalMark: parsed.finalMark,
              yearMark: parsed.yearMark,
              marks: chrono,
              periods: parsed.periods,
            );
          }

          final matching = rawMarksById.values
              .where((m) {
                final mid = (m['subject_id'] as num?)?.toInt() ?? 0;
                final mName = (m['subject_name'] ?? '').toString();
                return (parsed.subjectId > 0 && mid == parsed.subjectId) ||
                    (parsed.subjectName.isNotEmpty &&
                        mName.toLowerCase() == parsed.subjectName.toLowerCase());
              })
              .map((m) => MarkItem.fromJson(m))
              .toList()
            ..sort(MarkItem.compareChronological);

          return SubjectMarksSummary(
            subjectId: parsed.subjectId,
            subjectName: parsed.subjectName,
            serverAverage: parsed.serverAverage,
            dynamicTrend: parsed.dynamicTrend,
            finalMark: parsed.finalMark,
            yearMark: parsed.yearMark,
            marks: matching,
            periods: parsed.periods,
          );
        }).toList();
      }
    } catch (_) {}

    if (rawMarksById.isNotEmpty) {
      final grouped = <String, List<MarkItem>>{};
      for (final raw in rawMarksById.values) {
        final item = MarkItem.fromJson(raw);
        final key = item.subjectName.isEmpty ? 'Предмет' : item.subjectName;
        grouped.putIfAbsent(key, () => []).add(item);
      }
      return grouped.entries.map((e) {
        final sorted = List<MarkItem>.from(e.value)
          ..sort(MarkItem.compareChronological);
        final sid = sorted.isNotEmpty ? sorted.first.subjectId : 0;
        return SubjectMarksSummary(
          subjectId: sid,
          subjectName: e.key,
          marks: sorted,
        );
      }).toList();
    }

    return const [];
  }

  Future<MarkDetails?> fetchMarkDetails(
    AuthSession session, {
    required String markId,
    required int studentId,
  }) async {
    if (markId.isEmpty || studentId <= 0) return null;
    for (final ep in const [
      (path: '/api/family/mobile/v1/marks', sub: 'familymp', mob: true),
      (path: '/api/family/web/v1/marks', sub: 'familyweb', mob: false),
    ]) {
      try {
        final uri = Uri.parse('$baseUrl${ep.path}/$markId').replace(
          queryParameters: {'student_id': '$studentId'},
        );
        final decoded = await _getJson(
          uri,
          session,
          subsystem: ep.sub,
          includeAuthToken: ep.mob,
          mobileClientType: ep.mob,
        );
        if (decoded is Map) {
          return MarkDetails.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }
    return null;
  }

  Future<List<HomeworkItem>> fetchHomeworks(
    AuthSession session, {
    required int studentId,
    required String from,
    required String to,
  }) async {
    if (studentId <= 0) return const [];

    final attempts = <Future<dynamic> Function()>[
      // 1. Full mobile homeworks (includes materials, attachments, homework_entry_id)
      () => _getJson(
            Uri.parse('$baseUrl/api/family/mobile/v1/homeworks').replace(
              queryParameters: {
                'student_id': '$studentId',
                'from': from,
                'to': to,
                'sort_column': 'date',
                'sort_direction': 'asc',
              },
            ),
            session,
            subsystem: 'familymp',
            mobileClientType: true,
          ),
      // 2. Full web homeworks
      () => _getJson(
            Uri.parse('$baseUrl/api/family/web/v1/homeworks').replace(
              queryParameters: {
                'student_id': '$studentId',
                'from': from,
                'to': to,
              },
            ),
            session,
            subsystem: 'familyweb',
            includeAuthToken: false,
          ),
      // 3. Short mobile fallback
      () => _getJson(
            Uri.parse('$baseUrl/api/family/mobile/v1/homeworks/short').replace(
              queryParameters: {
                'student_id': '$studentId',
                'from': from,
                'to': to,
              },
            ),
            session,
            subsystem: 'familymp',
            mobileClientType: true,
          ),
    ];

    for (final run in attempts) {
      try {
        final decoded = await run();
        if (decoded is Map && decoded['payload'] is List) {
          return (decoded['payload'] as List)
              .whereType<Map>()
              .map((e) => HomeworkItem.fromJson(Map<String, dynamic>.from(e)))
              .where((h) =>
                  h.description.isNotEmpty ||
                  h.materials.isNotEmpty ||
                  h.attachments.isNotEmpty)
              .toList();
        }
      } catch (_) {}
    }
    throw const MeshApiException('Не удалось загрузить задания за период');
  }

  Future<bool> setHomeworkDone(
    AuthSession session, {
    required int homeworkEntryStudentId,
    required bool done,
  }) async {
    for (final ep in const [
      (sub: 'familymp', path: 'mobile', mob: true),
      (sub: 'familyweb', path: 'web', mob: false),
    ]) {
      try {
        final uri = Uri.parse(
          '$baseUrl/api/family/${ep.path}/v1/homeworks/$homeworkEntryStudentId/done',
        );
        final headers = _headers(
          session,
          subsystem: ep.sub,
          includeAuthToken: ep.mob,
          mobileClientType: ep.mob,
        );
        final resp = done
            ? await _http
                .post(uri, headers: headers)
                .timeout(const Duration(seconds: 15))
            : await _http
                .delete(uri, headers: headers)
                .timeout(const Duration(seconds: 15));
        if (resp.statusCode >= 200 && resp.statusCode < 300) return true;
      } catch (_) {}
    }
    return false;
  }

  /// Exact extension v2.2.0 food response parser (`onDate`, `items[]`, fixed complex priority).
  static Map<String, List<MealComplex>> parseMealsMenuPayload(dynamic decoded) {
    final out = <String, List<MealComplex>>{};

    List<MealComplex> selectDayComplexes(List rawItems) {
      final all = rawItems
          .whereType<Map>()
          .map((m) => MealComplex.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      if (all.isEmpty) return const [];

      final picked = <MealComplex>[];
      for (final targetKind in const ['breakfast', 'lunch', 'snack']) {
        final candidates = all.where((c) => c.kind == targetKind).toList();
        if (candidates.isEmpty) continue;
        // Prefer fixed complex (!allowSelectItems) with non-empty dishes, matching v2.2.0
        final fixed = candidates
            .where((c) => !c.allowSelectItems && c.dishes.isNotEmpty)
            .toList();
        final withDishes = candidates.where((c) => c.dishes.isNotEmpty).toList();
        final chosen = fixed.isNotEmpty
            ? fixed.first
            : (withDishes.isNotEmpty ? withDishes.first : null);
        if (chosen != null) picked.add(chosen);
      }
      return picked;
    }

    void handleDayObject(Map day) {
      final rawDate = (day['onDate'] ?? day['date'] ?? '').toString().trim();
      if (rawDate.length < 10) return;
      final dateKey = rawDate.substring(0, 10);
      final rawList = day['items'] ?? day['complexes'];
      if (rawList is List) {
        final selected = selectDayComplexes(rawList);
        if (selected.isNotEmpty) out[dateKey] = selected;
      }
    }

    if (decoded is List) {
      for (final day in decoded) {
        if (day is Map) handleDayObject(day);
      }
    } else if (decoded is Map) {
      if (decoded['items'] is List) {
        final rawDate = (decoded['onDate'] ?? decoded['date'] ?? '').toString();
        if (rawDate.length >= 10) {
          handleDayObject(decoded);
        }
      }
      decoded.forEach((k, v) {
        final keyStr = k.toString();
        if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(keyStr) && v is List) {
          final selected = selectDayComplexes(v);
          if (selected.isNotEmpty) out[keyStr.substring(0, 10)] = selected;
        } else if (v is List &&
            (keyStr == 'days' || keyStr == 'data' || keyStr == 'payload')) {
          for (final day in v) {
            if (day is Map) handleDayObject(day);
          }
        }
      });
    }
    return out;
  }

  /// Fetches MESH Food complexes via verified `/api/food/meals/v3/menu/complexes`
  /// with JSON `clientId={"personId":"<guid>"}` and minimal-header retry on 401/403.
  Future<Map<String, List<MealComplex>>> fetchMealsMenu(
    AuthSession session, {
    required String personGuid,
    required String from,
    required String to,
  }) async {
    if (personGuid.isEmpty) return const {};

    final uri =
        Uri.parse('$baseUrl/api/food/meals/v3/menu/complexes').replace(
      queryParameters: {
        'clientId': jsonEncode({'personId': personGuid}),
        'from': from,
        'to': to,
        'withPreorder': 'in',
      },
    );

    final headerVariants = <Map<String, String>>[
      _headers(session, subsystem: 'familyweb', includeAuthToken: false),
      // Extension v2.2.0 retry: strip `x-mes-subsystem` if food gateway rejects it
      _headers(
        session,
        subsystem: null,
        includeAuthToken: true,
        includeProfileHeaders: false,
      ),
    ];

    for (final hdrs in headerVariants) {
      try {
        final resp =
            await _http.send(http.Request('GET', uri)..followRedirects = false..headers.addAll(_apiHeaders(uri, hdrs))).then(http.Response.fromStream).timeout(const Duration(seconds: 15));
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
          return parseMealsMenuPayload(decoded);
        }
        if (resp.statusCode != 401 && resp.statusCode != 403) break;
      } catch (_) {
        break;
      }
    }

    return const {};
  }

  Future<MealBalance?> fetchMealBalance(
    AuthSession session, {
    required String personGuid,
  }) async {
    if (personGuid.isEmpty) return null;

    // 1. Mobile `/api/meals/v2/clients?personId=<guid>`
    try {
      final uri = Uri.parse('$baseUrl/api/meals/v2/clients').replace(
        queryParameters: {'personId': personGuid},
      );
      final decoded = await _getJson(
        uri,
        session,
        subsystem: 'familymp',
        mobileClientType: true,
      );
      if (decoded is Map && decoded['balance'] != null) {
        final base = MealBalance.fromJson(Map<String, dynamic>.from(decoded));
        final lim = await _fetchDayLimitFallback(session, personGuid);
        return lim != null && base.dailyLimitRub == null
            ? MealBalance(
                balanceRub: base.balanceRub,
                dailyLimitRub: lim,
                cardId: base.cardId,
                organizationName: base.organizationName,
              )
            : base;
      }
    } catch (_) {}

    // 2. Food v3 clients balance fallback
    for (final paramVal in [
      jsonEncode([
        {'personId': personGuid},
      ]),
      jsonEncode({'personId': personGuid}),
    ]) {
      try {
        final uri =
            Uri.parse('$baseUrl/api/food/meals/v3/clients/balance').replace(
          queryParameters: {'clientIds': paramVal},
        );
        final decoded = await _getJson(
          uri,
          session,
          subsystem: null,
          includeProfileHeaders: false,
        );
        if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
          return MealBalance.fromJson(
            Map<String, dynamic>.from(decoded.first as Map),
          );
        }
        if (decoded is Map && decoded['balance'] != null) {
          return MealBalance.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }

    return null;
  }

  Future<double?> _fetchDayLimitFallback(
    AuthSession session,
    String personGuid,
  ) async {
    try {
      final uri =
          Uri.parse('$baseUrl/api/family/mobile/v1/day-balance-info/v2').replace(
        queryParameters: {
          'person_id': personGuid,
          'limit': '3',
          'from': MeshDateUtils.toIsoDate(DateTime.now()),
          'with_payments': 'false',
        },
      );
      final decoded = await _getJson(
        uri,
        session,
        subsystem: 'familymp',
        mobileClientType: true,
      );
      if (decoded is Map) {
        final rawLim = (decoded['limit'] as num?)?.toDouble();
        if (rawLim != null && rawLim > 0) {
          return rawLim >= 1000 ? rawLim / 100.0 : rawLim;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Dedicated client is closed on every exit, including a deadline while the
  /// server is still sending headers/body. No partial file is ever published.
  Future<Uint8List> downloadFileBytes(AuthSession session, String url,
      {http.Client Function()? createClient, int limit = 20 * 1024 * 1024,
       Duration deadline = const Duration(seconds: 40)}) async {
    final client = (createClient ?? http.Client.new)();
    var stopped = false;
    Future<Uint8List> read() async {
      var uri = Uri.parse(baseUrl).resolve(url);
      var authenticated = isDiaryOrigin(uri);
      for (var hop = 0; hop <= 5 && !stopped; hop++) {
        if (!safeHttps(uri)) throw const MeshApiException('Небезопасный адрес вложения');
        authenticated = authenticated && isDiaryOrigin(uri);
        final req = http.Request('GET', uri)..followRedirects = false;
        if (authenticated) req.headers.addAll({
          if (session.token.isNotEmpty) 'Authorization': 'Bearer ${session.token}',
          if (session.token.isNotEmpty) 'Auth-Token': session.token,
          if (session.cookieHeader.isNotEmpty) 'Cookie': session.cookieHeader,
        });
        final res = await client.send(req);
        if (stopped) throw const MeshApiException('Время загрузки истекло');
        if (res.statusCode >= 300 && res.statusCode < 400) {
          await res.stream.listen(null).cancel();
          final location = res.headers['location'];
          if (location == null || location.isEmpty) throw const MeshApiException('Пустое перенаправление');
          uri = uri.resolve(location);
          continue;
        }
        if (res.statusCode != 200 || (res.contentLength ?? 0) > limit) {
          await res.stream.listen(null).cancel();
          throw MeshApiException(res.statusCode == 200 ? 'Слишком большой файл' : 'Не удалось скачать файл',statusCode:res.statusCode);
        }
        final bytes = BytesBuilder(copy:false);
        await for (final chunk in res.stream.timeout(const Duration(seconds:12))) {
          if (stopped || bytes.length + chunk.length > limit) throw const MeshApiException('Загрузка прервана: превышен лимит');
          bytes.add(chunk);
        }
        return bytes.takeBytes();
      }
      throw const MeshApiException('Слишком много перенаправлений');
    }
    try { return await read().timeout(deadline); } finally { stopped = true; client.close(); }
  }

  // ---------------- MESH OLYMPIADS (constuweb + studentportfolioweb) ----------------

  /// Exact header contract for `https://school.mos.ru/api/contests/exec/v1/*`:
  /// `Authorization: Bearer <aupd_token>` + `X-Mes-Subsystem: constuweb` (no `Auth-Token`).
  Map<String, String> _contestsHeaders(
    AuthSession session, {
    bool jsonBody = false,
  }) {
    return <String, String>{
      'Accept': 'application/json',
      if (session.token.isNotEmpty) 'Authorization': 'Bearer ${session.token}',
      'X-Mes-Subsystem': 'constuweb',
      // Scope the portal's current-role cookie to this request only. The
      // diary/portfolio cookie jar and the user's actual grants do not change.
      'Cookie': [
        ...session.cookieHeader
            .split(';')
            .map((c) => c.trim())
            .where((c) => c.isNotEmpty && !c.startsWith('aupd_current_role=')),
        'aupd_current_role=19:1'
      ].join('; '),
      if (jsonBody) 'Content-Type': 'application/json',
    };
  }

  /// Exact header contract for `https://school.mos.ru/portfolio/app/persons/{uuid}/*`:
  /// `Authorization: Bearer <token>` + `x-mes-subsystem: studentportfolioweb` (no `Auth-Token`).
  Map<String, String> _portfolioHeaders(AuthSession session) {
    return <String, String>{
      'Accept': '*/*',
      'Content-Type': 'application/json',
      if (session.token.isNotEmpty) 'Authorization': 'Bearer ${session.token}',
      'X-Mes-Subsystem': 'studentportfolioweb',
      if (session.cookieHeader.isNotEmpty) 'Cookie': session.cookieHeader,
    };
  }

  Future<dynamic> _postContestsJson(
    Uri uri,
    AuthSession session,
    Object body, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (!isTrustedMeshUri(uri)) {
      throw const MeshApiException(
        'Заблокирован запрос с токеном на недоверенный домен',
      );
    }
    final req = http.Request('POST', uri)
      ..followRedirects = false
      ..headers.addAll(_contestsHeaders(session, jsonBody: true))
      ..body = jsonEncode(body);
    final resp =
        await _http.send(req).then(http.Response.fromStream).timeout(timeout);
    if (resp.statusCode == 401) {
      throw const MeshApiException(
        'Сессия истекла, выполните вход заново',
        statusCode: 401,
      );
    }
    if (resp.statusCode == 403) {
      throw const MeshApiException(
        'Раздел олимпиад недоступен для текущей роли (403)',
        statusCode: 403,
      );
    }
    if (resp.statusCode == 204 || resp.bodyBytes.isEmpty) return null;
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw MeshApiException(
        'Ошибка сервиса олимпиад МЭШ (${resp.statusCode})',
        statusCode: resp.statusCode,
      );
    }
    final text = utf8.decode(resp.bodyBytes).trim();
    if (text.isEmpty) return null;
    return jsonDecode(text);
  }

  Future<dynamic> _tryContestsGet(AuthSession session, String subPath) async {
    try {
      final uri = Uri.parse('$_contestsBase$subPath');
      return await _getJsonWithHeaders(
        uri,
        _contestsHeaders(session),
        timeout: const Duration(seconds: 15),
      );
    } catch (_) {
      return null;
    }
  }

  Future<OlympiadDictionaries> fetchOlympiadDictionaries(
    AuthSession session,
  ) async {
    final responses = await Future.wait<dynamic>([
      _tryContestsGet(session, '/subjects'),
      _tryContestsGet(session, '/contests/stages'),
      _tryContestsGet(session, '/contests/levels'),
      _tryContestsGet(session, '/contests/rewards'),
      _tryContestsGet(session, '/contests/participation-status'),
      _tryContestsGet(session, '/parallels'),
      _tryContestsGet(session, '/years'),
      _tryContestsGet(session, '/participant/parallel'),
    ]);

    Map<String, String> toMap(dynamic raw) {
      final entries = OlympiadDictEntry.parseList(raw);
      return {for (final e in entries) e.id: e.displayName};
    }

    var studentParallel = '';
    final rawPar = responses[7];
    if (rawPar is Map) {
      studentParallel = OlympiadParsing.cleanStr(
        rawPar['id'] ?? rawPar['parallelId'] ?? rawPar['code'],
      );
    } else if (rawPar is List && rawPar.isNotEmpty) {
      final first = rawPar.first;
      studentParallel = first is Map
          ? OlympiadParsing.cleanStr(first['id'] ?? first['parallelId'])
          : OlympiadParsing.cleanStr(first);
    } else if (rawPar != null) {
      studentParallel = OlympiadParsing.cleanStr(rawPar);
    }

    return OlympiadDictionaries(
      subjects: toMap(responses[0]),
      stages: toMap(responses[1]),
      levels: toMap(responses[2]),
      rewards: toMap(responses[3]),
      participationStatuses: toMap(responses[4]),
      parallels: toMap(responses[5]),
      years: OlympiadDictEntry.parseList(responses[6]),
      studentParallelId: studentParallel,
    );
  }

  Future<List<OlympiadRegulatoryDoc>> fetchOlympiadRegulatoryDocs(
    AuthSession session,
  ) async {
    final decoded = await _tryContestsGet(session, '/document/regulatory');
    if (decoded == null) return const [];
    return OlympiadRegulatoryDoc.parseList(decoded);
  }

  /// Queries `POST /api/contests/exec/v1/contests/overview` with automatic
  /// body-shape negotiation and caches the accepted schema index.
  Future<({List<OlympiadContestItem> items, int total, bool ok})>
      fetchContestsOverview(
    AuthSession session, {
    int pageNumber = 0,
    int pageSize = 10,
    String? yearId,
    String? parallelId,
  }) async {
    final uri = Uri.parse('$_contestsBase/contests/overview');
    const sortSpec = <String, dynamic>{
      'fieldName': 'startAt',
      'order': 'DESC',
    };

    final shapes = <Map<String, dynamic>>[
      {
        'page': {'number': pageNumber, 'size': pageSize},
        'sort': sortSpec,
      },
      {
        'filter': <String, dynamic>{},
        'page': {'number': pageNumber, 'size': pageSize},
        'sort': sortSpec,
      },
      if (pageNumber == 0) <String, dynamic>{},
      if ((yearId != null && yearId.isNotEmpty) ||
          (parallelId != null && parallelId.isNotEmpty))
        {
          'filter': <String, dynamic>{
            if (yearId != null && yearId.isNotEmpty) 'yearId': yearId,
            if (parallelId != null && parallelId.isNotEmpty)
              'parallelIds': [parallelId],
          },
          'page': {'number': pageNumber, 'size': pageSize},
          'sort': sortSpec,
        },
    ];

    final order = <int>[
      if (_workingOverviewShapeIdx != null &&
          _workingOverviewShapeIdx! < shapes.length)
        _workingOverviewShapeIdx!,
      for (var i = 0; i < shapes.length; i++)
        if (i != _workingOverviewShapeIdx) i,
    ];

    for (final idx in order) {
      try {
        final decoded = await _postContestsJson(uri, session, shapes[idx]);
        if (decoded is Map) {
          _workingOverviewShapeIdx = idx;
          final parsed = OlympiadContestItem.parseOverviewPayload(decoded);
          return (items: parsed.items, total: parsed.total, ok: true);
        }
      } on MeshApiException catch (e) {
        // Never spam alternate shapes on auth/role rejection or gateway down.
        if (e.isAuthOrForbidden || isNetworkError(e)) {
          return (
            items: const <OlympiadContestItem>[],
            total: 0,
            ok: false,
          );
        }
      } catch (_) {
        return (
          items: const <OlympiadContestItem>[],
          total: 0,
          ok: false,
        );
      }
    }

    return (items: const <OlympiadContestItem>[], total: 0, ok: false);
  }

  Future<List<OlympiadContestItem>> _fetchPersonalContests(
    AuthSession session,
    DateTime now,
  ) async {
    final uri = Uri.parse('$_contestsBase/contests/overview');
    final contests = <String, OlympiadContestItem>{};
    final year = now.month >= 9 ? now.year : now.year - 1;
    const pageSize = 10;
    for (var page = 0; page < 4; page++) {
      try {
        final response = await _postContestsJson(uri, session, {
          'page': {'number': page, 'size': pageSize},
          'searchString': '',
          'sort': {'fieldName': 'startAt', 'order': 'DESC'},
          'subjectIds': [],
          'stageCodes': [],
          'parallelIds': [],
          'years': [year],
          'includeCurrent': true,
          'includeFuture': true,
          'includeCompleted': true,
          'showParticipantContests': true,
        });
        final parsed = OlympiadContestItem.parseOverviewPayload(response);
        final before = contests.length;
        for (final item in parsed.items.where((item) => item.isMeshContest)) {
          contests[item.contestId] = item;
        }
        if (contests.length == before ||
            parsed.items.length < pageSize ||
            contests.length >= parsed.total) {
          break;
        }
      } catch (_) {
        break;
      }
    }
    return contests.values.toList();
  }

  /// Loads student's olympiad participation history (with multi-tour scores) and awards
  /// from `studentportfolioweb`.
  Future<
      ({
        List<PortfolioOlympiadEvent> events,
        List<PortfolioOlympiadReward> rewards,
        bool ok,
      })> fetchPortfolioOlympiads(
    AuthSession session, {
    required String personGuid,
    List<PortfolioOlympiadEvent> previousEvents = const [],
    List<PortfolioOlympiadReward> previousRewards = const [],
  }) async {
    final cleanGuid = personGuid.trim();
    if (!isValidPersonUuid(cleanGuid)) {
      return (
        events: const <PortfolioOlympiadEvent>[],
        rewards: const <PortfolioOlympiadReward>[],
        ok: false,
      );
    }

    final hdrs = _portfolioHeaders(session);
    final eventsUri = Uri.parse(
      '$baseUrl/portfolio/app/persons/$cleanGuid/events/list',
    ).replace(queryParameters: const {'size': '9999'});
    final rewardsUri = Uri.parse(
      '$baseUrl/portfolio/app/persons/$cleanGuid/rewards/list',
    ).replace(queryParameters: const {'size': '9999'});

    var anyOk = false;
    var events = previousEvents;
    var rewards = previousRewards;

    await Future.wait<void>([
      () async {
        try {
          final decoded = await _getJsonWithHeaders(
            eventsUri,
            hdrs,
            timeout: const Duration(seconds: 22),
          );
          if (decoded is List || decoded is Map && decoded['data'] is List) {
            events = PortfolioOlympiadEvent.parsePortfolioResponse(decoded);
            anyOk = true;
          }
        } catch (_) {}
      }(),
      () async {
        try {
          final decoded = await _getJsonWithHeaders(
            rewardsUri,
            hdrs,
            timeout: const Duration(seconds: 22),
          );
          if (decoded is List || decoded is Map && decoded['data'] is List) {
            rewards = PortfolioOlympiadReward.parsePortfolioResponse(decoded);
            anyOk = true;
          }
        } catch (_) {}
      }(),
    ]);

    return (events: events, rewards: rewards, ok: anyOk);
  }

  /// Fetches upcoming & ongoing `OLYMPIAD` calendar items across `[now - 1d .. now + 90d]`
  /// so school-scheduled olympiad tours appear even before `constuweb` publication.
  Future<List<OlympiadContestItem>> fetchCalendarOlympiads(
    AuthSession session, {
    required String personGuid,
    DateTime? now,
  }) async {
    final cleanGuid = personGuid.trim();
    if (!isValidPersonUuid(cleanGuid)) return const [];

    final current = now ?? DateTime.now();
    final beginIso =
        MeshDateUtils.toIsoDate(current.subtract(const Duration(days: 1)));
    final endIso =
        MeshDateUtils.toIsoDate(current.add(const Duration(days: 90)));

    final uri = Uri.parse('$baseUrl/api/eventcalendar/v1/api/events').replace(
      queryParameters: {
        'person_ids': cleanGuid,
        'begin_date': beginIso,
        'end_date': endIso,
        'source_types': 'OLYMPIAD',
      },
    );

    try {
      final decoded = await _getJsonWithHeaders(
        uri,
        _headers(
          session,
          subsystem: 'familyweb',
          mesRole: session.normalizedRole,
          includeAuthToken: false,
        ),
        timeout: const Duration(seconds: 15),
      );
      final parsed = parseEventsPayload(decoded, fallbackDate: beginIso);
      final out = <OlympiadContestItem>[];
      for (final item in parsed) {
        if (item.source.toUpperCase() != 'OLYMPIAD') continue;
        final startAt = item.startTime.isNotEmpty
            ? '${item.date}T${item.startTime}:00'
            : item.date;
        final finishAt = item.endTime.isNotEmpty
            ? '${item.date}T${item.endTime}:00'
            : item.date;
        out.add(
          OlympiadContestItem(
            contestId: 'cal_${item.id}',
            contestName: item.subjectName,
            startAt: startAt,
            finishAt: finishAt,
            source: 'calendar',
            isMyContest: true,
            place: item.room,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Resolve membership for a loaded catalog page without downloading rich
  /// descriptions, scores or personalInfo. 403 is not an empty registration.
  Future<bool> isContestRegistered(AuthSession session, String cid) async {
    if (!OlympiadParsing.isSafePathSegmentId(cid)) return false;
    final raw = await _getJsonWithHeaders(
        Uri.parse('$_contestsBase/contests/$cid/participant'),
        _contestsHeaders(session));
    if (raw == null) return false;
    if (raw is! Map) throw const MeshApiException('Неизвестный ответ портала');
    if (!_matchesPortalPerson(session, raw)) return false;
    return OlympiadParticipantInfo.fromJson(Map<String, dynamic>.from(raw))
        .didParticipate;
  }

  bool _matchesPortalPerson(AuthSession session, Map participant) {
    final id = OlympiadParsing.cleanStr(participant['personId']);
    return id.isNotEmpty && id == session.personGuid;
  }

  /// Fetches full detail card for a single MESH olympiad (`constuweb`), joining
  /// `/contests/{id}`, `/participant`, `/result`, and `/appeal`.
  Future<OlympiadContestDetail> fetchContestDetail(
    AuthSession session,
    String contestId,
  ) async {
    final cid = contestId.trim();
    if (!OlympiadParsing.isSafePathSegmentId(cid)) {
      throw const MeshApiException('Некорректный идентификатор олимпиады');
    }

    final hdrs = _contestsHeaders(session);
    final mainUri = Uri.parse('$_contestsBase/contests/$cid');

    final mainFuture = _getJsonWithHeaders(mainUri, hdrs);
    final partFuture = _tryContestsGet(session, '/contests/$cid/participant');
    var resultUnavailable = false;
    Future<dynamic> readResult() async {
      try {
        return await _getJsonWithHeaders(
            Uri.parse('$_contestsBase/contests/$cid/result'), hdrs);
      } catch (_) {
        resultUnavailable = true;
        return null;
      }
    }

    final resFuture = readResult();
    final appealFuture = _tryContestsGet(session, '/contests/$cid/appeal');
    final recFuture = _tryContestsGet(session, '/contests/$cid/recommendation');

    final mainDecoded = await mainFuture;
    if (mainDecoded is! Map) {
      throw const MeshApiException('Не удалось загрузить карточку олимпиады');
    }

    final extras = await Future.wait<dynamic>([
      partFuture,
      resFuture,
      appealFuture,
      recFuture,
    ]);
    final mine =
        extras[0] is Map && _matchesPortalPerson(session, extras[0] as Map);

    final participant = mine
        ? OlympiadParticipantInfo.fromJson(
            Map<String, dynamic>.from(extras[0] as Map),
          )
        : null;
    var result = mine
        ? OlympiadResultModel.fromApiPayload(extras[1], contestId: cid)
        : null;
    if (result != null &&
        (result.participantId.isEmpty ||
            result.participantId != participant?.id)) {
      result = null;
      resultUnavailable = true;
    }
    final appealMap = mine && extras[2] is Map
        ? Map<String, dynamic>.from(extras[2] as Map)
        : null;

    final info = mainDecoded['commonInfo'];
    final groupId = info is Map ? int.tryParse('${info['groupId']}') : null;
    final coverage = info is Map ? info['coverage'] : null;
    Future<List<String>> lookup(String endpoint, String key) async {
      final ids = coverage is Map ? coverage[key] : null;
      if (ids is! List || ids.isEmpty) return [];
      try {
        final raw = await _postContestsJson(
            Uri.parse('$_contestsBase/$endpoint'), session, ids);
        return OlympiadDictEntry.parseList(raw)
            .map((e) => e.displayName)
            .toList();
      } catch (_) {
        return [];
      }
    }

    final lookups = await Future.wait<dynamic>([
      if (mine && groupId != null)
        _tryContestsGet(
            session, '/contest-groups/$groupId/contests-current-registered')
      else
        Future.value(null),
      lookup('districts', 'districtIds'),
      lookup('organizations', 'organizationIds'),
    ]);
    final group = lookups.first;
    final registrations =
        group is Map ? group['contestsCurrentParticipantIn'] : null;
    final participation = mainDecoded['participationInfo'];
    return OlympiadContestDetail.fromApiJson(
      {
        ...Map<String, dynamic>.from(mainDecoded),
        // Private fields come from the authenticated, matched participant, not
        // an unverified overview, a cached sibling or a failed role lookup.
        'participant': null, 'result': null,
        'resultUnavailable': resultUnavailable || !mine,
        if (!mine) ...{
          'entryCode': '',
          'launchUrl': '',
          'participationInfo': {
            if (participation is Map)
              ...Map<String, dynamic>.from(participation),
            'participationCode': '',
            'launchUrl': ''
          },
        },
        if (registrations is List)
          'registrations': [
            for (final r in registrations.whereType<Map>())
              {
                'contestId': r['contestId'],
                'contestName': r['contestName'],
                'startAt': r['contestStartedAt']
              }
          ],
        'coverageLabel':
            [...lookups[1] as List, ...lookups[2] as List].join(', '),
        if (mine) 'entryCode': extras[0]['participationCode'],
        if (mine) 'launchUrl': extras[0]['launchUrl'],
        if (mine && extras[3] is Map)
          'recommendation': extras[3]['text'] ?? extras[3]['description'],
        if (mine && extras[3] is String) 'recommendation': extras[3],
      },
      participant: participant,
      result: result,
      appealResponse: appealMap,
    );
  }

  /// Resolves `GET .../contests/{contestId}/result/{resultId}/url-details/link`
  /// into a verified `https://` URL for viewing the student's graded work.
  Future<String?> resolveContestResultDetailsUrl(
    AuthSession session, {
    required String contestId,
    required String resultId,
    String detailsUrl = '',
  }) async {
    Uri? targetUri;
    final cleanedHint = OlympiadParsing.sanitizeHttpUrl(detailsUrl);
    if (cleanedHint.isNotEmpty) {
      final candidate = Uri.tryParse(cleanedHint);
      if (candidate != null &&
          isDiaryOrigin(candidate) &&
          candidate.path.startsWith('/api/contests/')) {
        targetUri = candidate;
      } else if (candidate != null && candidate.scheme.toLowerCase() == 'https') {
        // Already a direct external/MESH HTTPS viewer link.
        return candidate.toString();
      }
    }

    if (targetUri == null) {
      final cid = contestId.trim();
      final rid = resultId.trim();
      if (!OlympiadParsing.isSafePathSegmentId(cid) ||
          !OlympiadParsing.isSafePathSegmentId(rid)) {
        return null;
      }
      targetUri = Uri.parse(
        '$_contestsBase/contests/$cid/result/$rid/url-details/link',
      );
    }

    if (!isDiaryOrigin(targetUri)) return null;

    final req = http.Request('GET', targetUri)
      ..followRedirects = false
      ..headers.addAll(_contestsHeaders(session));
    final streamed =
        await _http.send(req).timeout(const Duration(seconds: 20));
    final resp = await http.Response.fromStream(streamed);

    String candidateUrl = '';
    if (resp.statusCode >= 300 && resp.statusCode < 400) {
      final loc = resp.headers['location']?.trim() ?? '';
      if (loc.isNotEmpty) {
        candidateUrl = targetUri.resolve(loc).toString();
      }
    } else if (resp.statusCode >= 200 &&
        resp.statusCode < 300 &&
        resp.bodyBytes.isNotEmpty) {
      final body = utf8.decode(resp.bodyBytes).trim();
      if (body.startsWith('{') || body.startsWith('"')) {
        try {
          final decoded = jsonDecode(body);
          if (decoded is String) {
            candidateUrl = decoded;
          } else if (decoded is Map) {
            candidateUrl = OlympiadParsing.cleanStr(
              decoded['url'] ??
                  decoded['link'] ??
                  decoded['detailsUrl'] ??
                  decoded['redirectUrl'],
            );
          }
        } catch (_) {}
      } else if (body.startsWith('https://')) {
        candidateUrl = body;
      }
    }

    final safe = OlympiadParsing.sanitizeHttpUrl(candidateUrl);
    if (safe.isEmpty) return null;
    final parsed = Uri.tryParse(safe);
    if (parsed == null || parsed.scheme.toLowerCase() != 'https') return null;
    return parsed.toString();
  }

  /// Fault-isolated full sync of MESH Olympiads (`constuweb` + `studentportfolioweb` + calendar).
  /// Never throws on sub-service 403/4xx/5xx so login and core diary tabs are never affected.
  Future<OlympiadsSnapshot> fetchOlympiadsSnapshot(
    AuthSession session, {
    required String personGuid,
    OlympiadsSnapshot? previous,
    Set<String> scoreWatchIds = const {},
  }) async {
    final prev = previous ?? const OlympiadsSnapshot();

    final now = DateTime.now();
    List<OlympiadContestItem> personal = const [];

    late OlympiadDictionaries dicts;
    late List<OlympiadRegulatoryDoc> docs;
    late ({List<OlympiadContestItem> items, int total, bool ok}) overview;
    late ({
      List<PortfolioOlympiadEvent> events,
      List<PortfolioOlympiadReward> rewards,
      bool ok,
    }) portfolio;
    late List<OlympiadContestItem> calItems;

    await Future.wait<void>([
      if (personGuid == session.personGuid && isValidPersonUuid(personGuid))
        () async {
          personal = await _fetchPersonalContests(session, now);
        }(),
      () async {
        dicts = await fetchOlympiadDictionaries(session);
      }(),
      () async {
        docs = await fetchOlympiadRegulatoryDocs(session);
      }(),
      () async {
        overview = await fetchContestsOverview(session);
      }(),
      () async {
        portfolio = await fetchPortfolioOlympiads(
          session,
          personGuid: personGuid,
          previousEvents: prev.portfolioEvents,
          previousRewards: prev.portfolioRewards,
        );
      }(),
      () async {
        calItems = await fetchCalendarOlympiads(
          session,
          personGuid: personGuid,
        );
      }(),
    ]);

    // If initial overview failed before year/parallel were known, try once with discovered hints.
    if (!overview.ok &&
        (dicts.studentParallelId.isNotEmpty || dicts.years.isNotEmpty)) {
      overview = await fetchContestsOverview(
        session,
        pageSize: 10,
        yearId: dicts.years.isNotEmpty ? dicts.years.first.id : null,
        parallelId:
            dicts.studentParallelId.isNotEmpty ? dicts.studentParallelId : null,
      );
    }

    final effectivePortfolioEvents = portfolio.ok
        ? [
            ...portfolio.events,
            for (final event in prev.portfolioEvents)
              if (event.isWebResult &&
                  !portfolio.events.any((item) => item.matchesWebResult(event)))
                event,
          ]
        : prev.portfolioEvents;
    final effectivePortfolioRewards =
        portfolio.ok ? portfolio.rewards : prev.portfolioRewards;
    // Look past the ten newest entries without downloading the whole archive.
    // Keep a page cursor independent of item count (pages can overlap).
    var catalogPage = overview.ok ? 0 : prev.catalogPage;
    final effectiveCatalog = overview.ok
        ? <OlympiadContestItem>[...overview.items]
        : prev.catalogContests;
    if (overview.ok && effectiveCatalog.isNotEmpty) {
      final seen = effectiveCatalog.map((c) => c.contestId).toSet();
      while (catalogPage < 3 && seen.length < overview.total) {
        final page = await fetchContestsOverview(
          session,
          pageNumber: catalogPage + 1,
          yearId: dicts.years.firstOrNull?.id,
          parallelId: dicts.studentParallelId,
        );
        if (!page.ok) break;
        final before = seen.length;
        effectiveCatalog.addAll(page.items.where((c) => seen.add(c.contestId)));
        if (seen.length == before) break;
        catalogPage++;
      }
    }
    final effectiveTotal = overview.ok ? overview.total : prev.catalogTotal;

    final mergedDicts = dicts.subjects.isNotEmpty || dicts.stages.isNotEmpty
        ? dicts
        : prev.dictionaries;
    final effectiveDocs = docs.isNotEmpty ? docs : prev.regulatoryDocs;

    // Mark contests matched to portfolio events as `isMyContest`.
    final portfolioContestIds = <String>{
      for (final e in effectivePortfolioEvents)
        if (e.contestId.isNotEmpty &&
            OlympiadParsing.isSafePathSegmentId(e.contestId))
          e.contestId,
    };

    final myList = <OlympiadContestItem>[
      ...prev.myContests.where((c) => !effectiveCatalog.any((v) =>
          v.contestId == c.contestId &&
          (v.isMyContest || portfolioContestIds.contains(v.contestId)))),
      for (final c in effectiveCatalog)
        if (c.isMyContest || portfolioContestIds.contains(c.contestId))
          c.copyWith(isMyContest: true),
    ];

    final nextDetails =
        Map<String, OlympiadContestDetail>.from(prev.cachedDetails);
    final personalCandidates = personal.where((item) {
      final result = nextDetails[item.contestId]?.result;
      final end = OlympiadParsing.tryParseTimestamp(
        item.finishAt.isEmpty ? item.startAt : item.finishAt,
      );
      return (end == null || !end.isAfter(now)) &&
          !(result?.finalResult == true && result?.score?.mark != null);
    }).toList()
      ..sort((a, b) {
        final ageOrder = (nextDetails[a.contestId]?.loadedAtMs ?? 0)
            .compareTo(nextDetails[b.contestId]?.loadedAtMs ?? 0);
        return ageOrder != 0 ? ageOrder : b.startAt.compareTo(a.startAt);
      });
    if (overview.ok || dicts.subjects.isNotEmpty ||
        personal.isNotEmpty || scoreWatchIds.isNotEmpty) {
      final candidates = {
        for (final item in effectiveCatalog) item.contestId: item,
        for (final item in personal) item.contestId: item,
      };
      final priority = scoreWatchIds.where((id) {
        final result = nextDetails[id]?.result;
        return OlympiadParsing.isSafePathSegmentId(id) &&
            (result?.finalResult != true || result?.score?.mark == null);
      }).toList()
        ..sort((a, b) => (nextDetails[a]?.loadedAtMs ?? 0)
            .compareTo(nextDetails[b]?.loadedAtMs ?? 0));
      final toEnrich = <String>{
        ...priority.take(8),
        for (final item in personalCandidates.take(12)) item.contestId,
        ...scoreRefreshQueue(
          OlympiadsSnapshot(
            myContests: myList,
            catalogContests: effectiveCatalog,
            portfolioEvents: effectivePortfolioEvents,
            dictionaries: mergedDicts,
            cachedDetails: nextDetails,
          ),
          now,
        ),
      }.take(12).toList();
      const batchSize = 4;
      for (var start = 0; start < toEnrich.length; start += batchSize) {
        await Future.wait<void>(
          toEnrich.skip(start).take(batchSize).map((cid) async {
            try {
              final detail = await fetchContestDetail(session, cid);
              if (detail.resultUnavailable && nextDetails[cid]?.result != null) {
                return;
              }
              nextDetails[cid] = detail;
              if ((detail.result != null ||
                      detail.participant?.passingState.toUpperCase() ==
                          'FINISHED_TEST') &&
                  !myList.any((c) => c.contestId == cid)) {
                final item = candidates[cid];
                if (item != null) myList.add(item.copyWith(isMyContest: true));
              }
            } catch (_) {}
          }),
        );
      }
    }

    final anySynced = overview.ok ||
        portfolio.ok ||
        calItems.isNotEmpty ||
        dicts.subjects.isNotEmpty;

    return OlympiadsSnapshot(
      myContests: myList,
      catalogContests: effectiveCatalog,
      calendarOlympiads:
          calItems.isNotEmpty || overview.ok ? calItems : prev.calendarOlympiads,
      portfolioEvents: effectivePortfolioEvents,
      portfolioRewards: effectivePortfolioRewards,
      regulatoryDocs: effectiveDocs,
      dictionaries: mergedDicts,
      cachedDetails: nextDetails,
      catalogTotal: effectiveTotal,
      catalogPage: catalogPage,
      syncedAtMs:
          anySynced ? DateTime.now().millisecondsSinceEpoch : prev.syncedAtMs,
      contestsAvailable: overview.ok || dicts.subjects.isNotEmpty,
      portfolioAvailable: portfolio.ok,
    );
  }

  static String _cleanNullable(dynamic v) {
    if (v == null) return '';
    final s = v.toString().trim();
    return s == 'null' ? '' : s;
  }

  static String formatTeacherFromMap(Map<String, dynamic>? t) {
    if (t == null) return '';
    final last = _cleanNullable(t['last_name'] ?? t['lastName']);
    final first = _cleanNullable(t['first_name'] ?? t['firstName']);
    final middle = _cleanNullable(t['middle_name'] ?? t['middleName']);
    final direct = _cleanNullable(t['full_name'] ?? t['name']);
    final joined = [last, first, middle].where((s) => s.isNotEmpty).join(' ');
    return joined.isNotEmpty ? joined : direct;
  }
}

import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../models/auth_session.dart';
import '../models/mesh_models.dart';
import '../utils/date_utils.dart';

class MeshApiException implements Exception {
  final int? statusCode;
  final String message;

  const MeshApiException(this.message, {this.statusCode});

  bool get isUnauthorized => statusCode == 401 || statusCode == 403;

  @override
  String toString() => statusCode != null ? '[$statusCode] $message' : message;
}

class MeshApiClient {
  static const String baseUrl = 'https://school.mos.ru';
  final http.Client _http;

  MeshApiClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  Map<String, String> _headers(
    AuthSession session, {
    String subsystem = 'familyweb',
    bool mobileClientType = false,
    bool jsonBody = false,
  }) {
    final headers = <String, String>{
      'Accept': 'application/json, text/plain, */*',
      'Authorization': 'Bearer ${session.token}',
      'Auth-Token': session.token,
      'X-Mes-Subsystem': subsystem,
    };
    if (session.profileId > 0) {
      headers['Profile-Id'] = '${session.profileId}';
    }
    if (session.role.isNotEmpty) {
      headers['Profile-Type'] = session.role;
    }
    if (session.roleId.isNotEmpty) {
      headers['X-Mes-RoleId'] = session.roleId;
    }
    if (mobileClientType) {
      headers['client-type'] = 'diary-mobile';
    }
    if (session.cookieHeader.isNotEmpty) {
      headers['Cookie'] = session.cookieHeader;
    }
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    return headers;
  }

  Future<dynamic> _getJson(
    Uri uri,
    AuthSession session, {
    String subsystem = 'familyweb',
    bool mobileClientType = false,
  }) async {
    final resp = await _http
        .get(
          uri,
          headers: _headers(
            session,
            subsystem: subsystem,
            mobileClientType: mobileClientType,
          ),
        )
        .timeout(const Duration(seconds: 20));
    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw MeshApiException('Сессия истекла, выполните вход заново', statusCode: resp.statusCode);
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw MeshApiException('Ошибка ответа МЭШ (${resp.statusCode})', statusCode: resp.statusCode);
    }
    if (resp.body.trim().isEmpty) return null;
    return jsonDecode(utf8.decode(resp.bodyBytes));
  }

  Future<StudentProfile> fetchProfile(AuthSession session) async {
    try {
      final webJson = await _getJson(
        Uri.parse('$baseUrl/api/family/web/v1/profile'),
        session,
        subsystem: 'familyweb',
      );
      if (webJson is Map<String, dynamic>) {
        final prof = StudentProfile.fromJson(webJson);
        if (prof.profileId > 0 || prof.children.isNotEmpty) return prof;
      } else if (webJson is List && webJson.isNotEmpty && webJson.first is Map) {
        final prof = StudentProfile.fromJson(Map<String, dynamic>.from(webJson.first as Map));
        if (prof.profileId > 0 || prof.children.isNotEmpty) return prof;
      }
    } on MeshApiException catch (e) {
      if (e.isUnauthorized) rethrow;
    } catch (_) {}

    final mobJson = await _getJson(
      Uri.parse('$baseUrl/api/family/mobile/v1/profile'),
      session,
      subsystem: 'familymp',
      mobileClientType: true,
    );
    if (mobJson is Map<String, dynamic>) {
      return StudentProfile.fromJson(mobJson);
    }
    throw const MeshApiException('Не удалось загрузить профиль МЭШ');
  }

  Future<List<LessonItem>> fetchEvents(
    AuthSession session, {
    required String personGuid,
    required String beginDate,
    required String endDate,
  }) async {
    if (personGuid.isEmpty) return const [];
    final uri = Uri.parse('$baseUrl/api/eventcalendar/v1/api/events').replace(
      queryParameters: {
        'person_ids': personGuid,
        'begin_date': beginDate,
        'end_date': endDate,
        'expand': 'homework,materials,marks',
      },
    );

    final decoded = await _getJson(uri, session, subsystem: 'familyweb');
    if (decoded is! Map) return const [];
    final list = decoded['response'] as List? ?? [];
    final lessons = <LessonItem>[];

    for (final raw in list) {
      if (raw is! Map) continue;
      final ev = Map<String, dynamic>.from(raw);
      final startIso = (ev['start_at'] ?? '').toString();
      final finishIso = (ev['finish_at'] ?? '').toString();
      final dateKey = startIso.length >= 10 ? startIso.substring(0, 10) : beginDate;
      final startTime = startIso.length >= 16 ? startIso.substring(11, 16) : '';
      final endTime = finishIso.length >= 16 ? finishIso.substring(11, 16) : '';

      final roomNum = (ev['room_number'] ?? ev['room_name'] ?? '').toString().trim();
      final room = roomNum.isNotEmpty ? 'Каб. $roomNum' : '';

      final teacherMap = ev['teacher'] is Map
          ? Map<String, dynamic>.from(ev['teacher'] as Map)
          : (ev['author'] is Map ? Map<String, dynamic>.from(ev['author'] as Map) : null);
      final teacherName = _formatTeacherFromMap(teacherMap);

      final hwMap = ev['homework'] as Map?;
      final descs = (hwMap?['descriptions'] as List? ?? [])
          .map((d) => d.toString().trim())
          .where((d) => d.isNotEmpty)
          .toList();
      final totalCnt = (hwMap?['total_count'] as num?)?.toInt() ?? 0;
      final execCnt = (hwMap?['execute_count'] as num?)?.toInt() ?? 0;

      final marksList = <MarkItem>[];
      for (final m in (ev['marks'] as List? ?? [])) {
        if (m is Map) {
          marksList.add(
            MarkItem.fromJson(
              Map<String, dynamic>.from(m),
              fallbackSubject: (ev['subject_name'] ?? '').toString(),
              fallbackSubjectId: (ev['subject_id'] as num?)?.toInt() ?? 0,
            ),
          );
        }
      }

      lessons.add(
        LessonItem(
          id: (ev['id'] ?? '').toString(),
          subjectId: (ev['subject_id'] as num?)?.toInt() ?? 0,
          subjectName: (ev['subject_name'] ?? ev['title'] ?? 'Урок').toString(),
          date: dateKey,
          startTime: startTime,
          endTime: endTime,
          room: room,
          address: (ev['building_name'] ?? ev['address'] ?? '').toString(),
          teacherName: teacherName,
          isReplacement: ev['replaced'] == true || ev['is_replacement'] == true,
          isCanceled: ev['cancelled'] == true || ev['is_missed_lesson'] == true,
          source: (ev['source'] ?? 'PLAN').toString(),
          homeworkText: descs.join('\n'),
          homeworkDone: totalCnt > 0 && execCnt >= totalCnt,
          marks: marksList,
        ),
      );
    }

    lessons.sort((a, b) {
      final d = a.date.compareTo(b.date);
      if (d != 0) return d;
      return a.startTime.compareTo(b.startTime);
    });
    return lessons;
  }

  Future<LessonItem> fetchLessonDetails(
    AuthSession session,
    LessonItem base, {
    required int studentId,
    required String personGuid,
  }) async {
    final mappedType = base.source == 'EC'
        ? 'EC'
        : (base.source == 'AE' ? 'AE' : 'OO');
    final candidateTypes = [mappedType, if (mappedType == 'OO') 'PLAN'];

    Map<String, dynamic>? detailMap;
    for (final t in candidateTypes) {
      try {
        final uri = Uri.parse('$baseUrl/api/family/web/v1/lesson_schedule_items/${base.id}')
            .replace(queryParameters: {
          'student_id': '$studentId',
          'type': t,
          if (personGuid.isNotEmpty) 'person_id': personGuid,
        });
        final resp = await _getJson(uri, session, subsystem: 'familyweb');
        if (resp is Map<String, dynamic>) {
          detailMap = resp;
          break;
        }
      } catch (_) {}
    }

    if (detailMap == null) {
      try {
        final uri = Uri.parse('$baseUrl/api/family/mobile/v1/lesson_schedule_items/${base.id}')
            .replace(queryParameters: {
          'student_id': '$studentId',
          'type': mappedType,
        });
        final resp = await _getJson(
          uri,
          session,
          subsystem: 'familymp',
          mobileClientType: true,
        );
        if (resp is Map<String, dynamic>) detailMap = resp;
      } catch (_) {}
    }

    if (detailMap == null) return base.copyWith(detailsLoaded: true);

    final teacherObj = detailMap['teacher'] as Map?;
    final fullTeacher = teacherObj != null
        ? _formatTeacherFromMap(Map<String, dynamic>.from(teacherObj))
        : base.teacherName;

    final lessonHws = detailMap['lesson_homeworks'] as List? ?? [];
    int? hwEntryId = base.homeworkEntryId;
    int? hwEntryStudentId = base.homeworkEntryStudentId;
    bool hwDone = base.homeworkDone;
    final hwTexts = <String>[];
    final attachments = <LessonAttachment>[];
    final materials = <CdzMaterial>[];

    for (final hwRaw in lessonHws) {
      if (hwRaw is! Map) continue;
      final hw = Map<String, dynamic>.from(hwRaw);
      hwEntryId ??= (hw['homework_entry_id'] as num?)?.toInt();
      hwEntryStudentId ??= (hw['homework_entry_student_id'] as num?)?.toInt();
      if (hw['is_done'] == true) hwDone = true;

      final txt = (hw['homework'] ?? hw['description'] ?? '').toString().trim();
      if (txt.isNotEmpty) hwTexts.add(txt);

      for (final att in (hw['attachments'] as List? ?? [])) {
        if (att is Map) {
          attachments.add(
            LessonAttachment.fromJson(
              Map<String, dynamic>.from(att),
              homeworkEntryStudentId: hwEntryStudentId,
            ),
          );
        }
      }

      for (final mat in (hw['additional_materials'] as List? ?? hw['materials'] as List? ?? [])) {
        if (mat is Map) {
          final parsed = CdzMaterial.fromJson(
            Map<String, dynamic>.from(mat),
            homeworkEntryId: hwEntryId,
          );
          if (parsed.title.isNotEmpty || parsed.uuid.isNotEmpty) {
            materials.add(parsed);
          }
        }
      }
    }

    // Also pull additional_materials endpoint when homework_entry_id is known and materials list is empty
    if (materials.isEmpty && hwEntryId != null) {
      final fetchedMats = await fetchAdditionalMaterials(session, hwEntryId);
      materials.addAll(fetchedMats);
    }

    // Fetch LRS results for test materials
    final lrsResults = <String, LrsResult>{};
    if (materials.any((m) => m.isTest)) {
      final ctxIds = <String>{
        base.id,
        if (hwEntryId != null) '$hwEntryId',
        if (hwEntryStudentId != null) '$hwEntryStudentId',
      };
      for (final ctx in ctxIds) {
        final list = await fetchLrsResults(session, ctx);
        for (final r in list) {
          if (r.materialId.isNotEmpty) {
            lrsResults[r.materialId] = r;
          }
        }
      }
    }

    final themeMap = detailMap['lesson_education_program'] as Map?;
    final topic = (themeMap?['theme_title'] ??
            detailMap['topic'] ??
            detailMap['theme'] ??
            base.lessonTopic)
        .toString()
        .trim();

    return base.copyWith(
      teacherName: fullTeacher.isNotEmpty ? fullTeacher : base.teacherName,
      isReplacement: detailMap['replaced'] == true || base.isReplacement,
      room: (detailMap['room_number']?.toString().isNotEmpty ?? false)
          ? 'Каб. ${detailMap['room_number']}'
          : base.room,
      address: (detailMap['address'] ?? base.address).toString(),
      lessonTopic: topic,
      homeworkText: hwTexts.isNotEmpty ? hwTexts.join('\n\n') : base.homeworkText,
      homeworkEntryId: hwEntryId,
      homeworkEntryStudentId: hwEntryStudentId,
      homeworkDone: hwDone,
      attachments: attachments.isNotEmpty ? attachments : base.attachments,
      materials: materials,
      lrsResults: lrsResults.isNotEmpty ? lrsResults : base.lrsResults,
      detailsLoaded: true,
    );
  }

  Future<List<CdzMaterial>> fetchAdditionalMaterials(
    AuthSession session,
    int homeworkEntryId,
  ) async {
    try {
      final resp = await _http
          .post(
            Uri.parse('$baseUrl/api/family/materials/v1/additional_materials'),
            headers: _headers(session, subsystem: 'familyweb', jsonBody: true),
            body: jsonEncode({
              'homework_entry_id': homeworkEntryId,
              'homework_entry_ids': [homeworkEntryId],
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode < 200 || resp.statusCode >= 300) return const [];
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      final list = decoded is List
          ? decoded
          : (decoded is Map
              ? (decoded['payload'] ?? decoded['items'] ?? decoded['materials'] ?? []) as List
              : const []);
      return list
          .whereType<Map>()
          .map((m) => CdzMaterial.fromJson(
                Map<String, dynamic>.from(m),
                homeworkEntryId: homeworkEntryId,
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Launches a ЦДЗ material via `/api/ej/partners/v1/homeworks/launch`,
  /// explicitly NOT following redirects so HTTP 302 Location / body signed URL is captured intact.
  Future<String?> launchCdzMaterial(
    AuthSession session, {
    required CdzMaterial material,
    int? homeworkEntryId,
  }) async {
    final entryId = material.homeworkEntryId ?? homeworkEntryId;
    final matId = material.uuid.isNotEmpty ? material.uuid : material.id;
    if (entryId != null && matId.isNotEmpty) {
      final uri = Uri.parse('$baseUrl/api/ej/partners/v1/homeworks/launch').replace(
        queryParameters: {
          'homework_entry_id': '$entryId',
          'material_id': matId,
        },
      );
      final req = http.Request('GET', uri)
        ..followRedirects = false
        ..headers.addAll(_headers(session, subsystem: 'familyweb'));
      final streamed = await _http.send(req).timeout(const Duration(seconds: 15));
      final resp = await http.Response.fromStream(streamed);
      if (resp.statusCode >= 200 && resp.statusCode < 400) {
        String? found = resp.headers['location'];
        final body = utf8.decode(resp.bodyBytes).trim();
        if ((found == null || found.isEmpty) && body.isNotEmpty) {
          if (body.startsWith('http')) {
            found = body.replaceAll('"', '');
          } else {
            try {
              final j = jsonDecode(body);
              if (j is Map) {
                found = (j['url'] ?? j['launch_url'] ?? j['redirect_url'])?.toString();
              } else if (j is String && j.startsWith('http')) {
                found = j;
              }
            } catch (_) {}
          }
        }
        if (found != null && found.isNotEmpty) {
          return _appendUtmParams(found);
        }
      }
    }
    if (material.launchUrl.isNotEmpty) {
      return _appendUtmParams(material.launchUrl);
    }
    return null;
  }

  String _appendUtmParams(String rawUrl) {
    try {
      final uri = Uri.parse(rawUrl);
      final qp = Map<String, String>.from(uri.queryParameters);
      qp.putIfAbsent('utm_source', () => 'familyw');
      qp.putIfAbsent('utm_medium', () => 'lesson');
      qp.putIfAbsent('utm_campaign', () => '1');
      return uri.replace(queryParameters: qp).toString();
    } catch (_) {
      return rawUrl;
    }
  }

  Future<List<LrsResult>> fetchLrsResults(AuthSession session, String contextId) async {
    if (contextId.isEmpty) return const [];
    try {
      final uri = Uri.parse('$baseUrl/api/lrs/v2/results').replace(
        queryParameters: {'context': contextId, 'size': '30'},
      );
      final decoded = await _getJson(uri, session, subsystem: 'familyweb');
      final List list;
      if (decoded is List) {
        list = decoded;
      } else if (decoded is Map) {
        list = (decoded['content'] ??
                decoded['results'] ??
                decoded['items'] ??
                decoded['data'] ??
                const []) as List;
      } else {
        list = const [];
      }
      return list
          .whereType<Map>()
          .map((m) => LrsResult.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<SubjectMarksSummary>> fetchSubjectMarks(
    AuthSession session, {
    required int studentId,
  }) async {
    if (studentId <= 0) return const [];

    final rawMarksById = <String, Map<String, dynamic>>{};
    try {
      final now = DateTime.now();
      final yearStart = now.month >= 8 ? now.year : now.year - 1;
      final fromStr = '$yearStart-08-01';
      final toStr = MeshDateUtils.toIsoDate(now);
      final marksUri = Uri.parse('$baseUrl/api/family/mobile/v1/marks').replace(
        queryParameters: {
          'student_id': '$studentId',
          'from': fromStr,
          'to': toStr,
        },
      );
      final marksJson = await _getJson(
        marksUri,
        session,
        subsystem: 'familymp',
        mobileClientType: true,
      );
      if (marksJson is Map && marksJson['payload'] is List) {
        for (final item in (marksJson['payload'] as List)) {
          if (item is Map && item['id'] != null) {
            rawMarksById[item['id'].toString()] = Map<String, dynamic>.from(item);
          }
        }
      }
    } catch (_) {}

    final shortUri = Uri.parse('$baseUrl/api/family/mobile/v1/subject_marks/short').replace(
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
        final subjMap = Map<String, dynamic>.from(rawSubj);
        final parsed = SubjectMarksSummary.fromJson(subjMap);
        final matchingFull = rawMarksById.values.where((m) {
          final mid = (m['subject_id'] as num?)?.toInt() ?? 0;
          final mName = (m['subject_name'] ?? '').toString();
          return (parsed.subjectId > 0 && mid == parsed.subjectId) ||
              (parsed.subjectName.isNotEmpty &&
                  mName.toLowerCase() == parsed.subjectName.toLowerCase());
        }).map((m) => MarkItem.fromJson(m)).toList();

        if (matchingFull.isEmpty) return parsed;
        matchingFull.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return SubjectMarksSummary(
          subjectId: parsed.subjectId,
          subjectName: parsed.subjectName,
          serverAverage: parsed.serverAverage,
          finalMark: parsed.finalMark,
          marks: matchingFull,
          periods: parsed.periods,
        );
      }).toList();
    }

    // Fallback: group from rawMarksById if subject_marks/short didn't return payload
    if (rawMarksById.isNotEmpty) {
      final grouped = <String, List<MarkItem>>{};
      for (final raw in rawMarksById.values) {
        final item = MarkItem.fromJson(raw);
        grouped.putIfAbsent(item.subjectName.isEmpty ? 'Предмет' : item.subjectName, () => []).add(item);
      }
      return grouped.entries.map((e) {
        final sid = e.value.isNotEmpty ? e.value.first.subjectId : 0;
        return SubjectMarksSummary(subjectId: sid, subjectName: e.key, marks: e.value);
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
    try {
      final uri = Uri.parse('$baseUrl/api/family/mobile/v1/marks/$markId').replace(
        queryParameters: {'student_id': '$studentId'},
      );
      final decoded = await _getJson(
        uri,
        session,
        subsystem: 'familymp',
        mobileClientType: true,
      );
      if (decoded is Map<String, dynamic>) {
        return MarkDetails.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  Future<List<HomeworkItem>> fetchHomeworks(
    AuthSession session, {
    required int studentId,
    required String from,
    required String to,
  }) async {
    if (studentId <= 0) return const [];
    final uri = Uri.parse('$baseUrl/api/family/mobile/v1/homeworks/short').replace(
      queryParameters: {
        'student_id': '$studentId',
        'from': from,
        'to': to,
      },
    );
    final decoded = await _getJson(
      uri,
      session,
      subsystem: 'familymp',
      mobileClientType: true,
    );
    if (decoded is Map && decoded['payload'] is List) {
      return (decoded['payload'] as List)
          .whereType<Map>()
          .map((e) => HomeworkItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<bool> setHomeworkDone(
    AuthSession session, {
    required int homeworkEntryStudentId,
    required bool done,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/api/family/mobile/v1/homeworks/$homeworkEntryStudentId/done',
    );
    final headers = _headers(
      session,
      subsystem: 'familymp',
      mobileClientType: true,
    );
    final resp = done
        ? await _http.post(uri, headers: headers).timeout(const Duration(seconds: 15))
        : await _http.delete(uri, headers: headers).timeout(const Duration(seconds: 15));
    return resp.statusCode >= 200 && resp.statusCode < 300;
  }

  Future<Map<String, List<MealComplex>>> fetchMealsMenu(
    AuthSession session, {
    required String personGuid,
    required String from,
    required String to,
  }) async {
    if (personGuid.isEmpty) return const {};
    try {
      final uri = Uri.parse('$baseUrl/api/food/meals/v3/menu/complexes').replace(
        queryParameters: {
          'clientId': personGuid,
          'from': from,
          'to': to,
          'withPreorder': 'in',
        },
      );
      final decoded = await _getJson(uri, session, subsystem: 'familyweb');
      final out = <String, List<MealComplex>>{};

      void parseComplexList(String dateKey, dynamic rawList) {
        if (rawList is! List) return;
        final items = rawList
            .whereType<Map>()
            .map((m) => MealComplex.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        if (items.isNotEmpty) out[dateKey] = items;
      }

      if (decoded is Map) {
        decoded.forEach((k, v) {
          final keyStr = k.toString();
          if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(keyStr)) {
            parseComplexList(keyStr.substring(0, 10), v);
          } else if (v is List && (keyStr == 'days' || keyStr == 'data')) {
            for (final day in v) {
              if (day is Map) {
                final d = (day['date'] ?? '').toString();
                if (d.length >= 10) {
                  parseComplexList(d.substring(0, 10), day['complexes'] ?? day['items']);
                }
              }
            }
          }
        });
      } else if (decoded is List) {
        for (final day in decoded) {
          if (day is Map) {
            final d = (day['date'] ?? '').toString();
            if (d.length >= 10) {
              parseComplexList(d.substring(0, 10), day['complexes'] ?? day['items']);
            }
          }
        }
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  Future<MealBalance?> fetchMealBalance(
    AuthSession session, {
    required String personGuid,
  }) async {
    if (personGuid.isEmpty) return null;
    try {
      final clientIdsJson = jsonEncode({'personId': personGuid});
      final uri = Uri.parse('$baseUrl/api/food/meals/v3/clients/balance').replace(
        queryParameters: {'clientIds': clientIdsJson},
      );
      final decoded = await _getJson(
        uri,
        session,
        subsystem: 'familymp',
        mobileClientType: true,
      );
      if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
        return MealBalance.fromJson(Map<String, dynamic>.from(decoded.first as Map));
      }
    } catch (_) {}
    return null;
  }

  Future<Uint8List> downloadFileBytes(AuthSession session, String url) async {
    final uri = Uri.parse(url.startsWith('http') ? url : '$baseUrl$url');
    final resp = await _http
        .get(
          uri,
          headers: {
            'Authorization': 'Bearer ${session.token}',
            'Auth-Token': session.token,
            if (session.cookieHeader.isNotEmpty) 'Cookie': session.cookieHeader,
          },
        )
        .timeout(const Duration(seconds: 40));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw MeshApiException('Не удалось скачать файл (${resp.statusCode})', statusCode: resp.statusCode);
    }
    return resp.bodyBytes;
  }

  String _formatTeacherFromMap(Map<String, dynamic>? t) {
    if (t == null) return '';
    final last = (t['last_name'] ?? t['lastName'] ?? '').toString().trim();
    final first = (t['first_name'] ?? t['firstName'] ?? '').toString().trim();
    final middle = (t['middle_name'] ?? t['middleName'] ?? '').toString().trim();
    final direct = (t['full_name'] ?? t['name'] ?? '').toString().trim();
    final joined = [last, first, middle].where((s) => s.isNotEmpty).join(' ');
    return joined.isNotEmpty ? joined : direct;
  }
}

part of 'mesh_api_client.dart';

extension NativeMeshApi on MeshApiClient {
  Future<List<SchoolVisit>> fetchSchoolVisits(
      AuthSession session, ChildAccount child, DateTime today) async {
    final range = {
      'from': MeshDateUtils.toIsoDate(today.subtract(const Duration(days: 6))),
      'to': MeshDateUtils.toIsoDate(today)
    };
    // Prefer the captured person-scoped entrances endpoint. A 403 is not
    // evidence of an empty day and must not be retried with another identity.
    if (MeshApiClient.isValidPersonUuid(child.contingentGuid)) {
      try {
        return SchoolVisit.parse(await _getJson(
            Uri.https('school.mos.ru', '/api/pass/entrances/v1/visit_durations',
                {...range, 'personId': child.contingentGuid}),
            session,
            includeAuthToken: false));
      } on MeshApiException catch (e) {
        if (![404, 405].contains(e.statusCode)) rethrow;
      }
    }
    if ((child.contractId ?? 0) <= 0 || child.id <= 0)
      throw const MeshApiException('Не удалось получить проходы этого ученика');
    return SchoolVisit.parse(await _getJson(
        Uri.https('school.mos.ru', '/api/family/web/v1/visits', {
          ...range,
          'contract_id': '${child.contractId}',
          'profile_id': '${child.id}'
        }),
        session,
        includeAuthToken: false));
  }

  Future<List<GiftRecipient>> fetchGiftRecipients(
          AuthSession session, ChildAccount child) =>
      _SectionReader(this, session, child, DateTime.now(), 1).giftRecipients();

  Future<List<SectionRecord>> fetchNativeFeed(
          AuthSession session, ChildAccount child, MeshFeed feed,
          {required DateTime date, int groupId = 0, int page = 1}) =>
      _SectionReader(this, session, child, date, page).load(feed, groupId);
}

/// Read-only adapter for the two captures. IDs come from the active profile or a
/// preceding response. `POST` is only used for the captured list/search APIs.
class _SectionReader {
  final MeshApiClient api;
  final AuthSession session;
  final ChildAccount child;
  final DateTime date;
  final int page;
  _SectionReader(this.api, this.session, this.child, this.date, this.page);
  String get iso => MeshDateUtils.toIsoDate(date);
  String get person => child.contingentGuid;
  int? get grade =>
      int.tryParse(RegExp(r'\d+').firstMatch(child.className)?.group(0) ?? '');
  Map<String, String> get student => {'student_id': '${child.id}'};
  Map<String, String> familyHeaders() => {
        ...api._headers(session, includeAuthToken: false, jsonBody: true),
        // A student reads their own diary. Never substitute a student ID/role
        // for a parent session reading their selected child's resources.
        if (session.normalizedRole == 'student' && child.id > 0)
          'Profile-Id': '${child.id}',
        if (session.normalizedRole == 'student' && session.roleId.isEmpty)
          'X-Mes-RoleId': '1',
      };
  Future<dynamic> get(String path, [Map<String, String> q = const {}]) =>
      api._getJsonWithHeaders(
          Uri.https('school.mos.ru', path, q), familyHeaders());
  Future<dynamic> portfolio(String path,
      [Map<String, String> q = const {}]) async {
    if (!MeshApiClient.isValidPersonUuid(person))
      throw const MeshApiException('Не найден профиль портфолио');
    final raw = await api._getJsonWithHeaders(
        Uri.https('school.mos.ru', '/portfolio/app/persons/$person/$path', q),
        api._portfolioHeaders(session));
    if (raw is! Map ||
        !raw.containsKey('data') ||
        (raw['result'] != null && raw['result'] != 'OK')) {
      throw const MeshApiException('Портфолио вернуло неожиданный ответ');
    }
    return raw['data'];
  }

  Future<dynamic> library(String path, [Map<String, String> q = const {}]) =>
      api._getJson(Uri.https('uchebnik.mos.ru', path, q), session,
          subsystem: null, includeAuthToken: false);
  Future<dynamic> news(String path, [Map<String, String> q = const {}]) =>
      api._getJson(Uri.https('school.mos.ru', '/api/news/v2/$path', q), session,
          subsystem: 'webnews',
          mesRole: session.roleId.isEmpty ? '1' : session.roleId,
          includeAuthToken: false);
  Future<dynamic> search(String host, String path, Map<String, dynamic> body,
      [Map<String, String>? query]) async {
    final req = http.Request('POST', Uri.https(host, path, query))
      ..followRedirects = false
      ..headers.addAll(MeshApiClient._apiHeaders(Uri.https(host,path),host == 'school.mos.ru'
          ? familyHeaders()
          : api._headers(session,
              includeAuthToken: false, subsystem: null, jsonBody: true)))
      ..body = jsonEncode(body);
    final r = await api._http
        .send(req)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 20));
    if (r.statusCode < 200 || r.statusCode >= 300)
      throw MeshApiException('Раздел недоступен (${r.statusCode})',
          statusCode: r.statusCode);
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  List<Map<String, dynamic>> rowsOf(dynamic raw) {
    if (raw is! List || raw.any((row) => row is! Map)) {
      throw const MeshApiException('МЭШ вернула неожиданный формат списка');
    }
    return objects(raw);
  }

  void requirePerson() {
    if (!MeshApiClient.isValidPersonUuid(person))
      throw const MeshApiException('В профиле ученика нет идентификатора МЭШ');
  }

  Future<List<Map<String, dynamic>>> dayItems() async {
    requirePerson();
    return rowsOf(await api._getJson(
        Uri.https('uchebnik.mos.ru',
            '/gateway/77/ej/plan/family/v1/schedule_items/by_date', {
          'person_id': person,
          'date': iso,
          'with_course_calendar_info': 'true',
          'with_group_class_subject_info': 'true'
        }),
        session,
        subsystem: 'libw',
        includeAuthToken: false));
  }

  Future<Map> currentYear() async {
    final years = rowsOf(await get('/api/ej/core/family/v1/academic_years'));
    final y = years.where((y) => y['current_year'] == true).firstOrNull ??
        years
            .where((y) =>
                nativeDate(y['begin_date']).compareTo(iso) <= 0 &&
                nativeDate(y['end_date']).compareTo(iso) >= 0)
            .firstOrNull;
    if (y == null)
      throw const MeshApiException('Текущий учебный год не найден');
    return y;
  }

  String yearTitle(Map y) =>
      displayValue(y['name']).replaceAll(RegExp(r'\s*[-–]\s*'), '/');
  Map<String, String> facts(Map<String, dynamic> values) => {
        for (final e in values.entries)
          if (displayValue(e.value).isNotEmpty) e.key: displayValue(e.value)
      };
  Map<String, String> links(dynamic rows) => {
        for (final a in objects(rows))
          if (SectionRecord.validLink(
              displayValue(a['url'] ?? a['link'] ?? a['file_url'])))
            displayValue(a['name'] ?? a['file_name'] ?? 'Вложение'):
                displayValue(a['url'] ?? a['link'] ?? a['file_url'])
      };
  SectionRecord material(Map m) {
    final url = [
          m['launch_url'],
          m['player_url'],
          m['url'],
          m['card_url'],
          m['details_url']
        ].map(displayValue).where(SectionRecord.validLink).firstOrNull ??
        '';
    final subjectIds =
        (m['subject_ids'] is List ? m['subject_ids'] as List : const [])
            .map((id) => '$id')
            .toSet();
    final names = child.groups
        .where((g) => subjectIds.contains('${g.subjectId}'))
        .map((g) => g.name)
        .toSet();
    final subjects = objects(m['material_subject_programs_attributes'])
        .map((s) => displayValue(s['subject_tree_title']))
        .where((s) => s.isNotEmpty);
    return SectionRecord(displayValue(m['name'] ?? m['title']),
        group: subjects.isEmpty
            ? displayValue(m['subject_name'] ?? m['subject'] ?? names.toList())
            : subjects.join(', '),
        description: displayValue(m['description']),
        facts: facts({
          'Автор': m['author_name'] ?? m['author'],
          'Рейтинг': m['rating'] ?? m['average_rating'],
          'Тип': m['business_type'] ?? m['type_name'],
          'Класс': m['class_level_ids']
        }),
        links: {if (SectionRecord.validLink(url)) 'Открыть материал': url});
  }

  Future<Map> gameProfile() async {
    requirePerson();
    final p = await get('/api/gamification/v1/profiles', {'personId': person});
    if (p is! Map || p['id'] is! int || p['balance'] is! num) {
      throw const MeshApiException('МЭШ не вернула игровой профиль ученика');
    }
    return p;
  }

  Future<List<GiftRecipient>> giftRecipients() async {
    if (child.classUid.isEmpty)
      throw const MeshApiException('В профиле не указан идентификатор класса');
    final self = await gameProfile();
    final peers = rowsOf(
        await search('school.mos.ru', '/api/gamification/v1/persons/search', {
      'sorting': {'orderBy': 'firstName', 'direction': 'ASC'},
      'filters': {
        'classUid': child.classUid,
        'isReceiveRewardsAllowed': true,
        'isShowRewardsAllowed': true
      }
    }));
    return [
      for (final r in peers)
        if (r['id'] is int &&
            r['id'] != self['id'] &&
            r['isReceiveRewardsAllowed'] == true &&
            r['isShowRewardsAllowed'] == true)
          GiftRecipient(
              r['id'] as int,
              [displayValue(r['firstName']), displayValue(r['lastName'])]
                  .join(' ')
                  .trim())
    ].where((p) => p.name.isNotEmpty).toList();
  }

  String _giftImage(Map row) {
    final image = row['image'];
    final reward = row['reward'];
    for (final candidate in [
      row['imageUrl'],
      image,
      if (image is Map) image['url'],
      if (image is Map) image['src'],
      row['pictureUrl'],
      row['iconUrl'],
    ]) {
      final url = SectionRecord.giftImage(candidate);
      if (url.isNotEmpty) return url;
    }
    return reward is Map ? _giftImage(reward) : '';
  }

  Future<List<SectionRecord>> load(MeshFeed feed, int groupId) async {
    const rank = '/api/ej/rating/v1/rank';
    final personQ = {'personId': person};
    final rankQ = {...personQ, 'date': iso};
    switch (feed) {
      case MeshFeed.ranking:
        final all = objects(await get('$rank/class', rankQ));
        final own = all.where((r) => r['personId'] == person).firstOrNull;
        if (own == null || own['rank'] is! Map) return [];
        final marks = [
          for (final r in all)
            if (r['rank']?['averageMarkFive'] is num)
              r['rank']['averageMarkFive'] as num
        ];
        final r = own['rank'],
            place = r['rankPlace'] as int?,
            previous = own['previousRank']?['rankPlace'] as int?;
        final delta =
            place == null || previous == null ? null : previous - place;
        return [
          SectionRecord('Место в классе',
              day: iso,
              value: place?.toDouble(),
              facts: facts({
                'Место': place,
                'Изменение': delta == null
                    ? null
                    : delta > 0
                        ? '+$delta'
                        : delta,
                'Мой средний балл': r['averageMarkFive'],
                'Средний по классу': marks.isEmpty
                    ? null
                    : (marks.reduce((a, b) => a + b) / marks.length)
                        .toStringAsFixed(2)
              }))
        ];
      case MeshFeed.subjectRanks:
        return [
          for (final r in objects(await get('$rank/subjects', rankQ)))
            SectionRecord(displayValue(r['subjectName']),
                value: (r['rank']?['rankPlace'] as num?)?.toDouble(),
                facts: facts({
                  'Место': r['rank']?['rankPlace'],
                  'Средний балл': r['rank']?['averageMarkFive']
                }))
        ];
      case MeshFeed.rankHistory:
        return [
          for (final r in objects(await get('$rank/rankShort', {
            ...personQ,
            'beginDate': MeshDateUtils.toIsoDate(
                date.subtract(const Duration(days: 27))),
            'endDate': iso
          })))
            SectionRecord('Позиция в классе',
                day: nativeDate(r['date']),
                value: (r['rankPlace'] as num?)?.toDouble(),
                facts: facts({'Место': r['rankPlace']}))
        ];
      case MeshFeed.finalMarks:
        final y = await currentYear();
        final raw = await get('/api/family/web/v1/final_marks/v2', {
          ...student,
          'person_id': person,
          'academic_year_id': '${y['id']}'
        });
        return [
          for (final s in objects(raw['subjects']))
            SectionRecord(displayValue(s['name']), year: yearTitle(y), facts: {
              for (final p in objects(s['periods']))
                displayValue(p['name']): displayValue(p['final_mark']),
              'Год': displayValue(s['year_mark'])
            })
        ];
      case MeshFeed.markHistory:
        return [
          for (final y
              in objects(await portfolio('academic-performance/final-mark')))
            for (final s in objects(y['subjects']))
              SectionRecord(displayValue(s['name']),
                  year: displayValue(y['yearTitle']).replaceAll('-', '/'),
                  kind: displayValue(y['educationLevel']),
                  facts: {'Год': displayValue(s['yearValue'])})
        ];
      case MeshFeed.portfolioEvents:
      case MeshFeed.awards:
      case MeshFeed.activities:
      case MeshFeed.sports:
      case MeshFeed.culture:
      case MeshFeed.affiliations:
        final endpoint = {
          MeshFeed.portfolioEvents: 'events/list',
          MeshFeed.awards: 'rewards/list',
          MeshFeed.activities: 'employments/list',
          MeshFeed.sports: 'sport-rewards/list',
          MeshFeed.culture: 'cultural/list/',
          MeshFeed.affiliations: 'affilations/list'
        }[feed]!;
        return [
          for (final r in objects(await portfolio(endpoint, {'size': '500'})))
            if (r['isDelete'] != true && r['isDeleted'] != true)
              SectionRecord(
                  displayValue(r['name'] ??
                      r['culturalInstitutionName'] ??
                      r['organizationName']),
                  reference: feed == MeshFeed.portfolioEvents
                      ? displayValue(r['id'])
                      : feed == MeshFeed.awards &&
                              displayValue(r['entityType']).toLowerCase() ==
                                  'event'
                          ? displayValue(r['entityId'])
                          : '',
                  description: displayValue(r['description']),
                  group: displayValue(
                      r['subjects'] ?? r['culturalInstitutionType']),
                  kind: (r['contestId'] != null || r['stageEvent'] != null)
                      ? 'Олимпиады'
                      : displayValue(r['category']),
                  day: nativeDate(r['startDate'] ??
                      r['actionDate'] ??
                      r['date'] ??
                      r['visitTime'] ??
                      r['creationDate']),
                  facts: facts({
                    'Уровень': r['levelEvent'] ?? r['levelReward'],
                    'Организатор': r['organizators'],
                    'Награда': r['statusReward'],
                    'Итог': r['result'] ?? r['participationStatus'],
                    'Этап': r['stageEvent']
                  }),
                  links: links(r['fileReferences']))
        ];
      case MeshFeed.careers:
        final prof = await portfolio('proforientation/getResults');
        return [
          for (final i in objects(prof['industry']?['data']))
            SectionRecord(displayValue(i['industry']),
                facts: facts({
                  'Специальности': i['specs']?['spec'],
                  'Колледжи': i['colleges']?['college']
                }))
        ];
      case MeshFeed.recommendations:
        final rec = await portfolio('proforientation/recommendation/event',
            {if (grade != null) 'classLevel': '$grade'});
        return [
          for (final list in (rec as Map).values)
            for (final r in objects(list))
              SectionRecord(displayValue(r['name']),
                  description: displayValue(r['description']),
                  day: nativeDate(r['dodDate']),
                  facts: facts({
                    'Адрес': r['addressDod'],
                    'Начало': r['startTime'],
                    'Конец': r['endTime']
                  }))
        ];
      case MeshFeed.dayControls:
        final items = await dayItems();
        return [
          for (final l in items)
            if (l['cancelled'] != true &&
                (objects(l['controllable_items']).isNotEmpty ||
                    RegExp('TEST|CONTROL|DIAGNOST|LAB|EXAM|ATTEST',
                            caseSensitive: false)
                        .hasMatch(displayValue(l['course_lesson_type']))))
              SectionRecord(
                  displayValue(l['lesson_name'] ?? 'Проверочная работа'),
                  group: displayValue(l['subject_name']),
                  day: iso,
                  kind: 'Аттестация',
                  facts: facts({
                    'Тема': l['topic_name'],
                    'Вид работы': l['controllable_items']
                  }))
        ];
      case MeshFeed.tests:
        requirePerson();
        final raw = await get('/api/ej/plan/family/v1/test_lessons/period', {
          'student_profile_id': '${child.id}',
          'student_person_id': person,
          'from':
              MeshDateUtils.toIsoDate(date.subtract(const Duration(days: 30))),
          'to': MeshDateUtils.toIsoDate(date.add(const Duration(days: 45)))
        });
        if (raw is! Map || !raw.containsKey('items') || raw['error'] != null) {
          throw const MeshApiException('МЭШ не вернула список контрольных');
        }
        return [
          for (final t in rowsOf(raw['items'] ?? const []))
            SectionRecord(
                displayValue(t['name'] ??
                    t['title'] ??
                    t['course_lesson_type'] ??
                    'Контрольная работа'),
                kind: 'Аттестация',
                group: displayValue(t['subject_name']),
                day: nativeDate(t['date'] ?? t['lesson_date']),
                facts: facts({
                  'Тема': t['lesson_topic'],
                  'Вид работы': t['controllable_items'],
                  'Оценка': t['mark']
                }))
        ];
      case MeshFeed.exams:
        return [
          for (final e in rowsOf(await portfolio('govexams/list/')))
            SectionRecord(
                [displayValue(e['formaGia']), displayValue(e['name'])]
                    .where((s) => s.isNotEmpty)
                    .join(' · '),
                kind: ['ОГЭ', 'ЕГЭ', 'ГВЭ']
                        .contains(displayValue(e['formaGia']).toUpperCase())
                    ? 'Государственный экзамен'
                    : 'Итоговая аттестация',
                group: displayValue(e['name']),
                day: nativeDate(e['date']),
                facts: facts({
                  'Вид экзамена': e['formaGia'],
                  'Балл': e['primaryMarkValue'],
                  'Результат': e['normalizedMarkValue']
                }))
        ];
      case MeshFeed.diagnostics:
        return [
          for (final y in objects(await portfolio(
              'independent-diagnostic-grouped', {'count': '100'})))
            for (final d in objects(y['diagnostics']?['diagnostic']))
              SectionRecord(displayValue(d['name']),
                  kind: 'Диагностика',
                  year: displayValue(y['learningYear']),
                  group: displayValue(d['subject']),
                  day: nativeDate(d['eventDate']),
                  facts: facts({
                    'Балл': d['resultValue'],
                    'Учебный год': y['learningYear'],
                    'Максимум': d['maxResult'],
                    'Процент': d['percentResult'],
                    'Уровень': d['levelType']
                  }))
        ];
      case MeshFeed.debts:
        if (child.classUnitId <= 0)
          throw const MeshApiException('В профиле ученика не указан класс');
        final y = await currentYear();
        return [
          for (final d in rowsOf(await get(
              '/api/ej/core/family/v1/academic_debts', {
            'class_unit_ids': '${child.classUnitId}',
            'academic_year_id': '${y['id']}'
          })))
            if (displayValue(d['student_profile_id'] ?? d['student_id']) ==
                    '${child.id}' ||
                person.isNotEmpty &&
                    (d['person_id'] == person || d['personId'] == person))
              SectionRecord(displayValue(d['subject_name'] ?? d['name']),
                  group: displayValue(d['subject_name']),
                  day: nativeDate(d['date']),
                  facts: facts({
                    'Период': d['period_name'],
                    'Статус': d['status'],
                    'Пересдача': d['deadline']
                  }))
        ];
      case MeshFeed.projects:
      case MeshFeed.portfolioProjects:
        final rows = feed == MeshFeed.projects
            ? (await get(
                '/api/projects/core/project-tasks', personQ))['content']
            : await portfolio('projects/list', {'size': '100'});
        return [
          for (final r in objects(rows))
            SectionRecord(displayValue(r['topic'] ?? r['name'] ?? r['title']),
                description: displayValue(r['description']),
                group: displayValue(r['subject'] ?? r['subjectName']),
                day: nativeDate(r['startDate']),
                until: nativeDate(r['endDate']),
                facts: facts({
                  'Руководитель': r['supervisor'] ?? r['teacherName'],
                  'Статус защиты': r['status'],
                  'Оценка': r['mark'] ?? r['result'],
                  for (final st in objects(r['stages']))
                    displayValue(st['name']): st['deadline'] ?? st['endDate']
                }))
        ];
      case MeshFeed.programs:
        final g = child.groups.where((g) => g.id == groupId).firstOrNull;
        if (g == null) return [];
        final rows = await get('/api/family/web/v1/programs/lesson_plan', {
          ...student,
          'group_id': '$groupId',
          'school_id': '${child.schoolId}'
        });
        return [
          for (final m in objects(rows))
            for (final t in objects(m['topics']))
              for (final l in objects(t['lessons']))
                SectionRecord(displayValue(l['title']),
                    group: g.name,
                    day: nativeDate(l['date']),
                    facts: facts({
                      'Модуль': m['title'],
                      'Тема': t['title'],
                      'ЕГЭ': l['ege_task_name'],
                      'ОГЭ': l['oge_task_name'],
                      'Дидактические единицы': l['didactic_units'],
                      'Учебные пособия': l['books']
                    }))
        ];
      case MeshFeed.planResources:
        final g = child.groups.where((g) => g.id == groupId).firstOrNull;
        if (g == null || child.schoolId <= 0)
          throw const MeshApiException(
              'В профиле не указана школа или учебная группа');
        requirePerson();
        final dated = rowsOf(await get(
            '/api/family/web/v1/programs/lesson_plan', {
          ...student,
          'group_id': '$groupId',
          'school_id': '${child.schoolId}'
        }));
        final lessons = [
          for (final module in dated)
            for (final topic in objects(module['topics']))
              ...objects(topic['lessons'])
        ].where((l) => l['lesson_schedule_id'] is int).toList();
        int distance(Map l) =>
            DateTime.tryParse(nativeDate(l['date']))
                ?.difference(date)
                .inDays
                .abs() ??
            99999;
        lessons.sort((a, b) => distance(a).compareTo(distance(b)));
        if (lessons.isEmpty) return [];
        int? planId;
        bool missingLesson = false;
        for (final id in lessons
            .map((l) => l['lesson_schedule_id'] as int)
            .where((id) => id > 0)
            .toSet()
            .take(3)) {
          try {
            final item = await api._getJsonWithHeaders(
                Uri.https(
                    'school.mos.ru',
                    '/api/family/web/v1/lesson_schedule_items/$id',
                    {...student, 'type': 'OO', 'person_id': person}),
                {
                  ...familyHeaders(),
                  'X-Mes-Role': session.normalizedRole,
                  'X-Mes-HostId': '2',
                });
            if (item is! Map || !item.containsKey('plan_id'))
              throw const MeshApiException(
                  'МЭШ не вернула план в карточке урока');
            if (item['plan_id'] is int && item['plan_id'] > 0) {
              planId = item['plan_id'] as int;
              break;
            }
          } on MeshApiException catch (e) {
            if (e.statusCode != 404) rethrow;
            missingLesson = true;
          }
        }
        if (planId == null) {
          if (missingLesson)
            throw const MeshApiException(
                'Карточка урока программы недоступна (404)',
                statusCode: 404);
          return [];
        }
        final plans = rowsOf(await get('/api/ej/plan/family/v1/lesson_plans', {
          'plan_id': '$planId',
          'school_id': '${child.schoolId}',
          'ignore_owner': 'true',
          'with_modules': 'true',
          'with_topics': 'true',
          'with_lessons': 'true',
          'status': 'for_calendar_plan'
        }));
        return [
          for (final p in plans)
            if (displayValue(p['books']).isNotEmpty)
              SectionRecord('Учебники программы',
                  group: g.name,
                  description: displayValue(p['books']),
                  links: links(p['books']))
            else if ((p['book_nsi_ids'] is List &&
                    (p['book_nsi_ids'] as List).isNotEmpty) ||
                p['main_book_nsi_id'] != null)
              SectionRecord('Учебники программы',
                  group: g.name,
                  description:
                      'В плане указаны учебники, но МЭШ не передала их названия.'),
          for (final p in plans)
            for (final m in objects(p['modules']))
              for (final t in objects(m['topics']))
                for (final l in objects(t['lessons']))
                  if (displayValue(l['books']).isNotEmpty ||
                      displayValue(l['didactic_units']).isNotEmpty ||
                      objects(l['scripts']).isNotEmpty ||
                      objects(l['eom_urls']).isNotEmpty)
                    SectionRecord(displayValue(l['name']),
                        group: g.name,
                        kind: 'Пособия и материалы',
                        facts: facts({
                          'Модуль': m['name'],
                          'Тема': t['name'],
                          'Учебные пособия': l['books'],
                          'Дидактические единицы': l['didactic_units'],
                          'Материалы': l['scripts']
                        }),
                        links: {
                          ...links(l['books']),
                          ...links(l['scripts']),
                          ...links(l['eom_urls'])
                        })
        ];
      case MeshFeed.books:
        requirePerson();
        final raw =
            await get('/api/education_books/v1/issued_materials', personQ);
        if (raw is! Map ||
            raw['books'] is! List ||
            (raw['personId'] != null && raw['personId'] != person)) {
          throw const MeshApiException(
              'МЭШ не вернула книжный фонд этого ученика');
        }
        final books = [
          for (final b in rowsOf(raw['books']))
            SectionRecord(
                displayValue(b['title'] ?? b['name'] ?? b['bookName']),
                group: displayValue(b['subject']),
                facts: facts({
                  'Авторы': b['authors'] ?? b['author'],
                  'Издание': b['publicationYear'] ?? b['year'],
                  'Класс': b['classLevel'],
                  'Выдан': b['issueDate'],
                  'Возврат': b['returnDate'],
                  'Статус': b['status']
                }))
        ];
        if (books.any((b) => b.title.isEmpty))
          throw const MeshApiException('МЭШ вернула книги без названий');
        return books;
      case MeshFeed.calendar:
        final y = await currentYear();
        final plans = await get('/api/ej/core/family/v1/periods_schedules', {
          'academic_year_id': '${y['id']}',
          'student_profile_id': '${child.id}'
        });
        return [
          SectionRecord(yearTitle(y),
              kind: 'Год',
              day: nativeDate(y['begin_date']),
              until: nativeDate(y['end_date'])),
          for (final p in objects(plans))
            for (final r in objects(p['periods']))
              SectionRecord(displayValue(r['name']),
                  kind: r['vacation'] == true || r['is_vacation'] == true
                      ? 'Каникулы'
                      : 'Учебный период',
                  day: nativeDate(r['begin_date']),
                  until: nativeDate(r['end_date']))
        ];
      case MeshFeed.holidays:
        final y = await currentYear();
        final id = y['calendar_id'];
        if (id is! int) return [];
        return [
          for (final h in objects(await get(
              '/api/ej/core/family/v1/calendars/$id/calendar_transpositions')))
            SectionRecord(
                displayValue(h['note'] ??
                    (h['is_holiday'] == true
                        ? 'Праздничный день'
                        : 'Перенос учебного дня')),
                day: nativeDate(h['date']),
                kind: h['is_holiday'] == true ? 'Праздник' : 'Перенос')
        ];
      case MeshFeed.channels:
        final raw = await news('channels', {'page': '$page', 'per_page': '50'});
        return [
          for (final c in objects(raw['data']))
            SectionRecord(displayValue(c['name']),
                description: displayValue(c['description']),
                facts: facts({'Публикации': c['all_news_count']}))
        ];
      case MeshFeed.news:
        final payload = await news('news/users/v2', {
          'is_personal': 'true',
          'with_instances': 'true',
          'is_system': 'false',
          'page': '$page',
          'per_page': '30'
        });
        final rows = objects(payload['data']);
        if (rows.isEmpty && page == 1)
          rows.addAll(objects((await news('news/top'))['data']));
        return [
          for (final n in rows)
            SectionRecord(displayValue(n['name']),
                group: displayValue(n['channel']),
                day: nativeDate(n['published_at']),
                description: objects(n['content'])
                    .where((c) => c['type'] == 'TEXT')
                    .map((c) => displayValue(c['value']))
                    .join('\n'),
                facts: facts({'Анонс': n['short_content']}),
                links: links(n['attachments']))
        ];
      case MeshFeed.events:
        final y = await currentYear();
        String ru(dynamic v) => nativeDate(v).split('-').reversed.join('.');
        return [
          for (final e
              in objects(await get('/api/ej/organizer/family/v1/events', {
            'school_id': '${child.schoolId}',
            'begin_date': ru(y['begin_date']),
            'end_date': ru(y['end_date'])
          })))
            SectionRecord(displayValue(e['title']),
                day: nativeDate(e['date']),
                until: nativeDate(e['date_end']),
                description: displayValue(e['description']),
                links: {
                  ...links(e['s3attachments']),
                  if (SectionRecord.validLink(displayValue(e['external_link'])))
                    'Материалы мероприятия': displayValue(e['external_link'])
                },
                facts: facts({
                  'Место': e['address'],
                  'Начало': e['interval_start'],
                  'Организатор': e['organization_name'],
                  'Программа': e['activity_program']
                }))
        ];
      case MeshFeed.lessonMaterials:
        final lessons = await dayItems();
        final lists = await Future.wait(lessons
            .where((l) =>
                l['lesson_id'] is int &&
                l['subject_id'] is int &&
                l['cancelled'] != true)
            .map((l) async {
          final raw = await get('/api/family/materials/v1/compilations', {
            'lesson_id': '${l['lesson_id']}',
            'student_profile_id': '${child.id}',
            'date': iso,
            'subject_ids': '${l['subject_id']}',
            if (grade != null) 'class_level_ids': '$grade'
          });
          return [
            for (final m in objects(raw['data']))
              material({...m, 'subject_name': l['subject_name']})
          ];
        }));
        return lists.expand((r) => r).toList();
      case MeshFeed.materials:
      case MeshFeed.courses:
        final raw =
            await search('uchebnik.mos.ru', '/search/api/v3/materials', {
          'query': {
            'filter': {
              if (grade != null) 'class_level_ids': [grade],
              if (feed == MeshFeed.courses) 'aliases': ['course']
            }
          },
          'sort': {'field': 'score', 'order': 'desc'},
          'scope': 'catalogue',
          'page': page,
          'per_page': 30
        });
        return objects(raw['data']).map(material).toList();
      case MeshFeed.history:
        return objects(await library('/cms/api/v4/materials',
                {'sort_by_view': 'true', 'page': '$page', 'per_page': '30'}))
            .map(material)
            .toList();
      case MeshFeed.workbooks:
        requirePerson();
        final raw = await api._getJsonWithHeaders(
            Uri.https('school.mos.ru', '/api/ej/workbook/v1/workBook/latest',
                personQ),
            {
              ...api._portfolioHeaders(session),
              if (session.roleId.isNotEmpty)
                'X-Mes-RoleId': session.roleId
              else if (session.normalizedRole == 'student')
                'X-Mes-RoleId': '1',
            });
        // Both captures together only establish the empty array. There is no
        // verified notebook schema or launch/save operation yet.
        if (raw is List && raw.isEmpty) return [];
        throw const MeshApiException(
            'Формат электронной тетради ещё не подтверждён');
      case MeshFeed.compilations:
        final out = <SectionRecord>[];
        final blocks = await library('/cms/api/v5/main_page');
        for (final b in objects(blocks)) {
          for (final e in objects(b['entities'])) {
            if (e['visible'] != false && e['title'] != null)
              out.add(SectionRecord(displayValue(e['title']),
                  group: displayValue(b['title']),
                  description: displayValue(b['description']),
                  links: {
                    if (SectionRecord.validLink(
                        displayValue(e['external_url'])))
                      'Открыть подборку': displayValue(e['external_url'])
                  },
                  facts: facts({'Класс': e['class_level_ids']})));
          }
        }
        return out;
      case MeshFeed.gameProfile:
        final p = await gameProfile();
        return [
          SectionRecord('Баланс звёзд', value: (p['balance'] as num).toDouble())
        ];
      case MeshFeed.challenges:
      case MeshFeed.sentGifts:
      case MeshFeed.gameRank:
      case MeshFeed.prizes:
        final works = feed == MeshFeed.challenges,
            rating = feed == MeshFeed.gameRank;
        final gifts = feed == MeshFeed.prizes;
        final self = gifts ? null : await gameProfile();
        final id = self?['id'];
        final pagination = {'pageNumber': page, 'pageSize': 50};
        if (feed == MeshFeed.sentGifts) {
          final history = await search(
              'school.mos.ru', '/api/gamification/v1/profiles/$id/rewards', {
            'pagination': pagination,
            'sorting': {'orderBy': 'purchasedAt', 'direction': 'DESC'}
          }, {
            'from': 'ME',
            'to': 'OTHERS'
          });
          return [
            for (final r in rowsOf(history['content']))
              SectionRecord(displayValue(r['name']),
                  imageUrl: _giftImage(r),
                  day: nativeDate(r['purchasedAt']))
          ];
        }
        if (rating && child.classUid.isEmpty) return [];
        final raw = await search(
            'school.mos.ru',
            '/api/gamification/v1/${works ? 'profiles/$id/works/search' : rating ? 'persons/rating' : 'rewards/search'}',
            {
              'pagination': pagination,
              'sorting': {
                'orderBy': works
                    ? 'publishedAt'
                    : rating
                        ? 'rating'
                        : 'priority',
                'direction': rating ? 'ASC' : 'DESC'
              },
              'filters': works
                  ? {
                      'workTypeIds': [2, 3],
                      if (grade != null) 'parallelIds': [grade]
                    }
                  : rating
                      ? {
                          'classUid': child.classUid,
                          'startedAt':
                              '${MeshDateUtils.toIsoDate(DateTime(date.year, date.month))}T00:00:00',
                          'endedAt':
                              '${MeshDateUtils.toIsoDate(DateTime(date.year, date.month + 1, 0))}T23:59:59'
                        }
                      : {
                          'rewardTypes': ['GIFT'],
                          'statuses': ['ACTIVE'],
                          'isEmptyHidden': true
                        }
            });
        return [
          for (final r in rowsOf(raw['content']))
            if (rating && r['profileId'] == id)
              SectionRecord('Место в игровом рейтинге',
                  value: (r['rating'] as num?)?.toDouble())
            else if (gifts &&
                r['rewardType'] == 'GIFT' &&
                r['status'] == 'ACTIVE' &&
                r['id'] is int &&
                r['points'] is num &&
                r['balance'] != 0)
              SectionRecord(displayValue(r['name']),
                  reference: displayValue(r['id']),
                  imageUrl: _giftImage(r),
                  value: (r['points'] as num).toDouble())
            else if (works)
              SectionRecord(displayValue(r['name']),
                  kind: displayValue(r['workType']),
                  reference: displayValue(r['id']),
                  description: displayValue(r['description']),
                  until: nativeDate(r['executionEndedAt']),
                  value: (r['points'] as num?)?.toDouble(),
                  facts: facts({'Выполнение': r['executionStatus']}),
                  links: {
                    for (final e in links(r['materials']).entries)
                      if (MeshApiClient.isTrustedMeshUri(Uri.parse(e.value)))
                        e.key: e.value
                  })
        ];
      case MeshFeed.help:
        return meshHelpEntries;
    }
  }
}

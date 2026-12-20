import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/custom_event.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/native_section.dart';
import 'package:meshup_app/core/models/schedule_day.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/homeworks_screen.dart';
import 'package:meshup_app/ui/screens/native_sections.dart';

const guid = '00000001-aaaa-bbbb-cccc-000000000001';
const student = ChildAccount(
    id: 9,
    contingentGuid: guid,
    firstName: '',
    lastName: '',
    classUid: 'my-class',
    classUnitId: 18);
const session = AuthSession(token: 'fixture', role: 'student', profileId: 9);
final day = DateTime(2026, 11, 18);
http.Response ok(Object json) =>
    http.Response.bytes(utf8.encode(jsonEncode(json)), 200);
LessonItem lesson(String id, String time,
        {String? title, String source = 'PLAN'}) =>
    LessonItem(
        id: id,
        date: '2026-11-18',
        subjectName: title ?? id,
        startTime: time,
        endTime: '14:15',
        source: source);
const personal = CustomEvent(
    id: '1',
    title: 'Мой зачёт',
    startTime: '09:20',
    dateIso: '2026-11-18',
    isExam: true);
const work = [
  HomeworkItem(
      id: '1',
      dueDate: '2000-01-01',
      subjectName: 'Старое',
      description: 'Готовое',
      isDone: true),
  HomeworkItem(
      id: '2',
      dueDate: '2099-01-01',
      subjectName: 'Новое',
      description: 'В работе')
];

class _Memory extends SettingsService {
  @override
  Future<void> saveSettings(AppSettings settings) async {}
  @override
  Future<void> saveSession(AuthSession? s) async {}
}

class _Feeds extends AppController {
  _Feeds() : super(storage: _Memory());
  final data = <MeshFeed, SectionSnapshot>{};
  final fail = <MeshFeed>{};
  @override
  List<HomeworkItem> get homeworks => work;
  @override
  SectionSnapshot? cachedFeed(MeshFeed f, DateTime date, int group, int page) =>
      data[f];
  @override
  Future<void> refreshNativeFeed(
      MeshFeed f, DateTime date, int group, int page) async {
    if (fail.contains(f))
      throw const MeshApiException('denied', statusCode: 403);
    data[f] = SectionSnapshot([], DateTime.now().millisecondsSinceEpoch);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('merged timeline, stable keys, relative lesson inversions and reset',
      () {
    final ls = [
      lesson('3', '10:00'),
      lesson('1', '9:00', title: '«Разговоры о важном»', source: 'EC'),
      lesson('2', '09:10', source: 'AE')
    ];
    final plain = ScheduleDay(ls, [personal], []),
        k = plain.entries.map((s) => s.key).toList();
    expect(plain.entries.map((s) => s.title),
        ['«Разговоры о важном»', '2', 'Мой зачёт', '3']);
    expect(plain.lessonNumbers, {k[0]: 1, k[3]: 2});
    expect(ScheduleDay(ls, [personal], [k[2], k[0], k[1], k[3]]).movedLessons,
        isEmpty);
    final manual = ScheduleDay(ls, [personal], [k[3], k[1], k[0], k[2]]);
    expect(manual.movedLessons, {k[0], k[3]});
    expect(manual.entries.first.time, '10:00–14:15');
    final fresh = ScheduleDay([...ls, lesson('4', '09:15', source: 'AE')], [],
        manual.entries.map((s) => s.key).toList());
    expect(fresh.entries.map((s) => s.title),
        ['3', '2', '4', '«Разговоры о важном»']);
    final grouped = ScheduleDay(ls, [personal], [ScheduleDay.groupedKey]);
    expect(grouped.entries.first.isLesson, true);
    expect(grouped.entries.first.afterLessons, false);
    expect(ScheduleDay(ls, [personal], []).movedLessons, isEmpty);
    expect(
        CustomEvent.fromJson(personal.copyWith(note: 'устно').toJson()).isExam,
        true);
  });
  test('awards join by explicit event ID; generic orphans are not cards', () {
    const a = SectionRecord('Призёр',
        reference: '42', facts: {'Награда': 'Разовая награда'});
    expect(describeAward(a, {}), isNull);
    expect(
        describeAward(
                SectionRecord.fromJson(a.toJson()), {'42': 'Тур по физике'})!
            .title,
        'Тур по физике — Призёр');
    expect(
        describeAward(
            const SectionRecord('Диплом', description: 'За исследование'), {}),
        isNotNull);
  });
  test('status filters do not remove older or completed homework', () {
    final view = HomeworkView(day);
    expect(view.select(work, HomeworkFilterLayout.panel, HomeworkFilter.all),
        work);
    expect(
        view.select(
            work, HomeworkFilterLayout.panel, HomeworkFilter.unfinished),
        [work.last]);
    expect(view.select(work, HomeworkFilterLayout.menu, HomeworkFilter.done),
        [work.first]);
    final cfg = AppSettings.fromJson(
        {'showHomeworkPresets': false, 'homeworkStatus': 'done'});
    expect(cfg.homeworkFilterLayout, HomeworkFilterLayout.hidden);
    expect(cfg.homeworkFilter, HomeworkFilter.done);
    final migrated = AppSettings.fromJson({
      'schoolTiles': ['meshLibrary', 'bookFund'],
      'enabledMeshExtras': ['marks_workbooks']
    });
    expect(migrated.schoolTiles, [SchoolTileId.bookFund]);
    expect(migrated.enabledMeshExtras, isEmpty);
  });
  test(
      'successful empty, service error in HTTP 200 and unexpected shapes are distinct',
      () async {
    Object result = {'error': null, 'items': null};
    final api = MeshApiClient(httpClient: MockClient((r) async {
      expect(r.headers['x-mes-roleid'], '1');
      expect(r.headers['profile-id'], '9');
      return ok(result);
    }));
    Future<List<SectionRecord>> read(MeshFeed f) =>
        api.fetchNativeFeed(session, student, f, date: day);
    expect(await read(MeshFeed.tests), isEmpty);
    result = {
      'items': null,
      'error': {'code': 'error'}
    };
    await expectLater(read(MeshFeed.tests), throwsA(isA<MeshApiException>()));
    result = {'personId': guid, 'books': []};
    expect(await read(MeshFeed.books), isEmpty);
    result = {'unexpected': []};
    await expectLater(read(MeshFeed.books), throwsA(isA<MeshApiException>()));
    result = {'personId': 'other', 'books': []};
    await expectLater(read(MeshFeed.books), throwsA(isA<MeshApiException>()));
  });
  test(
      'rank is rankPlace, exams classified from form and diagnostic retains year',
      () async {
    final api = MeshApiClient(httpClient: MockClient((r) async {
      if (r.url.path.endsWith('/rankShort')) {
        expect(r.url.queryParameters['beginDate'], '2026-10-22');
        return ok([
          {'date': '2026-11-18', 'rankPlace': 2, 'averageMarkFive': 4.9}
        ]);
      }
      if (r.url.path.contains('govexams'))
        return ok({
          'data': [
            {'name': 'Физика', 'date': '2026-06-03', 'formaGia': 'ОГЭ'}
          ]
        });
      return ok({
        'data': [
          {
            'learningYear': '2024-2025',
            'diagnostics': {
              'diagnostic': [
                {'name': 'Диагностика', 'eventDate': '2025-03-12'}
              ]
            }
          }
        ]
      });
    }));
    Future<SectionRecord> read(MeshFeed f) async =>
        (await api.fetchNativeFeed(session, student, f, date: day)).single;
    expect((await read(MeshFeed.rankHistory)).value, 2);
    expect((await read(MeshFeed.exams)).kind, 'Государственный экзамен');
    final d = await read(MeshFeed.diagnostics);
    expect(d.day, '2025-03-12');
    expect(d.facts['Учебный год'], '2024-2025');
  });
  test('class debt scope, workbook empty array, no unsupported notebook launch',
      () async {
    final api = MeshApiClient(httpClient: MockClient((r) async {
      if (r.url.path.endsWith('/latest')) {
        expect(r.headers['x-mes-subsystem'], 'studentportfolioweb');
        expect(r.headers.containsKey('profile-id'), false);
        return ok([]);
      }
      if (r.url.path.endsWith('/academic_years'))
        return ok([
          {'id': 7, 'current_year': true}
        ]);
      expect(r.url.queryParameters,
          {'class_unit_ids': '18', 'academic_year_id': '7'});
      return ok([
        {'student_id': 10, 'name': 'Чужая задолженность'},
        {'student_profile_id': '9', 'name': 'Моя задолженность'}
      ]);
    }));
    expect(
        (await api.fetchNativeFeed(session, student, MeshFeed.debts, date: day))
            .single
            .title,
        'Моя задолженность');
    expect(
        await api.fetchNativeFeed(session, student, MeshFeed.workbooks,
            date: day),
        isEmpty);
  });
  test(
      'game: prices from points, explicit class consent, only captured read operations',
      () async {
    final paths = <String>[];
    final api = MeshApiClient(httpClient: MockClient((r) async {
      final path = r.url.path;
      paths.add(path);
      if (r.method == 'GET' && path.endsWith('/profiles'))
        return ok({'id': 17, 'balance': 30});
      final body = jsonDecode(r.body);
      if (path.endsWith('/persons/search')) {
        expect(body['filters'], {
          'classUid': 'my-class',
          'isReceiveRewardsAllowed': true,
          'isShowRewardsAllowed': true
        });
        return ok([
          for (final (id, allowed) in [(17, true), (18, false), (19, true)])
            {
              'id': id,
              'firstName': 'Ученик $id',
              'isReceiveRewardsAllowed': allowed,
              'isShowRewardsAllowed': true
            }
        ]);
      }
      if (path.endsWith('/rewards/search'))
        return ok({
          'content': [
            {
              'id': 8,
              'name': 'Кот',
              'points': 15,
              'image': {'url': '/static/cat.png'},
              'balance': 444,
              'rewardType': 'GIFT',
              'status': 'ACTIVE'
            }
          ]
        });
      if (path.endsWith('/17/rewards')) {
        expect(r.url.queryParameters, {'from': 'ME', 'to': 'OTHERS'});
        expect(body.containsKey('pagination'), true);
        return ok({
          'content': [
            {
              'name': 'Кот',
              'purchasedAt': '2026-11-01',
              'imageUrl': 'https://other.example/cat.png',
              'reward': {
                'imageUrl': 'https://school.mos.ru/static/sent.png?sig=example'
              },
              'from': {'firstName': 'secret'}
            }
          ]
        });
      }
      fail('unexpected game method/path');
    }));
    expect((await api.fetchGiftRecipients(session, student)).single.id, 19);
    final g = (await api.fetchNativeFeed(session, student, MeshFeed.prizes,
            date: day))
        .single;
    expect(g.value, 15);
    expect(g.reference, '8');
    expect(g.imageUrl, 'https://school.mos.ru/static/cat.png');
    expect(SectionRecord.fromJson(g.toJson()).imageUrl, g.imageUrl);
    final h = (await api.fetchNativeFeed(session, student, MeshFeed.sentGifts,
            date: day))
        .single;
    expect(h.imageUrl, 'https://school.mos.ru/static/sent.png?sig=example');
    expect(h.toJson(), isNot(contains('imageUrl')));
    expect(jsonEncode(h.toJson()), isNot(contains('secret')));
    expect(SectionRecord.giftImage('//other.example/cat.png'), isEmpty);
    expect(paths.length, 5);
  });
  test(
      'plan resources use real group/lesson/plan chain and preserve ambiguous book references',
      () async {
    const c = ChildAccount(
        id: 9,
        contingentGuid: guid,
        firstName: '',
        lastName: '',
        schoolId: 7,
        groups: [StudentSectionInfo(id: 5, name: 'Физика')]);
    var available = false;
    final visited = <String>[];
    final api = MeshApiClient(httpClient: MockClient((r) async {
      visited.add(r.url.pathSegments.last);
      if (r.url.path.endsWith('/lesson_plan')) {
        expect(r.url.queryParameters['group_id'], '5');
        return ok([
          {
            'topics': [
              {
                'lessons': [
                  {'lesson_schedule_id': 12, 'date': '2026-11-18'},
                  {'lesson_schedule_id': 13, 'date': '2026-11-20'}
                ]
              }
            ]
          }
        ]);
      }
      if (r.url.path.endsWith('/12')) return http.Response('', 404);
      if (r.url.path.endsWith('/13')) {
        expect(r.headers['x-mes-hostid'], '2');
        expect(r.headers['x-mes-role'], 'student');
        return ok({'plan_id': 44});
      }
      expect(r.url.queryParameters['plan_id'], '44');
      return ok([
        {
          'modules': [],
          'books': null,
          'book_nsi_ids': available ? ['reference'] : []
        }
      ]);
    }));
    Future<List<SectionRecord>> read() =>
        api.fetchNativeFeed(session, c, MeshFeed.planResources,
            date: day, groupId: 5);
    expect(await read(), isEmpty);
    expect(visited, ['lesson_plan', '12', '13', 'lesson_plans']);
    available = true;
    expect(
        (await read()).single.description, contains('не передала их названия'));
  });
  testWidgets(
      'pick a gift and classmate; demo never claims a transfer or reduces balance',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(800, 1100);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final c = AppController(storage: _Memory());
    await c.enterDemoMode();
    await t.pumpWidget(MaterialApp(home: GamificationScreen(c)));
    await t.pumpAndSettle();
    await t.tap(find.text('Подарить'));
    await t.pumpAndSettle();
    expect(find.textContaining('не хватает 75'), findsOneWidget);
    await t.tap(find.text('Значок исследователя'));
    await t.pumpAndSettle();
    await t.tap(find.text('Выбрать получателя'));
    await t.pumpAndSettle();
    await t.tap(find.text('Демо-одноклассник'));
    await t.pumpAndSettle();
    expect(find.textContaining('списание звёзд недоступны'), findsOneWidget);
    expect(find.text('125 ★'), findsOneWidget);
    expect(find.textContaining('Подарок отправлен'), findsNothing);
    await t.tap(find.text('Отправленные'));
    await t.pumpAndSettle();
    expect(find.text('МЭШ пока не вернула записей'), findsOneWidget);
  });
  testWidgets('compact menu can show history and completed or pending rows',
      (t) async {
    final c = _Feeds();
    await c.updateSettings(c.settings.copyWith(
        homeworkFilterLayout: HomeworkFilterLayout.menu,
        homeworkFilter: HomeworkFilter.all));
    await t.pumpWidget(MaterialApp(home: HomeworksScreen(ctrl: c)));
    await t.pumpAndSettle();
    expect(find.text('На завтра'), findsNothing);
    expect(find.text('Старое'), findsOneWidget);
    expect(find.text('Новое'), findsOneWidget);
    await t.tap(find.byTooltip('Фильтр заданий: Все задания'));
    await t.pumpAndSettle();
    await t.tap(find.text('Выполненные'));
    await t.pumpAndSettle();
    expect(find.text('Старое'), findsOneWidget);
    expect(find.text('Новое'), findsNothing);
  });
  testWidgets('partial resources failure is not a false empty state',
      (t) async {
    const empty = 'Пособия и учебники: записей пока нет';
    final c = _Feeds()..fail.add(MeshFeed.planResources);
    await t.pumpWidget(MaterialApp(home: SubjectProgramsScreen(c)));
    await t.pumpAndSettle();
    await t.tap(find.text('Пособия и учебники'));
    await t.pumpAndSettle();
    expect(find.text('Часть источников недоступна'), findsOneWidget);
    expect(find.textContaining('Доступ ограничен'), findsOneWidget);
    expect(find.text(empty), findsNothing);
    c.fail.clear();
    await t.tap(find.byTooltip('Обновить'));
    await t.pumpAndSettle();
    expect(find.text(empty), findsOneWidget);
    expect(find.text('Часть источников недоступна'), findsNothing);
  });
  testWidgets(
      'rank history has accessible date/place series, no score bars or hashes',
      (t) async {
    final c = AppController(storage: _Memory());
    await c.enterDemoMode();
    await t.pumpWidget(MaterialApp(home: ClassRatingScreen(c)));
    await t.pumpAndSettle();
    await t.tap(find.text('Динамика за 4 недели'));
    await t.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('#'), findsNothing);
    await t.ensureVisible(find.text('Значения по датам'));
    await t.tap(find.text('Значения по датам'));
    await t.pumpAndSettle();
    expect(find.text('5 место'), findsOneWidget);
    expect(find.text('3 место'), findsOneWidget);
  });
}

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/native_section.dart';
import 'package:meshup_app/core/models/olympiad_models.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/widgets/cdz_browser_sheet.dart';
import 'package:meshup_app/ui/screens/olympiads_screen.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/core/services/demo_data.dart';
import 'package:meshup_app/ui/screens/native_sections.dart';
import 'package:meshup_app/ui/screens/settings_screen.dart';

const session = AuthSession(
    token: 'fixture',
    cookieHeader: 'aupd_current_role=2:1; example=ok',
    profileId: 3);
const guid = '11111111-2222-3333-4444-555555555555';
const child =
    ChildAccount(id: 5, contingentGuid: guid, firstName: '', lastName: '');
http.Response jsonResponse(Object v) =>
    http.Response.bytes(utf8.encode(jsonEncode(v)), 200);

/// No platform channels or file I/O inside widget-test fake time.
class _MemoryStorage extends SettingsService {
  @override
  Future<void> saveSession(AuthSession? session) async {}
  @override
  Future<void> saveSettings(AppSettings settings) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('legacy attendance IDs are discarded without restoring hidden tiles',
      () {
    final s = AppSettings.fromJson({
      'schoolTiles': ['attendance', 'classRating'],
      'enabledMeshExtras': ['schedule_attendance', 'marks_rating'],
      'showWebFallbackLink': false,
      'showProfileSyncPill': false,
      'hideSchoolPassWhenEmpty': true
    });
    expect(s.schoolTiles, [SchoolTileId.classRating]);
    expect(s.enabledMeshExtras, ['marks_rating']);
    final copy = AppSettings.fromJson(s
        .copyWith(
            showProfileSchoolName: false, showScheduleProfileHeader: false)
        .toJson());
    expect(copy.showProfileSyncPill, false);
    expect(copy.showWebFallbackLink, false);
    expect(copy.hideSchoolPassWhenEmpty, true);
    expect(copy.showProfileSchoolName, false);
    expect(copy.showScheduleProfileHeader, false);
    expect(copy.showProfileSchoolPassPill, true);
    expect(const AppSettings().enabledOptionalMeshCount, 0);
  });
  test(
      'visits preserve separate intervals; missing exit means in school, not yesterday’s exit',
      () async {
    var calls = 0;
    final api = MeshApiClient(httpClient: MockClient((r) async {
      calls++;
      expect(r.url.path, '/api/pass/entrances/v1/visit_durations');
      expect(r.url.queryParameters['personId'], guid);
      expect(r.url.queryParameters['to'], '2026-11-18');
      return jsonResponse({
        'payload': [
          {
            'date': '2026-11-18',
            'visits': [
              {'in': '12:20', 'out': null},
              {'in': '08:14', 'out': '11:00', 'duration': '2 ч 46 мин'}
            ]
          },
          {
            'date': '2026-11-17',
            'visits': [
              {'in': '08:10', 'out': '15:12'}
            ]
          }
        ]
      });
    }));
    final visits =
        await api.fetchSchoolVisits(session, child, DateTime(2026, 11, 18));
    expect(calls, 1);
    expect(visits.length, 3);
    expect(SchoolVisit.summary(visits, '2026-11-18'), 'Зашёл в школу в 12:20');
    expect(SchoolVisit.summary(visits, '2026-11-17'),
        'Зашёл в 08:10 · вышел в 15:12');
    expect(SchoolVisit.summary(visits, '2026-11-19'), 'Сегодня проходов нет');
  });
  test('class average is calculated without retaining classmates', () async {
    final api = MeshApiClient(httpClient: MockClient((r) async {
      expect(r.url.queryParameters, {'personId': guid, 'date': '2026-11-18'});
      expect(r.followRedirects, isFalse);
      return jsonResponse([
        {
          'personId': 'private-classmate',
          'rank': {'averageMarkFive': 4}
        },
        {
          'personId': guid,
          'rank': {'averageMarkFive': 5, 'rankPlace': 2},
          'previousRank': {'rankPlace': 4}
        }
      ]);
    }));
    final r = (await api.fetchNativeFeed(session, child, MeshFeed.ranking,
            date: DateTime(2026, 11, 18)))
        .single;
    expect(r.facts['Средний по классу'], '4.50');
    expect(r.facts['Изменение'], '+2');
    expect(jsonEncode(r.toJson()), isNot(contains('private-classmate')));
  });
  test('catalog years, role cookie & real optional score/appeal shape',
      () async {
    expect(OlympiadDictEntry.parseList([2026]).single.name, '2026/2027');
    final api = MeshApiClient(httpClient: MockClient((r) async {
      expect(r.headers['cookie'], 'example=ok; aupd_current_role=19:1');
      expect(r.headers['x-mes-subsystem'], 'constuweb');
      return jsonResponse({
        'hiddenTotal': 1,
        'page': {
          'content': [
            {'contestId': 'c1', 'contestName': 'Тур'}
          ]
        }
      });
    }));
    expect((await api.fetchContestsOverview(session)).items.single.contestId,
        'c1');
    final result = OlympiadResultModel.fromApiPayload({
      'hasResult': true,
      'resultModel': {
        'score': {'mark': 5, 'markScale': 10},
        'tasks': [
          {'score': 1, 'maxScore': 2}
        ]
      }
    })!;
    expect(result.score!.scorePercent, .5);
    expect(OlympiadResultModel.fromJson(result.toJson()).tasks.single.status,
        'Частично');
    expect(OlympiadResultModel.fromApiPayload({'hasResult': false}), isNull);
    expect(
        OlympiadAppealConfig.fromJson({}, appealResponse: {
          'appealSummaryStatus': 'Рассмотрена',
          'conclusion': 'Балл изменён'
        }).conclusion,
        'Балл изменён');
  });
  test('historical marks use the active UUID and actual portfolio envelope',
      () async {
    final api = MeshApiClient(httpClient: MockClient((r) async {
      expect(r.url.path,
          '/portfolio/app/persons/$guid/academic-performance/final-mark');
      expect(r.headers['x-mes-subsystem'], 'studentportfolioweb');
      return jsonResponse({
        'data': [
          {
            'yearTitle': '2025-2026',
            'educationLevel': 'ООО',
            'subjects': [
              {'name': 'Физика', 'yearValue': '5'}
            ]
          }
        ]
      });
    }));
    final r = (await api.fetchNativeFeed(session, child, MeshFeed.markHistory,
            date: DateTime.now()))
        .single;
    expect(r.year, '2025/2026');
    expect(r.kind, 'ООО');
    expect(r.facts['Год'], '5');
  });
  test('a registration, submitted work or stale end date cannot launch a tour',
      () {
    final now = DateTime.utc(2026, 11, 18, 10);
    bool active(String status,
            {String end = '2026-11-18T11:00:00Z', String state = ''}) =>
        OlympiadParsing.isTourActive(
            startAt: '2026-11-18T09:00:00Z',
            finishAt: end,
            statusCode: status,
            passingState: state,
            now: now);
    expect(active('STARTED'), true);
    expect(active('REGISTRATION_OPEN'), false);
    expect(active('STARTED', end: '2026-11-18T10:00:00Z'), false);
    expect(active('STARTED', state: 'FINISHED_TEST'), false);
    expect(active('REVIEW_STARTED'), false);
  });
  test('offline snapshot cannot be restored by a different parent or child',
      () {
    final p = DemoData.profile();
    final own = session.copyWith(
        profileId: p.profileId,
        studentId: p.effectiveStudentId,
        personGuid: p.effectiveGuid);
    final cache = CachedDiarySnapshot(profile: p);
    expect(cache.matchesSession(own), true);
    expect(cache.matchesSession(own.copyWith(studentId: 42)), false);
    expect(cache.matchesSession(own.copyWith(profileId: 4)), false);
    expect(cache.matchesSession(own.copyWith(personGuid: guid)), false);
  });
  test(
      'service controls membership; a different student does not become registered',
      () async {
    final api = MeshApiClient(httpClient: MockClient((r) async {
      expect(r.method, 'GET');
      expect(r.url.path.endsWith('/participant'), true);
      return jsonResponse({
        'personId': guid,
        'registeredAt': '2026-11-16T12:00:00Z',
        'passingState': 'REGISTERED'
      });
    }));
    expect(
        await api.isContestRegistered(
            session.copyWith(personGuid: guid), 'contest_a'),
        true);
    expect(
        await api.isContestRegistered(
            session.copyWith(personGuid: 'not-the-selected-child'),
            'contest_a'),
        false);
  });
  test(
      'a parent GUID or sibling from another profile gateway is never a fallback',
      () async {
    final api = MeshApiClient(httpClient: MockClient((r) async {
      expect(r.url.path, endsWith('/profile'));
      final records = [
        {'id': 4},
        {'id': 5, 'contingent_guid': guid},
      ];
      return jsonResponse({
        'profile': {
          'id': 3,
          'type': 'parent',
          'contingent_guid': 'parent-fixture-guid'
        },
        'children': r.url.path.contains('/mobile/')
            ? records.reversed.toList()
            : records,
      });
    }));
    final p = await api
        .fetchProfile(session.copyWith(role: 'parent', personGuid: guid));
    expect(p.effectiveStudentId, 4);
    expect(p.effectiveGuid, isEmpty);
    expect(p.copyWith(selectedChildIndex: 1).effectiveGuid, guid);
    expect(
        CachedDiarySnapshot(profile: p)
            .matchesSession(session.copyWith(studentId: 4)),
        false);
  });
  test('pass compatibility uses the child contract, not a 403 as an empty day',
      () async {
    var status = 404, compatibilityCalls = 0;
    final api = MeshApiClient(httpClient: MockClient((r) async {
      if (r.url.path.endsWith('/visit_durations'))
        return http.Response('', status);
      compatibilityCalls++;
      expect(r.url.queryParameters['profile_id'], '5');
      expect(r.url.queryParameters['contract_id'], '12');
      return jsonResponse({'payload': []});
    }));
    final c = child.copyWith(contractId: 12);
    expect(await api.fetchSchoolVisits(session, c, DateTime(2026, 11, 18)),
        isEmpty);
    status = 403;
    await expectLater(api.fetchSchoolVisits(session, c, DateTime(2026, 11, 18)),
        throwsA(isA<MeshApiException>()));
    expect(compatibilityCalls, 1);
  });
  test('contest results require a matched pupil and participant ID', () async {
    int? resultId = 9;
    final api = MeshApiClient(httpClient: MockClient((r) async {
      final last = r.url.pathSegments.last;
      return jsonResponse(switch (last) {
        'participant' => {
            'personId': guid,
            'id': 9,
            'passingState': 'FINISHED_TEST'
          },
        'result' => {
            'hasResult': true,
            'resultModel': {
              'participantId': resultId,
              'resultId': 42,
              'score': {'mark': 6, 'markScale': 10}
            }
          },
        'abc' => {
            'contestId': 'abc',
            'contestName': 'Тур',
            'participationInfo': {'participationCode': 'fixture-only'}
          },
        _ => <String, dynamic>{},
      });
    }));
    final mine = session.copyWith(personGuid: guid);
    final d = await api.fetchContestDetail(mine, 'abc');
    expect(d.result!.score!.mark, 6);
    expect(jsonEncode(d.toJson()), isNot(contains('fixture-only')));
    resultId = 10;
    final mismatch = await api.fetchContestDetail(mine, 'abc');
    expect(mismatch.result, isNull);
    expect(mismatch.resultUnavailable, true);
    resultId = null;
    expect((await api.fetchContestDetail(mine, 'abc')).result, isNull);
    final other = await api.fetchContestDetail(session, 'abc');
    expect(other.result, isNull);
    expect(other.entryCode, isEmpty);
    expect(other.participant, isNull);
  });
  testWidgets(
      'narrow profile wraps sync and lets the passage remain visible independently',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final c = AppController(storage: _MemoryStorage());
    await c.enterDemoMode();
    await tester.pumpWidget(MaterialApp(
        home: ListenableBuilder(
            listenable: c, builder: (context, _) => SettingsScreen(ctrl: c))));
    expect(find.textContaining('Данные обновлены:'), findsOneWidget);
    expect(find.textContaining('вышел в 15:12'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await c.updateSettings(c.settings.copyWith(showProfileSyncPill: false));
    await tester.pump();
    expect(find.textContaining('Данные обновлены:'), findsNothing);
    expect(find.textContaining('вышел в 15:12'), findsOneWidget);
  });
  testWidgets('each optional School tile opens native content in demo',
      (tester) async {
    final c = AppController(storage: _MemoryStorage());
    await c.enterDemoMode();
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: key, home: const Scaffold(body: Text('Дневник'))));
    for (final tile in SchoolTileId.values.where((t) => t.meshWebUrl != null)) {
      openNativeSection(tester.element(find.text('Дневник')), c, tile);
      await tester.pumpAndSettle();
      expect(find.byType(CdzBrowserPage), findsNothing);
      expect(find.byType(RefreshIndicator), findsOneWidget, reason: tile.name);
      expect(tester.takeException(), null, reason: tile.name);
      key.currentState!.pop();
      await tester.pumpAndSettle();
    }
  });
  testWidgets('web fallback can be turned off without hiding native content',
      (tester) async {
    final c = AppController(storage: _MemoryStorage());
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: NativeWebFallbackFooter(
                ctrl: c, url: 'https://school.mos.ru/contests'))));
    expect(find.byType(TextButton), findsOneWidget);
    await c.updateSettings(c.settings.copyWith(showWebFallbackLink: false));
    await tester.pump();
    expect(find.byType(TextButton), findsNothing);
  });
  testWidgets('portal works in demo, including native result deep links',
      (tester) async {
    final c = AppController(storage: _MemoryStorage());
    await c.enterDemoMode();
    await tester.pumpWidget(MaterialApp(home: ContestPortalScreen(ctrl: c)));
    await tester.pumpAndSettle();
    expect(find.text('Портал олимпиад МЭШ'), findsOneWidget);
    expect(find.text('Мои олимпиады и регистрации'), findsOneWidget);
    final item = c.olympiads.allMeshContests.first;
    openOlympiadUrl(tester.element(find.byType(ContestPortalScreen)), c,
        url: item.resultWebUrl, title: item.contestName);
    await tester.pumpAndSettle();
    expect(find.text('Результат олимпиады'), findsOneWidget);
    expect(find.byType(CdzBrowserPage), findsNothing);
  });
}

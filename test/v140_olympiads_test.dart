import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/custom_event.dart';
import 'package:meshup_app/core/models/olympiad_models.dart';
import 'package:meshup_app/core/services/demo_data.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('MESH constuweb contests & results parsing', () {
    test('parses POST /contests/overview payload and dictionaries', () {
      const overviewJson = {
        'hiddenTotal': 87,
        'page': {
          'content': [
            {
              'contestId': 'c-math-2026',
              'contestName':
                  'Всероссийская олимпиада школьников по математике',
              'startAt': '2026-10-15T08:00:00+03:00',
              'finishAt': '2026-10-16T21:00:00+03:00',
              'subjectIds': ['33623635'],
              'stageCode': 'School',
              'parallelIds': ['9'],
              'statusCode': 'PUBLISHED_FINAL_RESULTS',
              'recommendationExists': false,
            },
            {
              'contestId': 'c-tech-2026',
              'contestName': 'ВсОШ по технологии',
              'startAt': '2026-11-10T09:00:00+03:00',
              'finishAt': '2026-11-10T13:00:00+03:00',
              'subjectIds': ['33623587'],
              'stageCode': 'Municipal',
              'parallelIds': ['9', '10'],
              'statusCode': 'REVIEW_STARTED',
              'recommendationExists': true,
            },
          ],
          'page': {'number': 0, 'size': 20},
          'sort': {'fieldName': 'startAt', 'order': 'DESC'},
        },
      };

      final parsed = OlympiadContestItem.parseOverviewPayload(overviewJson);
      expect(parsed.total, 87);
      expect(parsed.items.length, 2);

      const dict = OlympiadDictionaries();
      final math = parsed.items[0];
      expect(math.primarySubject(dict), 'Математика');
      expect(math.stageLabel(dict), 'Школьный этап');
      expect(math.parallelsLabel(dict), '9 класс');
      expect(math.academicYear, '2026/2027');
      expect(math.statusLabel(), 'Итоги опубликованы');
      expect(
        math.aboutWebUrl,
        'https://school.mos.ru/contests/c-math-2026/about',
      );

      final tech = parsed.items[1];
      expect(tech.isPendingResults, isTrue);
      expect(tech.statusLabel(), 'Идёт проверка');
      expect(tech.parallelsLabel(dict), '9–10 кл.');
    });

    test('classifies ongoing, upcoming, and finished contest states accurately',
        () {
      final now = DateTime(2026, 11, 17, 12, 0);

      expect(
        OlympiadParsing.classifyState(
          startAt: '2026-11-16T08:00:00',
          finishAt: '2026-11-18T20:00:00',
          statusCode: 'STARTED',
          now: now,
        ),
        OlympiadLiveState.ongoing,
      );
      expect(
        OlympiadParsing.classifyState(
          startAt: '2026-11-22T10:00:00',
          finishAt: '2026-11-22T14:00:00',
          statusCode: 'PUBLISHED',
          now: now,
        ),
        OlympiadLiveState.upcoming,
      );
      expect(
        OlympiadParsing.classifyState(
          startAt: '2026-11-16T08:00:00',
          finishAt: '2026-11-19T20:00:00',
          statusCode: 'REWARDING',
          now: now,
        ),
        OlympiadLiveState.finished,
      );
      expect(
        OlympiadParsing.formatStatusLabel(
          'REWARDING',
          OlympiadLiveState.finished,
        ),
        'Подведение итогов',
      );
    });

    test('parses contest detail, participant, resultModel breakdown, and appeal',
        () {
      final detailJson = {
        'contestId': 'cnt_42',
        'contestName': 'ВсОШ по информатике',
        'statusCode': 'PUBLISHED_FINAL_RESULTS',
        'participationInfo': {
          'startAt': '2026-10-20T09:00:00Z',
          'finishAt': '2026-10-20T12:00:00Z',
          'parallelIds': ['9'],
          'teamContest': false,
          'address': 'Онлайн на school.mos.ru',
        },
        'commonInfo': {
          'subjectIds': ['33623623'],
          'stageCode': 'School',
          'levelCode': 'I',
          'coverage': 'FEDERAL',
        },
        'additionalInfo': {
          'contestDescription': jsonEncode({
            'blocks': [
              {
                'key': 'b1',
                'text': 'Подробные правила на сайте всош.цпм.рф.',
                'type': 'unstyled',
                'entityRanges': [
                  {'offset': 27, 'length': 11, 'key': 0},
                  {'offset': 0, 'length': 9, 'key': 1},
                ],
              },
              {
                'key': 'b2',
                'text': 'Длительность тура — 180 минут',
                'type': 'unordered-list-item',
                'entityRanges': <dynamic>[],
              },
            ],
            'entityMap': {
              '0': {
                'type': 'LINK',
                'mutability': 'MUTABLE',
                'data': {'url': 'https://всош.цпм.рф'},
              },
              '1': {
                'type': 'LINK',
                'mutability': 'MUTABLE',
                'data': {'url': 'javascript:alert(1)'},
              },
            },
          }),
          'testContests': [
            'https://school.mos.ru/contests/trial_1',
            'javascript:evil()',
          ],
        },
        'appealConfig': {
          'appealApplicationDeadlineDate': '2026-11-25T18:00:00Z',
          'appealConclusionDeadline': '3 рабочих дня',
        },
      };

      final participant = OlympiadParticipantInfo.fromJson(const {
        'id': 'p1',
        'registeredAt': '2026-10-20T09:01:00Z',
        'passingState': 'FINISHED_TEST',
        'participationStatus': {'code': 'IN_COMPETITION', 'name': 'В конкурсе'},
        'covered': true,
        'personalInfo': {'orgName': 'Школа № 1502'},
      });

      final result = OlympiadResultModel.fromApiPayload(
        const {
          'hasResult': true,
          'resultModel': {
            'resultId': 'res_99',
            'participantId': 'p1',
            'startedAt': '2026-10-20T09:05:00Z',
            'finishedAt': '2026-10-20T11:20:00Z',
            'success': true,
            'rank': 2,
            'finalResult': true,
            'detailsUrl':
                'https://school.mos.ru/api/contests/exec/v1/contests/cnt_42/result/res_99/url-details/link',
            'score': {
              'mark': 19.5,
              'markScale': 25,
              'totalCount': 10,
              'passedCount': 7,
              'partialPassedCount': 2,
              'wrongCount': 1,
            },
            'reward': 'AWARDEE',
            'participationStatus': {
              'code': 'IN_COMPETITION',
              'name': 'В конкурсе',
            },
            'portfolioInfo': {'sent': true},
          },
        },
        contestId: 'cnt_42',
      );

      final detail = OlympiadContestDetail.fromApiJson(
        detailJson,
        participant: participant,
        result: result,
      );

      expect(detail.participant!.didParticipate, isTrue);
      expect(detail.participant!.passingStateLabel, 'Работа сдана');
      expect(detail.result, isNotNull);
      expect(detail.result!.isAwardee, isTrue);
      expect(
        detail.result!.rewardLabel(const OlympiadDictionaries()),
        'Призёр',
      );
      expect(detail.result!.score!.scoreLabel, '19,5 из 25');
      expect(detail.result!.score!.passedCount, 7);
      expect(detail.result!.score!.partialPassedCount, 2);
      expect(detail.result!.score!.wrongCount, 1);
      expect(detail.result!.durationMinutes, 135);

      // Draft.js text + safe LINK extraction (javascript: stripped)
      final desc = detail.parsedDescription;
      expect(desc.plainText, contains('• Длительность тура — 180 минут'));
      expect(desc.links.length, 1);
      expect(desc.links.first.label, 'всош.цпм.рф');
      expect(detail.testContestUrls, ['https://school.mos.ru/contests/trial_1']);

      // Appeal deadline check
      expect(
        detail.appealConfig!
            .isAppealWindowOpen(now: DateTime.utc(2026, 11, 20)),
        isTrue,
      );
    });
  });

  group('Student portfolio olympiads & rewards join', () {
    test('parses multi-tour olympiadResult[] and separates diplomas vs participant',
        () {
      const eventsPayload = {
        'result': 'OK',
        'data': [
          {
            'id': 5001,
            'name': 'Всероссийская олимпиада школьников по экологии',
            'isDelete': false,
            'source': {'code': 'MESH_OLYMPIAD', 'value': 'МЭШ Олимпиады', 'id': 18},
            'typeCode': 8,
            'levelOlympiad': {'value': 'I уровень'},
            'stageEvent': {'value': 'Муниципальный этап'},
            'participatedFrom': '2026-10-12',
            'result': 61,
            'maxScore': 70,
            'contestId': 'eco_2026',
            'parallelsCode': 9,
            'subjects': [
              {'code': 'ECO', 'value': 'Экология', 'id': 1},
            ],
            'olympiadResult': [
              {
                'eventId': 5001,
                'contestScoreId': '1',
                'olympiadTypeCode': 1,
                'nameContest': 'Итоговый результат',
                'contestScore': 61,
                'maxContestScore': 70,
              },
              {
                'eventId': 5001,
                'contestScoreId': '2',
                'olympiadTypeCode': 2,
                'nameContest': 'Теоретический тур',
                'contestScore': 39,
                'maxContestScore': 45,
              },
              {
                'eventId': 5001,
                'contestScoreId': '3',
                'olympiadTypeCode': 3,
                'nameContest': 'Практический тур',
                'contestScore': 22,
                'maxContestScore': 25,
              },
            ],
          },
          {
            'id': 5002,
            'name': 'ВсОШ по химии',
            'isDelete': false,
            'source': {'id': 18, 'value': 'МЭШ Олимпиады'},
            'typeCode': 8,
            'participatedFrom': '2026-09-28',
            'result': 11,
            'maxScore': 30,
            'contestId': 'chem_2026',
            'subjects': [
              {'value': 'Химия'},
            ],
          },
          {
            'id': 5003,
            'name': 'Удалённая запись',
            'isDelete': true,
            'typeCode': 8,
          },
        ],
      };

      const rewardsPayload = {
        'result': 'OK',
        'data': [
          {
            'id': 901,
            'name': 'Призер',
            'isDelete': false,
            'date': '2026-10-25',
            'statusReward': 'Призер',
            'entityType': 'Event',
            'entityId': '5001',
            'entityIds': [5001],
          },
          {
            'id': 902,
            'name': 'Участник',
            'isDelete': false,
            'date': '2026-10-05',
            'statusReward': 'Участник',
            'entityType': 'Event',
            'entityId': '5002',
          },
        ],
      };

      final events =
          PortfolioOlympiadEvent.parsePortfolioResponse(eventsPayload);
      final rewards =
          PortfolioOlympiadReward.parsePortfolioResponse(rewardsPayload);

      expect(events.length, 2);
      expect(events.first.scoreLabel, '61 из 70');
      expect(events.first.tourBreakdown.length, 2);
      expect(events.first.tourBreakdown[0].shortTourLabel, 'Теория');
      expect(events.first.tourBreakdown[1].shortTourLabel, 'Практика');

      final snap = OlympiadsSnapshot(
        catalogContests: const [
          OlympiadContestItem(
            contestId: 'eco_2026',
            contestName: 'Всероссийская олимпиада школьников по экологии',
            startAt: '2026-10-12T09:00:00Z',
            statusCode: 'PUBLISHED_FINAL_RESULTS',
          ),
        ],
        portfolioEvents: events,
        portfolioRewards: rewards,
      );

      // Deduplicated by contestId: 2 results, not 3
      final unified = snap.buildUnifiedResults(now: DateTime(2026, 11, 17));
      expect(unified.length, 2);
      expect(unified.first.rewardBadge, 'Призёр');
      expect(unified.first.isHighAward, isTrue);

      // Joined rewards: 1 diploma + 1 participant
      expect(snap.linkedRewards.length, 2);
      expect(snap.diplomaCount, 1);
      expect(
        snap.linkedRewards.first.olympiadTitle,
        'Всероссийская олимпиада школьников по экологии',
      );
    });
  });

  group('TrackedOlympiad storage, URL safety & notifications', () {
    test('rejects dangerous URL schemes and persists safely', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SettingsService();

      expect(OlympiadParsing.sanitizeHttpUrl('javascript:alert(1)'), isEmpty);
      expect(
        OlympiadParsing.sanitizeHttpUrl('data:text/html,<script>'),
        isEmpty,
      );
      expect(OlympiadParsing.sanitizeHttpUrl('file:///etc/passwd'), isEmpty);
      expect(
        OlympiadParsing.sanitizeHttpUrl(
          'olymp-online.mipt.ru',
          allowBareDomain: true,
        ),
        'https://olymp-online.mipt.ru',
      );
      expect(
        OlympiadParsing.sanitizeHttpUrl('https://мош.цпм.рф/schedule'),
        'https://xn--l1ae4a.xn--l1afu.xn--p1ai/schedule',
      );
      expect(
        OlympiadParsing.sanitizeHttpUrl('https://всош.цпм.рф'),
        'https://xn--b1ayi3a.xn--l1afu.xn--p1ai',
      );

      final sample = TrackedOlympiad.fromJson(const {
        'id': 'trk_1',
        'title': 'Олимпиада «Физтех»',
        'subject': 'Физика',
        'stage': 'Отборочный этап',
        'dateIso': '2026-11-25',
        'startTime': '10:00',
        'registrationDeadlineIso': '2026-11-21',
        'url': 'javascript:bad()',
        'reminderEnabled': true,
        'reminderMinutesBefore': 1440,
      });
      expect(sample.url, isEmpty);

      final valid = sample.copyWith(url: 'https://olymp-online.mipt.ru');
      await storage.saveTrackedOlympiads([valid]);
      final loaded = await storage.loadTrackedOlympiads();
      expect(loaded.length, 1);
      expect(loaded.first.safeUrl, 'https://olymp-online.mipt.ru');
      expect(loaded.first.registrationDeadlineIso, '2026-11-21');

      // Schedules both registration-eve and 1-day-before tour alarms with collision-free IDs
      final now = DateTime(2026, 11, 17, 12, 0);
      final olyAlarms =
          TrackedOlympiad.buildUpcomingReminders(loaded, now: now);
      expect(olyAlarms.length, 2);

      final evAlarms = CustomEvent.buildUpcomingReminders(
        const [
          CustomEvent(
            id: 'trk_1',
            title: 'Репетитор',
            startTime: '10:00',
            dateIso: '2026-11-25',
            reminderMinutesBefore: 60,
          ),
        ],
        now: now,
      );
      expect(evAlarms.length, 1);
      expect(
        olyAlarms.map((a) => a.id).contains(evAlarms.first.id),
        isFalse,
      );
    });

    test('persists OlympiadsSnapshot in offline diary cache', () async {
      SharedPreferences.setMockInitialValues({});
      TestWidgetsFlutterBinding.ensureInitialized();
      String? vault;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('ru.meshup/native');
      messenger.setMockMethodCallHandler(channel,(c) async {
        if (c.method == 'saveDiaryCache') {vault=c.arguments['payload'] as String;return true;}
        if(c.method == 'loadDiaryCache') return vault;
        return null;
      });
      addTearDown(()=>messenger.setMockMethodCallHandler(channel,null));
      final storage = SettingsService();
      final demoSnap = DemoData.olympiadsSnapshot(DateTime(2026, 11, 17));

      final bytes = await storage.saveCache(
        CachedDiarySnapshot(
          olympiads: demoSnap,
          updatedAtMs: 1700000000000,
        ),
      );
      expect(bytes, greaterThan(0));

      final restored = await storage.loadCache();
      expect(restored.hasData, isTrue);
      expect(restored.olympiads.portfolioEvents.length, 4);
      expect(restored.olympiads.diplomaCount, 3);
      expect(
        restored.olympiads
            .ongoingContests(now: DateTime(2026, 11, 17, 12))
            .length,
        1,
      );
    });
  });

  group('MeshApiClient constuweb & portfolio security and fallback', () {
    const testSession = AuthSession(
      token: 'test_bearer_token_1234567890',
      role: 'student',
      personGuid: '11111111-2222-3333-4444-555555555555',
    );

    test('sends constuweb Bearer without Auth-Token and negotiates POST body',
        () async {
      var overviewCalls = 0;
      final mock = MockClient((req) async {
        expect(req.url.host, 'school.mos.ru');
        expect(req.headers['Authorization'], 'Bearer ${testSession.token}');
        expect(req.headers.containsKey('Auth-Token'), isFalse);
        expect(req.headers['X-Mes-Subsystem'], 'constuweb');

        if (req.url.path.endsWith('/contests/overview')) {
          overviewCalls++;
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          // Require second shape (`filter` present) to verify fallback & caching.
          if (!body.containsKey('filter')) {
            return http.Response('{"error":"missing filter"}', 400);
          }
          return http.Response(
            jsonEncode({
              'hiddenTotal': 1,
              'page': {
                'content': [
                  {
                    'contestId': 'abc_1',
                    'contestName': 'ВсОШ по физике',
                    'startAt': '2026-11-20T10:00:00Z',
                    'finishAt': '2026-11-20T13:00:00Z',
                    'statusCode': 'PUBLISHED',
                  },
                ],
              },
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }

        if (req.url.path.endsWith('/url-details/link')) {
          return http.Response(
            jsonEncode({'url': 'https://school.mos.ru/contests/abc_1/review'}),
            200,
          );
        }

        return http.Response('[]', 200);
      });

      final api = MeshApiClient(httpClient: mock);
      final first = await api.fetchContestsOverview(testSession);
      expect(first.ok, isTrue);
      expect(first.items.length, 1);
      expect(overviewCalls, 2);

      // Second call uses cached shape immediately (1 request instead of 2)
      final second = await api.fetchContestsOverview(testSession);
      expect(second.ok, isTrue);
      expect(overviewCalls, 3);

      final detailsLink = await api.resolveContestResultDetailsUrl(
        testSession,
        contestId: 'abc_1',
        resultId: 'r_1',
      );
      expect(detailsLink, 'https://school.mos.ru/contests/abc_1/review');
    });

    test('blocks invalid UUID/contestId and isolates 403 errors gracefully',
        () async {
      final mock = MockClient((req) async {
        if (req.headers['X-Mes-Subsystem'] == 'constuweb') {
          return http.Response('Forbidden', 403);
        }
        return http.Response(jsonEncode({'result': 'OK', 'data': []}), 200);
      });

      final api = MeshApiClient(httpClient: mock);
      expect(MeshApiClient.isValidPersonUuid('../etc/passwd'), isFalse);
      expect(
        MeshApiClient.isValidPersonUuid('11111111-2222-3333-4444-555555555555'),
        isTrue,
      );

      await expectLater(
        api.fetchContestDetail(testSession, '../admin'),
        throwsA(isA<MeshApiException>()),
      );

      final snap = await api.fetchOlympiadsSnapshot(
        testSession,
        personGuid: testSession.personGuid,
      );
      expect(snap.contestsAvailable, isFalse);
      expect(snap.portfolioAvailable, isTrue);
    });
  });
}

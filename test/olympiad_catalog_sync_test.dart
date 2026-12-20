import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/olympiad_models.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';

void main() {
  const session =
      AuthSession(token: 'test_token', role: 'student', personGuid: 'test');
  for (final repeat in [true, false]) {
    test(
        'catalog discovers personal contests and bounds paging (repeat=$repeat)',
        () async {
      final requests = <int>[];
      final api = MeshApiClient(httpClient: MockClient((req) async {
        if (!req.url.path.endsWith('/contests/overview')) {
          return http.Response('[]', 200);
        }
        final page = jsonDecode(req.body)['page']['number'] as int;
        requests.add(page);
        final id = repeat && page > 1 ? 1 : page;
        return http.Response(
            jsonEncode({
              'hiddenTotal': 99,
              'page': {
                'content': [
                  {
                    'contestId': 'c$id',
                    'contestName': 'Contest $id',
                    'isMyContest': id == 1,
                    'startAt': '2099-12-01',
                  }
                ]
              }
            }),
            200);
      }));
      final snapshot =
          await api.fetchOlympiadsSnapshot(session, personGuid: 'test');
      expect(requests, repeat ? [0, 1, 2] : [0, 1, 2, 3]);
      expect(snapshot.myContests.single.contestId, 'c1');
      expect(snapshot.catalogContests.length, repeat ? 2 : 4);
      expect(OlympiadsSnapshot.fromJson(snapshot.toJson()).catalogPage,
          repeat ? 1 : 3);
    });
  }
  test('sync reads visible personal results from the portal automatically',
      () async {
    const guid = 'a7ea16b3-2b9e-4e31-a616-d690dfe7df01';
    const student =
        AuthSession(token: 'test_token', role: 'student', personGuid: guid);
    final personalPages = <int>[];
    final resultIds = <String>{};
    final api = MeshApiClient(httpClient: MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/contests/overview')) {
        final body = jsonDecode(req.body) as Map;
        final personal = body['showParticipantContests'] == true;
        if (personal) {
          expect(body['parallelIds'], isEmpty);
          expect(body['includeCompleted'], true);
          expect(body['years'], everyElement(isA<int>()));
          personalPages.add(body['page']['number'] as int);
        }
        return http.Response(jsonEncode({
          'hiddenTotal': personal ? 4 : 0,
          'page': {
            'content': [
              if (personal)
                for (final (id, name) in const [
                  ('math', 'Муниципальный этап · Математика'),
                  ('tech-practice', 'Муниципальный этап · ТТиТТ практика'),
                  ('tech-theory', 'Муниципальный этап · ТТиТТ теория'),
                  ('registration', 'Только регистрация'),
                ])
                  {
                    'contestId': id,
                    'contestName': name,
                    'startAt': '2026-01-01',
                    'finishAt': '2026-01-02',
                    'statusCode': 'PUBLISHED_FINAL_RESULTS',
                  },
            ]
          }
        }), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }
      final match = RegExp(r'/contests/([^/]+)(/participant|/result)?$')
          .firstMatch(path);
      if (match == null) return http.Response('[]', 200);
      final id = match[1]!;
      switch (match[2]) {
        case '/participant':
          return http.Response(jsonEncode({
            'id': 42,
            'personId': guid,
            'passingState': id == 'registration' ? 'REGISTERED' : 'FINISHED_TEST',
          }), 200);
        case '/result':
          resultIds.add(id);
          return http.Response(jsonEncode({
            'hasResult': id != 'registration',
            if (id != 'registration')
              'resultModel': {
                'resultId': 7,
                'participantId': 42,
                'finalResult': true,
                'score': {'mark': id == 'math' ? 0 : 20, 'markScale': 30},
              }
          }), 200);
        default:
          return http.Response('{}', 200);
      }
    }));

    final snapshot = await api.fetchOlympiadsSnapshot(student, personGuid: guid);
    final results = snapshot.buildUnifiedResults();
    expect(personalPages, [0]);
    expect(resultIds, {'math', 'tech-practice', 'tech-theory', 'registration'});
    expect({for (final row in results) row.contestId: row.score},
        {'math': 0, 'tech-practice': 20, 'tech-theory': 20});
  });

  test('old cached catalog resumes after previously loaded pages', () {
    final old = {
      'catalogContests': List.generate(
          20, (i) => {'contestId': 'c$i', 'contestName': 'Contest $i'})
    };
    expect(OlympiadsSnapshot.fromJson(old).catalogPage, 1);
  });
}

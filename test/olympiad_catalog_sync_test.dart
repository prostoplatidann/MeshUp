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
  test('old cached catalog resumes after previously loaded pages', () {
    final old = {
      'catalogContests': List.generate(
          20, (i) => {'contestId': 'c$i', 'contestName': 'Contest $i'})
    };
    expect(OlympiadsSnapshot.fromJson(old).catalogPage, 1);
  });
}

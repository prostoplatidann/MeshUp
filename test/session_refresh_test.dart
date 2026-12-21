import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';

/// Builds a syntactically valid (unsigned) JWT with a future `exp`.
String jwt({int expiresInHours = 48, String marker = 'new'}) {
  String seg(Object v) =>
      base64Url.encode(utf8.encode(jsonEncode(v))).replaceAll('=', '');
  final exp = DateTime.now()
          .add(Duration(hours: expiresInHours))
          .millisecondsSinceEpoch ~/
      1000;
  return '${seg({'alg': 'none', 'typ': 'JWT'})}.${seg({'exp': exp, 'marker': marker})}.sig';
}

const session = AuthSession(
  token: 'old-token-value-that-is-long-enough-for-a-bearer',
  cookieHeader: 'aupd_current_role=2:1; aupd_token=old-token; other=keep',
  roleId: '1',
  profileId: 3,
);

void main() {
  test('renews aupd_token from a plain-text answer and rewrites the cookie', () async {
    final fresh = jwt(marker: 'fresh');
    late http.Request seen;
    final api = MeshApiClient(
      httpClient: MockClient((request) async {
        seen = request;
        return http.Response(fresh, 200);
      }),
    );

    final renewed = await api.refreshSessionToken(session);

    expect(renewed, isNotNull);
    expect(renewed!.token, fresh);
    expect(renewed.cookieHeader, contains('aupd_token=$fresh'));
    expect(renewed.cookieHeader, contains('other=keep'));
    expect(renewed.cookieHeader, contains('aupd_current_role=2:1'));
    expect(renewed.savedAtMs, greaterThan(session.savedAtMs));
    expect(renewed.roleId, session.roleId);
    expect(renewed.profileId, session.profileId);

    // Same endpoint and credentials the official web client uses.
    expect(seen.method, 'GET');
    expect(seen.url.host, 'school.mos.ru');
    expect(seen.url.path, '/v2/token/refresh');
    expect(seen.url.queryParameters['subsystem'], 'familyweb');
    expect(seen.url.queryParameters['roleId'], '1');
    expect(seen.headers['Authorization'], 'Bearer ${session.token}');
    expect(seen.headers['Cookie'], session.cookieHeader);
  });

  test('accepts a JSON envelope as well', () async {
    final fresh = jwt(marker: 'json');
    final api = MeshApiClient(
      httpClient: MockClient(
        (_) async => http.Response(jsonEncode({'token': fresh}), 200),
      ),
    );
    final renewed = await api.refreshSessionToken(session);
    expect(renewed?.token, fresh);
  });

  test('keeps the old session when MESH refuses or answers garbage', () async {
    for (final response in [
      http.Response('', 401),
      http.Response('forbidden', 403),
      http.Response('<html>login</html>', 200),
      http.Response(jsonEncode({'detail': 'nope'}), 200),
    ]) {
      final api = MeshApiClient(
        httpClient: MockClient((_) async => response),
      );
      expect(await api.refreshSessionToken(session), isNull,
          reason: 'status ${response.statusCode} body ${response.body}');
    }
  });

  test('does not replace a token with an expired or shorter-lived answer', () async {
    final current = session.copyWith(token: jwt(expiresInHours: 8));
    for (final hours in [-1, 4]) {
      final api = MeshApiClient(httpClient: MockClient(
        (_) async => http.Response(jwt(expiresInHours: hours), 200),
      ));
      expect(await api.refreshSessionToken(current), isNull);
    }
  });

  test('never renews for demo or empty sessions', () async {
    var calls = 0;
    final api = MeshApiClient(httpClient: MockClient((_) async {
      calls++;
      return http.Response(jwt(), 200);
    }));
    expect(await api.refreshSessionToken(const AuthSession(token: '')), isNull);
    expect(
      await api.refreshSessionToken(const AuthSession(token: 't', isDemo: true)),
      isNull,
    );
    expect(calls, 0);
  });

  test('a renewed token is a usable session for later requests', () async {
    final fresh = jwt(marker: 'usable');
    final api = MeshApiClient(httpClient: MockClient((request) async {
      if (request.url.path == '/v2/token/refresh') {
        return http.Response(fresh, 200);
      }
      // Any other call must carry the renewed credential.
      expect(request.headers['Authorization'], 'Bearer $fresh');
      return http.Response(jsonEncode({'id': 1, 'children': []}), 200);
    }));

    final renewed = await api.refreshSessionToken(session);
    expect(renewed, isNotNull);
    expect(await api.verifySessionAlive(renewed!), isTrue);
  });
}

import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/core/services/settings_service.dart';

class _FileClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest) reply;
  bool closed = false;
  _FileClient(this.reply);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) => reply(r);
  @override
  void close() {
    closed = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MeshApiClient api;
  setUp(() => api = MeshApiClient());
  const session =
      AuthSession(token: 'fixture', cookieHeader: 'example=fixture');
  test('cookie parser never merges an unrelated jar into a diary session', () {
    const raw = 'aupd_token=fixture_only_for_unit_tests';
    expect(
        AuthSession.parseFromCookies({'https://login.mos.ru/': raw}), isNull);
    final session = AuthSession.parseFromCookies({
      'https://school.mos.ru/': raw,
      'https://uchebnik.mos.ru/': 'other=value',
      'https://outside.example/school.mos.ru': 'another=cookie'
    });
    expect(session!.cookieHeader, raw);
  });
  test(
      'attachment origin, not domain suffix, owns credentials, also after redirects',
      () async {
    final urls = [
      '/file',
      'https://cdn.mos.ru/a',
      'https://school.mos.ru/return'
    ];
    int i = 0;
    final client = _FileClient((r) async {
      expect(r.followRedirects, false);
      for (final k in ['Authorization', 'Auth-Token', 'Cookie'])
        expect(r.headers.containsKey(k), i == 0);
      i++;
      return i == 3
          ? http.StreamedResponse(Stream.value([1]), 200)
          : http.StreamedResponse(const Stream.empty(), 302,
              headers: {'location': urls[i]});
    });
    expect(
        await api.downloadFileBytes(session, urls.first,
            createClient: () => client),
        [1]);
    expect(client.closed, true);
    for (final u in [
      'http://school.mos.ru',
      'https://user@school.mos.ru',
      'https://school.mos.ru:8443'
    ]) {
      await expectLater(
          api.downloadFileBytes(session, u,
              createClient: () =>
                  _FileClient((_) => throw StateError('no request permitted'))),
          throwsA(isA<MeshApiException>()));
    }
  });
  test('declared and streamed size and end-to-end deadline close the client',
      () async {
    for (final length in [null, 100]) {
      final client = _FileClient((_) async => http.StreamedResponse(
          Stream.fromIterable([
            [1],
            [2, 3]
          ]),
          200,
          contentLength: length));
      await expectLater(
          api.downloadFileBytes(session, '/file',
              limit: 2, createClient: () => client),
          throwsA(isA<MeshApiException>()));
      expect(client.closed, true);
    }
    final body = StreamController<List<int>>();
    final client =
        _FileClient((_) async => http.StreamedResponse(body.stream, 200));
    await expectLater(
        api.downloadFileBytes(session, '/file',
            createClient: () => client,
            deadline: const Duration(milliseconds: 10)),
        throwsA(isA<TimeoutException>()));
    expect(client.closed, true);
    await body.close();
  });
  test('erase both plaintext snapshots, no plaintext fallback on vault failure',
      () async {
    SharedPreferences.setMockInitialValues(
        {'meshup.cache.v1': '{}', 'meshup.cache.v2': '{}'});
    final storage = SettingsService();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('ru.meshup/native');
    String? vault;
    bool fail = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'saveDiaryCache':
          if (fail) return false;
          vault = call.arguments['payload'] as String;
          return true;
        case 'loadDiaryCache':
          return vault;
        case 'clearDiaryCache':
          vault = null;
          return true;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final saved = storage.saveCache(const CachedDiarySnapshot());
    final cleared = storage.clearCache();
    expect(await saved, greaterThan(0));
    await cleared;
    expect(vault, isNull);
    fail = true;
    expect(await storage.saveCache(const CachedDiarySnapshot()), 0);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });
}

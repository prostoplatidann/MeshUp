import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/services/watch_release.dart';

void main() {
  final bytes = List.filled(200, 1);
  final digest = sha256.convert(bytes).toString();
  String catalog(
          {String model = WatchRelease.model,
          String hash = '',
          String package = WatchRelease.package}) =>
      jsonEncode({
        'schema': 1,
        'channel': 'beta',
        'devices': {
          model: {
            'version': '0.6.0',
            'code': 8,
            'package': package,
            'size': bytes.length,
            'sha256': hash.isEmpty ? digest : hash
          }
        }
      });
  test('Download only the selected Band 10 build and report progress',
      () async {
    final urls = <Uri>[];
    final client = MockClient((req) async {
      urls.add(req.url);
      if (req.url.path.endsWith('catalog.json'))
        return http.Response(catalog(), 200);
      return http.Response.bytes(bytes, 200);
    });
    final release = await WatchRelease.latest(client, true);
    final progress = <double>[];
    expect(await release!.download(client, progress.add), bytes);
    expect(progress.last, 1);
    expect(urls.last.toString(),
        'https://raw.githubusercontent.com/prostoplatidann/MeshUp/rpk-beta/xiaomi-smart-band-10/$digest.rpk');
    expect(WatchRelease.parse(catalog(model: 'other'), true), isNull);
    expect(
        WatchRelease.parse(
            '{"schema":1,"channel":"stable","devices":{}}', false),
        isNull);
  });
  test(
      'Reject mismatched channels, invalid identities, redirects and corrupt downloads',
      () async {
    expect(() => WatchRelease.parse(catalog(), false), throwsFormatException);
    expect(() => WatchRelease.parse(catalog(hash: '../wrong'), true),
        throwsFormatException);
    expect(() => WatchRelease.parse(catalog(package: 'other'), true),
        throwsFormatException);
    final item = WatchRelease.parse(catalog(), true)!;
    for (final n in [199, 200, 201]) {
      final client =
          MockClient((_) async => http.Response.bytes(List.filled(n, 2), 200));
      await expectLater(item.download(client, (_) {}), throwsFormatException);
    }
    await expectLater(
        item.download(MockClient((_) async => http.Response('', 302)), (_) {}),
        throwsA(isA<http.ClientException>()));
  });
}

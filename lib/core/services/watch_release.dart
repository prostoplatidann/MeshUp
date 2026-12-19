import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

class WatchRelease {
  static const model = 'xiaomi-smart-band-10';
  static const package = 'ru.meshup.meshup_app';
  final String version;
  final int code;
  final String hash;
  final int size;
  final bool beta;
  const WatchRelease(this.version, this.code, this.hash, this.size, this.beta);

  static Uri uri(bool beta, String path) => Uri.https(
      'raw.githubusercontent.com',
      '/prostoplatidann/MeshUp/rpk-${beta ? "beta" : "stable"}/$path');

  static WatchRelease? parse(String body, bool beta) {
    final catalog = jsonDecode(body);
    if (catalog is! Map ||
        catalog['schema'] != 1 ||
        catalog['devices'] is! Map ||
        catalog['channel'] != (beta ? 'beta' : 'stable')) {
      throw const FormatException();
    }
    final row = catalog['devices'][model];
    if (row == null) return null;
    if (row is! Map ||
        row['package'] != package ||
        row['version'] is! String ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(row['version']) ||
        row['code'] is! int ||
        row['code'] < 1 ||
        row['sha256'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(row['sha256']) ||
        row['size'] is! int ||
        row['size'] < 100 ||
        row['size'] > 4194304) {
      throw const FormatException();
    }
    return WatchRelease(
        row['version'], row['code'], row['sha256'], row['size'], beta);
  }

  static Future<Uint8List> _read(http.Client client, Uri url, int limit,
      [void Function(double)? progress]) async {
    final req = http.Request('GET', url)..followRedirects = false;
    final res = await client.send(req).timeout(const Duration(seconds: 15));
    if ((res.contentLength ?? 0) > limit) throw const FormatException();
    if (res.statusCode != 200) {
      throw http.ClientException('HTTP ${res.statusCode}', url);
    }
    final data = BytesBuilder(copy: false);
    await for (final bytes in res.stream.timeout(const Duration(seconds: 15))) {
      if (data.length + bytes.length > limit) throw const FormatException();
      data.add(bytes);
      progress?.call(data.length / limit);
    }
    return data.takeBytes();
  }

  static Future<WatchRelease?> latest(http.Client client, bool beta) async =>
      parse(utf8.decode(await _read(client, uri(beta, 'catalog.json'), 65536)),
          beta);

  Future<Uint8List> download(
      http.Client client, void Function(double) progress) async {
    final bytes =
        await _read(client, uri(beta, '$model/$hash.rpk'), size, progress);
    if (bytes.length != size || sha256.convert(bytes).toString() != hash) {
      throw const FormatException();
    }
    return bytes;
  }
}

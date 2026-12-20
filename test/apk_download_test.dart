import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/services/apk_download.dart';

void main() {
  late Directory cache;
  late File target;

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('meshup-update-');
    target = File('${cache.path}/update.apk');
  });

  tearDown(() => cache.delete(recursive: true));

  Future<void> download(FutureOr<HttpClientResponse> Function(int) serve) {
    return downloadApk(
      target,
      request: (offset) async => serve(offset),
      onProgress: (received, total) {},
    );
  }

  test('reuses the bytes saved before a connection error', () async {
    await expectLater(
      download((offset) {
        expect(offset, 0);
        return _Response(
          statusCode: HttpStatus.ok,
          contentLength: 4,
          body: Stream<List<int>>.multi((controller) {
            controller.add([1, 2]);
            controller.addError(const SocketException('Disconnected'));
            controller.close();
          }),
        );
      }),
      throwsA(isA<SocketException>()),
    );
    expect(await target.exists(), isFalse);

    await download((offset) {
      expect(offset, 2);
      return _Response(
        statusCode: HttpStatus.partialContent,
        contentLength: 2,
        contentRange: 'bytes 2-3/4',
        body: Stream.value([3, 4]),
      );
    });
    expect(await target.readAsBytes(), [1, 2, 3, 4]);
    expect(await File('${target.path}.part').exists(), isFalse);
  });

  test('replaces the saved prefix when the server sends the full APK',
      () async {
    await File('${target.path}.part').writeAsBytes([9, 9]);
    await download((offset) {
      expect(offset, 2);
      return _Response.full();
    });
    expect(await target.readAsBytes(), [1, 2, 3, 4]);
  });

  test('retries without Range when the saved prefix is too long', () async {
    await File('${target.path}.part').writeAsBytes([9, 9, 9, 9, 9]);
    final offsets = <int>[];
    await download((offset) {
      offsets.add(offset);
      return offset == 0
          ? _Response.full()
          : _Response(
              statusCode: HttpStatus.requestedRangeNotSatisfiable,
              contentLength: 0,
              body: const Stream.empty(),
            );
    });
    expect(offsets, [5, 0]);
    expect(await target.readAsBytes(), [1, 2, 3, 4]);
  });

  test('rejects a response with the wrong start offset', () async {
    final partial = await File('${target.path}.part').writeAsBytes([1, 2]);
    await expectLater(
      download((offset) => _Response(
            statusCode: HttpStatus.partialContent,
            contentLength: 3,
            contentRange: 'bytes 1-3/4',
            body: Stream.value([2, 3, 4]),
          )),
      throwsFormatException,
    );
    expect(await target.exists(), isFalse);
    expect(await partial.exists(), isFalse);
  });
}

class _Response extends StreamView<List<int>> implements HttpClientResponse {
  _Response({
    required this.statusCode,
    required this.contentLength,
    required Stream<List<int>> body,
    String? contentRange,
  })  : headers = _Headers(contentRange),
        super(body);

  _Response.full()
      : this(
          statusCode: HttpStatus.ok,
          contentLength: 4,
          body: Stream.value([1, 2, 3, 4]),
        );

  @override
  final int statusCode;

  @override
  final int contentLength;

  @override
  final HttpHeaders headers;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Headers implements HttpHeaders {
  _Headers(this.contentRange);

  final String? contentRange;

  @override
  String? value(String name) =>
      name == HttpHeaders.contentRangeHeader ? contentRange : null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

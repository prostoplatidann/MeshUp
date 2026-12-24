import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/features/book_catalog/online_source.dart';

class FakeHeaders implements HttpHeaders {
  FakeHeaders({this.contentType});
  @override
  ContentType? contentType;
  final recorded = <String, String>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    recorded[name] = value.toString();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  FakeResponse(this.payload,
      {this.statusCode = 200, String type = 'application/json', int? declared})
      : headers = FakeHeaders(contentType: ContentType.parse(type)),
        contentLength = declared ?? payload.length;
  final List<int> payload;
  @override
  final FakeHeaders headers;
  @override
  final int contentLength;
  @override
  final int statusCode;
  @override
  List<RedirectInfo> get redirects => [];
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(payload).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeRequest implements HttpClientRequest {
  FakeRequest(this.response);
  final FakeResponse response;
  @override
  final FakeHeaders headers = FakeHeaders();
  @override
  bool followRedirects = true;
  @override
  Future<HttpClientResponse> close() async => response;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeClient implements HttpClient {
  FakeClient(FakeResponse response) : request = FakeRequest(response);
  final FakeRequest request;
  Uri? uri;
  bool closed = false;
  @override
  Duration? connectionTimeout;
  @override
  bool autoUncompress = true;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    uri = url;
    return request;
  }

  @override
  void close({bool force = false}) {
    closed = force;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test(
      'production GET builder uses only pinned HTTPS public host, identity JSON, no credentials or redirects',
      () async {
    final client = FakeClient(FakeResponse(utf8
        .encode('{"query":{"search":[{"ns":0,"pageid":17,"title":"Test"}]}}')));
    final result = await WikisourceClient(clientFactory: () => client)
        .search('Чехов & Пушкин');
    expect(result.hits.single.title, 'Test');
    expect(client.uri!.scheme, 'https');
    expect(client.uri!.host, WikisourceClient.host);
    expect(client.uri!.path, '/w/api.php');
    expect(client.uri!.queryParameters['srsearch'], 'Чехов & Пушкин');
    expect(client.uri!.queryParameters['srnamespace'], '0');
    expect(client.request.followRedirects, isFalse);
    expect(client.autoUncompress, isTrue);
    expect(client.closed, isTrue);
    expect(client.request.headers.recorded.keys.toSet(),
        {'accept', 'accept-encoding', 'user-agent'});
  });
  test('redirects HTTP errors, unexpected MIME and response caps fail closed',
      () async {
    for (final response in [
      FakeResponse([], statusCode: 302),
      FakeResponse([], statusCode: 429),
      FakeResponse([], type: 'text/html'),
      FakeResponse([], declared: 300000),
      FakeResponse(List.filled(300000, 65), declared: -1)
    ]) {
      final c = FakeClient(response);
      await expectLater(
          WikisourceClient(clientFactory: () => c).search('Чехов'),
          throwsA(isA<WikiFailure>()));
      expect(c.closed, isTrue);
    }
  });
  test(
      'canonical download uses immutable future tag only and validates response size',
      () async {
    final c = FakeClient(FakeResponse([1, 2, 3], type: 'text/plain'));
    final bytes = await WikisourceClient(clientFactory: () => c)
        .canonicalText(editionId: 'swan-5773581', expectedSize: 3);
    expect(bytes, [1, 2, 3]);
    expect(c.uri.toString(),
        'https://raw.githubusercontent.com/prostoplatidann/MeshUp/refs/tags/v1.11.1-beta.6/book_library/v1/swan-5773581.txt');
    expect(c.request.followRedirects, isFalse);
    final short = FakeClient(FakeResponse([1], type: 'text/plain'));
    await expectLater(
        WikisourceClient(clientFactory: () => short)
            .canonicalText(editionId: 'swan-5773581', expectedSize: 3),
        throwsA(isA<WikiFailure>()));
  });
}

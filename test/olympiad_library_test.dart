import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:meshup_app/features/olympiad_library/library_controller.dart';
import 'package:meshup_app/features/olympiad_library/library_models.dart';
import 'package:meshup_app/features/olympiad_library/public_source_client.dart';
import 'package:meshup_app/features/olympiad_library/publication_parser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'directory counts distinct competitions, preserves shared/multiple organizer sites',
      () async {
    final doc = jsonDecode(
        await rootBundle.loadString('assets/olympiads/organizers.json')) as Map;
    final all = (doc['entries'] as List).map(Organizer.parse).nonNulls.toList();
    expect(doc['registry'], 'https://rsr-olymp.ru/');
    expect(all.length, 65);
    final ids = {for (final s in all) s.id: s};
    expect(ids['rsosh-2026-3']!.profileLevels['инфохимия'], 'III');
    expect(ids['kenguru']!.profileLevels, isEmpty);
    expect(ids.keys.where((s) => s.startsWith('rsosh-2026-')).length, 60);
    expect(
        ids['rsosh-2026-21']!.sites.single, ids['rsosh-2026-22']!.sites.single);
    expect(ids['rsosh-2026-55']!.sites.length, 3);
    expect(ids['rsosh-2026-35']!.references.any(PublicSourceClient.canDownload),
        true);
  });
  test(
      'organizer HTML: identify articles and archives, discard navigation and unsafe links',
      () {
    final u = Uri.parse('https://olymp.msu.ru/');
    const page =
        '''<a href="/news">Новости</a><h2><a href="/rus/page/main/29/news/c188c505-0990-4f74-8166-6d99de739c2f">Опубликован график проведения отборочного этапа</a></h2><a href="/rus/page/main/29/news/c188c505-0990-4f74-8166-6d99de739c2f">Читать дальше</a><a href="/file/static/mainpage/29/Lomonosov_Olympiade_2025.pdf">Пособие 2025 г.</a><a href="https://elsewhere.org/news/abc">Посторонняя новость</a><a href="javascript:void(0)">X</a>''';
    final entries = PublicationParser.parse(page, u, PageKind.discover).entries;
    expect(entries.map((e) => e.kind),
        [PublicationKind.news, PublicationKind.material]);
    expect(entries.first.title, startsWith('Опубликован'));
    expect(entries.last.url.host, 'olymp.msu.ru');
    for (final url in [
      'file:///x',
      'https://u:p@site.ru/doc',
      'https://127.0.0.1/',
      'https://a.local/',
      'https://site.ru/?access_token=secret'
    ]) {
      expect(publicLink(url), isNull);
    }
  });
  test(
      'public client follows RSS/Atom without any account headers; reads actual linked file bytes',
      () async {
    final requests = <Uri>[];
    final client = PublicSourceClient(
        createClient: () => MockClient((r) async {
              requests.add(r.url);
              expect(r.method, 'GET');
              expect(
                  r.headers.keys.map((k) => k.toLowerCase()),
                  isNot(contains(anyOf(
                      'authorization', 'cookie', 'x-mes-role', 'auth-token'))));
              return switch (r.url.path) {
                '/' => http.Response(
                    '<link rel="alternate" type="application/atom+xml" href="/atom">',
                    200),
                '/atom' => http.Response(
                    '<feed xmlns="http://www.w3.org/2005/Atom"><entry><title>New stage</title><link href="/stage"/><updated>2026-11-16</updated></entry></feed>',
                    200),
                '/tasks.pdf' =>
                  http.Response.bytes([37, 80, 68, 70, 45, 49, 46, 55], 200),
                _ => http.Response('missing', 404)
              };
            }));
    final uri = Uri.parse('https://official.example.org/');
    final items = await client.load(SourcePage(PageKind.discover, uri));
    expect(items.single.date, '2026-11-16');
    expect(items.single.url, uri.resolve('stage'));
    expect(requests.length, 2);
    final file = await client.download(Publication(
        'Задания', uri.resolve('tasks.pdf'), PublicationKind.material));
    expect(file.mime, 'application/pdf');
    expect(file.bytes.length, 8);
  });
  test(
      'blocked redirect, oversized response and wrong file type do not become entries/downloads',
      () async {
    final u = Uri.parse('https://official.example.org/files.pdf');
    PublicSourceClient stub(http.Response response) => PublicSourceClient(
        createClient: () => MockClient((_) async => response));
    await expectLater(
        stub(http.Response('', 302, headers: {'location': 'http://127.0.0.1'}))
            .load(SourcePage(PageKind.news, u)),
        throwsFormatException);
    await expectLater(
        stub(http.Response('x' * (PublicSourceClient.maxBytes + 1), 200))
            .load(SourcePage(PageKind.news, u)),
        throwsFormatException);
    await expectLater(
        stub(http.Response('<html>login</html>', 200))
            .download(Publication('File', u, PublicationKind.material)),
        throwsFormatException);
  });
  test(
      'follow/add persist for one pupil, failed refresh preserves cache, unsubscribe stops syncing',
      () async {
    SharedPreferences.setMockInitialValues({});
    int hits = 0;
    bool fail = false;
    final u = Uri.parse('https://olympiad.example.org/');
    final p = SourcePage(PageKind.news, u);
    final own = Organizer('own-one', 'Своя', '', [u], [p]);
    LibraryController lib(String who) => LibraryController(who,
        asset: () async => ' {"season":"test","entries":[]}',
        client: PublicSourceClient(
            createClient: () => MockClient((_) async {
                  hits++;
                  return fail
                      ? http.Response('', 503)
                      : http.Response(
                          '<a href="/news/123">Registration opened</a>', 200);
                })));
    final a = lib('a');
    await a.init();
    expect(hits, 0);
    await a.saveOwn(own);
    expect(a.following, contains(own.id));
    expect(hits, 1);
    expect(a.snapshot(own, p)!.entries.single.title, 'Registration opened');
    a.dispose();
    final b = lib('b');
    await b.init();
    expect(b.sources, isEmpty);
    expect(b.following, isEmpty);
    b.dispose();
    final restored = lib('a');
    await restored.init();
    final s = restored.sources[own.id]!;
    expect(restored.following, contains(s.id));
    expect(hits, 1);
    fail = true;
    await restored.refresh(s, force: true);
    expect(restored.error(s, p), isNotNull);
    expect(restored.snapshot(s, p)!.entries.single.url, u.resolve('news/123'));
    await restored.follow(s, false);
    await restored.refreshFollowing(force: true);
    expect(hits, 2);
    await restored.removeOwn(s);
    restored.dispose();
    final clean = lib('a');
    await clean.init();
    expect(clean.sources, isEmpty);
    clean.dispose();
  });
}

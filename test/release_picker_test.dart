import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/services/release_catalog.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:meshup_app/ui/screens/release_picker_card.dart';
import 'package:meshup_app/ui/screens/settings_screen.dart';

const slug = CatalogRelease.repository, name = CatalogRelease.assetName;
Map<String, dynamic> row(
  String tag, {
  String body = 'Описание релиза',
  bool beta = false,
}) => {
  'tag_name': tag,
  'draft': false,
  'prerelease': beta,
  'body': body,
  'assets': [
    {
      'name': name,
      'state': 'uploaded',
      'size': 501,
      'browser_download_url':
          'https://github.com/$slug/releases/download/$tag/$name',
    },
  ],
};
final device = ReleaseInstallContext('1.8.0', 16, 'ru.meshup.meshup_app', 33, [
  'arm64-v8a',
]);
CatalogRelease parse(String tag) => CatalogRelease.parse(row(tag))!;
http.Response response(Object obj, {bool more = false}) => http.Response.bytes(
  utf8.encode(jsonEncode(obj)),
  200,
  headers: {
    'content-type': 'application/json',
    if (more) 'link': '<https://api.github.com/irrelevant>; rel="next"',
  },
);

class ScreenCatalog extends ReleaseCatalog {
  final Future<CatalogPage> Function(int) page;
  ScreenCatalog(this.page);
  @override
  Future<CatalogPage> loadPage(int index, {required bool includeBeta}) =>
      page(index);
}

void main() {
  test(
    'numeric version and prerelease ordering; non-app or draft tags ignored',
    () {
      expect(parse('v1.11.0').version, greaterThan(parse('v1.9.0').version));
      expect(
        parse('v1.10.0-beta.12').version,
        greaterThan(parse('v1.10.0-beta.9').version),
      );
      expect(
        parse('v2.0.0').version,
        greaterThan(parse('v2.0.0-rc.3').version),
      );
      expect(parse('v1.2.0-beta.3').prerelease, isTrue);
      expect(CatalogRelease.parse({...row('v1.0.0'), 'draft': true}), isNull);
      expect(CatalogRelease.parse(row('rpk-beta')), isNull);
      expect(CatalogRelease.parse(row('../not-app')), isNull);
      expect(CatalogRelease.parse(row('v1.2.3-beta..1')), isNull);
    },
  );
  test('accepts only canonical uploaded phone asset belonging to selected tag', () {
    final base = row('v1.7.0');
    final good = (base['assets'] as List).single as Map;
    for (final changes in [
      {'name': 'unrelated.apk'},
      {'state': 'new'},
      {'size': 0},
      {'browser_download_url': 'https://example.com/apk'},
      {
        'browser_download_url':
            'https://github.com/$slug/releases/download/v1.8.0/$name',
      },
      {
        'browser_download_url':
            'https://github.com/elsewhere/MeshUp/releases/download/v1.7.0/$name',
      },
    ]) {
      expect(
        CatalogRelease.parse({
          ...base,
          'assets': [
            {...good, ...changes},
          ],
        })!.apk,
        isNull,
      );
    }
    expect(CatalogRelease.parse(base)!.apk!.path, contains('/v1.7.0/'));
  });
  test(
    'repository and channel pinned across pages even if Link host differs',
    () async {
      final calls = <Uri>[];
      final cat = ReleaseCatalog(
        client: MockClient((req) async {
          calls.add(req.url);
          return response([row('v2.0.0-beta.1'), row('v1.9.0')], more: true);
        }),
      );
      final first = await cat.loadPage(1, includeBeta: false);
      final second = await cat.loadPage(2, includeBeta: true);
      expect(first.hasMore, true);
      expect(first.releases.map((r) => r.tag), ['v1.9.0']);
      expect(second.releases.length, 2);
      expect(calls.map((u) => u.queryParameters['page']), ['1', '2']);
      expect(
        calls.every(
          (u) =>
              u.host == 'api.github.com' && u.path == '/repos/$slug/releases',
        ),
        true,
      );
    },
  );
  test(
    'template notes read only the matching version section at the selected tag',
    () async {
      final cat = ReleaseCatalog(
        client: MockClient((req) async {
          expect(
            req.url.toString(),
            'https://raw.githubusercontent.com/$slug/v1.7.0/CHANGELOG.md',
          );
          return http.Response.bytes(
            utf8.encode(
              '# История\n## 1.7.0-beta.1\nNO\n## 1.7.0 (декабрь)\n\n- Пауза\n### Дополнительно\n- Данные\n## 1.6.0\nNO',
            ),
            200,
          );
        }),
      );
      final rel = CatalogRelease.parse(
        row('v1.7.0', body: '## МЭШап v1.7.0\n\nПодписанный APK для Android.'),
      )!;
      final notes = await cat.notes(rel);
      expect(notes, contains('Пауза'));
      expect(notes, contains('Данные'));
      expect(notes, isNot(contains('NO')));
      expect(await cat.notes(parse('v2.0.0')), 'Описание релиза');
    },
  );
  test(
    'rate limit, malformed JSON and large response are recoverable errors',
    () async {
      for (final r in [
        http.Response('', 429),
        http.Response('broken', 200),
        http.Response('a' * (2 * 1024 * 1024 + 1), 200),
      ]) {
        final cat = ReleaseCatalog(client: MockClient((_) async => r));
        await expectLater(
          cat.loadPage(1, includeBeta: false),
          throwsA(isA<CatalogError>()),
        );
      }
    },
  );
  test(
    'runtime package, OS and CPU determine whether to offer the public APK',
    () {
      expect(device.unsupported, isNull);
      for (final d in [
        const ReleaseInstallContext(
          '1.8.0',
          16,
          'ru.meshup.meshup_app.dev',
          33,
          ['arm64-v8a'],
        ),
        const ReleaseInstallContext('1.8.0', 16, 'ru.meshup.meshup_app', 23, [
          'armeabi-v7a',
        ]),
        const ReleaseInstallContext('1.8.0', 16, 'ru.meshup.meshup_app', 34, [
          'x86_64',
        ]),
      ]) {
        expect(d.unsupported, isNotNull);
      }
    },
  );

  testWidgets(
    'update page contains working version chooser without a prior check',
    (t) async {
      const ch = MethodChannel('ru.meshup/native');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        ch,
        (call) async => call.method == 'releaseInstallContext'
            ? {
                'version': '1.8.0',
                'build': 16,
                'package': 'ru.meshup.meshup_app',
                'sdk': 34,
                'abis': ['arm64-v8a'],
              }
            : null,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(ch, null));
      await t.pumpWidget(
        MaterialApp(home: AppUpdatesPage(ctrl: AppController())),
      );
      await t.pumpAndSettle();
      expect(find.text('Обновления приложения'), findsOneWidget);
      expect(find.text('Выбрать версию'), findsOneWidget);
    },
  );

  testWidgets(
    'expand notes independently, select older release, cancel/export/download exactly chosen tag',
    (t) async {
      final calls = <Uri>[];
      var backups = 0;
      var requests = 0;
      final releases = [
        row('v1.7.0', body: 'Изменения старой версии'),
        row('v1.11.0', body: 'Новый экран'),
      ];
      final cat = ScreenCatalog((index) async {
        requests++;
        return CatalogPage(
          releases
              .map(CatalogRelease.parse)
              .whereType<CatalogRelease>()
              .toList(),
          false,
        );
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReleasePickerCard(
                includeBeta: false,
                catalog: cat,
                getDevice: () async => device,
                openExternal: (uri) async {
                  calls.add(uri);
                  return true;
                },
                onBackup: () {
                  backups++;
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(requests, 0);
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Выбрать версию'));
      expect(find.text('Изменения старой версии'), findsNothing);
      expect(find.text('Последняя стабильная'), findsOneWidget);
      await tap(find.byKey(const ValueKey('notes-list-v1.7.0')));
      expect(find.text('Изменения старой версии'), findsOneWidget);
      await tap(find.text('1.7.0'));
      expect(find.text('Изменения старой версии'), findsNothing);
      expect(calls, isEmpty);
      await tap(find.text('Скачать APK 1.7.0'));
      expect(find.text('Скачать более раннюю версию?'), findsOneWidget);
      expect(find.textContaining('Удаление сотрёт'), findsOneWidget);
      await tap(find.text('Отмена'));
      expect(calls, isEmpty);
      await tap(find.text('Скачать APK 1.7.0'));
      await tap(find.text('Экспорт настроек'));
      expect(backups, 1);
      expect(calls, isEmpty);
      await tap(find.text('Скачать APK 1.7.0'));
      await tap(find.text('Скачать APK'));
      expect(
        calls.single.toString(),
        'https://github.com/$slug/releases/download/v1.7.0/$name',
      );
    },
  );
  testWidgets(
    'unavailable page after successful page can retry; duplicates removed; no APK button for missing asset',
    (t) async {
      var second = 0;
      final cat = ScreenCatalog((index) async {
        if (index == 1) return CatalogPage([parse('v1.9.0')], true);
        if (second++ == 0) throw const CatalogError('GitHub: HTTP 503');
        return CatalogPage([
          parse('v1.9.0'),
          CatalogRelease.parse({...row('v1.7.1'), 'assets': []})!,
        ], false);
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReleasePickerCard(
                includeBeta: false,
                catalog: cat,
                getDevice: () async => device,
                onBackup: () {},
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Выбрать версию'));
      await tap(find.text('Показать ещё'));
      expect(find.textContaining('503'), findsOneWidget);
      expect(find.text('1.9.0'), findsOneWidget);
      await tap(find.text('Повторить загрузку'));
      expect(find.text('1.9.0'), findsOneWidget);
      await tap(find.text('1.7.1'));
      expect(find.textContaining('нет официального APK'), findsOneWidget);
      expect(find.text('Скачать APK 1.7.1'), findsNothing);
    },
  );
  testWidgets(
    'unparseable installed name is not labelled a confirmed downgrade',
    (t) async {
      final cat = ScreenCatalog(
        (_) async => CatalogPage([parse('v1.7.0')], false),
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReleasePickerCard(
                includeBeta: false,
                catalog: cat,
                getDevice: () async => const ReleaseInstallContext(
                  'local',
                  16,
                  'ru.meshup.meshup_app',
                  33,
                  ['arm64-v8a'],
                ),
                onBackup: () {},
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (final label in ['Выбрать версию', '1.7.0', 'Скачать APK 1.7.0']) {
        final target = find.text(label);
        await t.ensureVisible(target);
        await t.tap(target);
        await t.pumpAndSettle();
      }
      expect(find.text('Скачать более раннюю версию?'), findsNothing);
      expect(find.text('Скачать МЭШап 1.7.0?'), findsOneWidget);
      expect(find.textContaining('Не удаляйте МЭШап заранее'), findsOneWidget);
      expect(find.text('Экспорт настроек'), findsOneWidget);
    },
  );
  testWidgets('changing channel invalidates a request still in flight', (
    t,
  ) async {
    final delayed = Completer<http.Response>();
    final cat = ReleaseCatalog(client: MockClient((req) => delayed.future));
    Widget app(bool beta) => MaterialApp(
      home: Scaffold(
        body: ReleasePickerCard(
          includeBeta: beta,
          catalog: cat,
          getDevice: () async => device,
          onBackup: () {},
        ),
      ),
    );
    await t.pumpWidget(app(true));
    await t.pump();
    await t.tap(find.text('Выбрать версию'));
    await t.pump();
    await t.pumpWidget(app(false));
    delayed.complete(response([row('v9.0.0-beta.1')]));
    await t.pumpAndSettle();
    expect(find.text('9.0.0-beta.1'), findsNothing);
    expect(find.text('Выбрать версию'), findsOneWidget);
  });
}

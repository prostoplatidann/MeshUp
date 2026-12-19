import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/custom_event.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/services/app_updater_service.dart';
import 'package:meshup_app/state/app_controller.dart';

void main() {
  group('Upcoming homework filtering (v1.3.0 fix)', () {
    test('excludes past-week homework and sorts today -> upcoming', () {
      const all = [
        HomeworkItem(
          id: 'old_week',
          subjectId: 1,
          subjectName: 'История',
          description: 'Задание недельной давности',
          dueDate: '2026-11-10',
          isDone: false,
        ),
        HomeworkItem(
          id: 'yesterday',
          subjectId: 2,
          subjectName: 'Химия',
          description: 'Вчерашнее задание',
          dueDate: '2026-11-16',
          isDone: false,
        ),
        HomeworkItem(
          id: 'in_two_days',
          subjectId: 3,
          subjectName: 'Физика',
          description: 'На послезавтра',
          dueDate: '2026-11-19',
          isDone: false,
        ),
        HomeworkItem(
          id: 'today_open',
          subjectId: 4,
          subjectName: 'Алгебра',
          description: 'На сегодня',
          dueDate: '2026-11-17',
          isDone: false,
        ),
        HomeworkItem(
          id: 'tomorrow_done',
          subjectId: 5,
          subjectName: 'Русский язык',
          description: 'Уже сделано',
          dueDate: '2026-11-18',
          isDone: true,
        ),
        HomeworkItem(
          id: 'tomorrow_open',
          subjectId: 6,
          subjectName: 'Информатика',
          description: 'На завтра',
          dueDate: '2026-11-18',
          isDone: false,
        ),
      ];

      final upcoming = HomeworkView(DateTime(2026, 11, 17))
          .select(all, HomeworkFilterLayout.panel, HomeworkFilter.upcoming);
      expect(
        upcoming.map((h) => h.id).toList(),
        ['today_open', 'tomorrow_open', 'in_two_days'],
      );
    });

    test('HomeworkItem.fromJson prioritizes date_prepared_for over date', () {
      final hw = HomeworkItem.fromJson({
        'id': 42,
        'subject_id': 10,
        'subject_name': 'Математика',
        'homework': '№ 125',
        'date': '2026-11-12',
        'date_prepared_for': '2026-11-19 00:00:00',
        'is_done': false,
      });
      expect(hw.dueDate, '2026-11-19');
    });
  });

  group('CustomEvent schedule & reminder planner', () {
    test('weekly event honors anchor date, weekdays, endDate & excludedDates',
        () {
      // 2026-11-16 is Monday (1), 2026-11-18 is Wednesday (3)
      const ev = CustomEvent(
        id: 'ev1',
        title: 'Репетитор по физике',
        place: 'Онлайн',
        startTime: '17:30',
        endTime: '19:00',
        repeatMode: EventRepeatMode.weekly,
        dateIso: '2026-11-16',
        endDateIso: '2026-11-30',
        weekdays: [1, 3],
        excludedDates: ['2026-11-18'],
        reminderEnabled: true,
        reminderMinutesBefore: 30,
      );

      expect(ev.occursOn(DateTime(2026, 11, 9)), isFalse); // before start
      expect(ev.occursOn(DateTime(2026, 11, 16)), isTrue); // Mon
      expect(ev.occursOn(DateTime(2026, 11, 17)), isFalse); // Tue
      expect(ev.occursOn(DateTime(2026, 11, 18)), isFalse); // excluded Wed
      expect(ev.occursOn(DateTime(2026, 11, 25)), isTrue); // next Wed
      expect(ev.occursOn(DateTime(2026, 12, 2)), isFalse); // after endDate

      final alarms = CustomEvent.buildUpcomingReminders(
        [ev],
        now: DateTime(2026, 11, 16, 12, 0),
        daysAhead: 10,
      );
      // Should schedule Mon 16 (17:00), Mon 23 (17:00), Wed 25 (17:00) — skipping Wed 18
      expect(alarms.length, 3);
      expect(
        DateTime.fromMillisecondsSinceEpoch(alarms.first.triggerAtMs),
        DateTime(2026, 11, 16, 17, 0),
      );

      final roundTrip = CustomEvent.fromJson(ev.toJson());
      expect(roundTrip.title, ev.title);
      expect(roundTrip.weekdays, [1, 3]);
      expect(roundTrip.excludedDates, ['2026-11-18']);
      expect(roundTrip.reminderMinutesBefore, 30);
    });
  });

  group('Bottom navigation & after-school customization', () {
    test('sanitizeNavTabs keeps profile and enforces at least 2 unique tabs',
        () {
      expect(
        AppSettings.sanitizeNavTabs([NavTabId.marks, NavTabId.marks]),
        [NavTabId.marks, NavTabId.profile],
      );
      expect(
        AppSettings.sanitizeNavTabs([NavTabId.profile]),
        [NavTabId.schedule, NavTabId.profile],
      );
      expect(
        AppSettings.sanitizeNavTabs(
          [NavTabId.schedule, NavTabId.events, NavTabId.marks, NavTabId.profile],
        ),
        [NavTabId.schedule, NavTabId.events, NavTabId.marks, NavTabId.profile],
      );
    });

    test('AppSettings serializes navTabs and hiddenAfterSchoolKeys cleanly',
        () {
      final s = const AppSettings().copyWith(
        navTabs: [NavTabId.schedule, NavTabId.events, NavTabId.profile],
        showMeshExtraEvents: false,
        hiddenAfterSchoolKeys: ['EC|кружок|15:00'],
        biometricUnlockEnabled: true,
        autoLockSeconds: 60,
        updateChannel: 'beta',
      );
      final restored = AppSettings.fromJson(s.toJson());
      expect(
        restored.navTabs,
        [NavTabId.schedule, NavTabId.events, NavTabId.profile],
      );
      expect(restored.showMeshExtraEvents, isFalse);
      expect(restored.hiddenAfterSchoolKeys, ['EC|кружок|15:00']);
      expect(restored.biometricUnlockEnabled, isTrue);
      expect(restored.autoLockSeconds, 60);
      expect(restored.updateChannel, 'beta');
    });

    test('LessonItem distinguishes curriculum PLAN from after-school extras',
        () {
      const plan = LessonItem(
        id: '1',
        source: 'PLAN',
        subjectId: 1,
        subjectName: 'Алгебра',
        date: '2026-11-17',
        startTime: '09:00',
        endTime: '09:45',
      );
      const extra = LessonItem(
        id: '2',
        source: 'AE',
        subjectId: 2,
        subjectName: 'Робототехника',
        date: '2026-11-17',
        startTime: '15:30',
        endTime: '16:15',
      );
      expect(plan.isExtraEvent, isFalse);
      expect(extra.isExtraEvent, isTrue);
      expect(extra.hideSignature, 'AE|робототехника|15:30');
    });
  });

  group('AppUpdaterService (GitHub Releases)', () {
    test('manual checks have a cooldown and warn after 30 requests in an hour',
        () async {
      var now = DateTime.utc(2026, 12, 19, 12);
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response('{}', 403);
      });
      final ctrl = AppController(
        updater: AppUpdaterService(httpClient: client),
        updateCheckNow: () => now,
      );
      addTearDown(ctrl.dispose);
      addTearDown(client.close);

      final autoCheck = ctrl.checkForAppUpdates();
      expect(ctrl.checkForAppUpdatesManually(), isNull);
      await autoCheck;
      expect(ctrl.checkForAppUpdatesManually(), isNull);
      expect(ctrl.manualUpdateCheckCooldown, const Duration(seconds: 10));

      for (var i = 0; i < 30; i++) {
        now = now.add(const Duration(seconds: 10));
        expect(ctrl.showUpdateRateLimitWarning, isFalse);
        final manual = ctrl.checkForAppUpdatesManually();
        expect(manual, isNotNull);
        expect(ctrl.checkForAppUpdatesManually(), isNull);
        await manual!;
        expect(ctrl.checkForAppUpdatesManually(), isNull);
      }

      expect(requests, 31);
      expect(ctrl.showUpdateRateLimitWarning, isTrue);
      now = now.add(const Duration(hours: 1));
      expect(ctrl.showUpdateRateLimitWarning, isFalse);
    });

    test('compares semantic versions accurately', () {
      expect(AppUpdaterService.isNewerVersion('1.3.0', '1.3.1'), isTrue);
      expect(AppUpdaterService.isNewerVersion('1.3.0+4', 'v1.4.0'), isTrue);
      expect(AppUpdaterService.isNewerVersion('1.3.0', '2.0.0'), isTrue);
      expect(AppUpdaterService.isNewerVersion('1.3.0', '1.3.0'), isFalse);
      expect(AppUpdaterService.isNewerVersion('1.3.0', '1.2.9'), isFalse);
    });

    test('parses GitHub Releases JSON with APK asset and SHA-256 hash', () {
      const sampleSha =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      final info = GitHubReleaseInfo.fromGitHubJson({
        'tag_name': 'v1.4.0',
        'body': 'Что нового\nSHA256: $sampleSha',
        'html_url': 'https://github.com/example/meshup/releases/tag/v1.4.0',
        'prerelease': false,
        'assets': [
          {
            'name': 'MEShUp-android-release.apk',
            'browser_download_url':
                'https://github.com/example/meshup/releases/download/v1.4.0/MEShUp-android-release.apk',
          },
        ],
      });
      expect(info.version, '1.4.0');
      expect(info.apkDownloadUrl, endsWith('.apk'));
      expect(info.sha256Checksum, sampleSha);
    });

    test('returns notConfigured while public repo slug is empty', () async {
      final res =
          await AppUpdaterService(repository: '').checkForUpdates(
        channel: 'stable',
      );
      expect(res.status, UpdateCheckStatus.notConfigured);
      expect(res.currentVersion, AppUpdaterService.currentVersion);
    });

    test('reports updateAvailable for a newer GitHub release (mock http)',
        () async {
      final client = MockClient((request) async {
        expect(request.url.host, 'api.github.com');
        expect(request.url.path, contains('/releases/latest'));
        return http.Response(
          jsonEncode({
            'tag_name': 'v2.0.0',
            'body':
                'Что нового\nSHA256: 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
            'html_url':
                'https://github.com/prostoplatidann/MeshUp/releases/tag/v2.0.0',
            'prerelease': false,
            'assets': [
              {
                'name': 'MEShUp-android-release.apk',
                'browser_download_url':
                    'https://github.com/prostoplatidann/MeshUp/releases/download/v2.0.0/MEShUp-android-release.apk',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final res =
          await AppUpdaterService(httpClient: client).checkForUpdates(
        channel: 'stable',
      );
      expect(res.status, UpdateCheckStatus.updateAvailable);
      expect(res.release?.version, '2.0.0');
      expect(res.release?.sha256Checksum, isNotNull);
      expect(res.release?.apkDownloadUrl, isNotEmpty);
    });

    test('beta channel accepts prereleases (mock http)', () async {
      final client = MockClient((request) async {
        expect(request.url.path, contains('/releases'));
        return http.Response(
          jsonEncode([
            {
              'tag_name': 'v2.0.0-rc1',
              'body': 'Пререлиз\nSHA256: 1111111111111111111111111111111111111111111111111111111111111111',
              'html_url': 'https://github.com/prostoplatidann/MeshUp/releases/tag/v2.0.0-rc1',
              'prerelease': true,
              'draft': false,
              'assets': [],
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final res =
          await AppUpdaterService(httpClient: client).checkForUpdates(
        channel: 'beta',
      );
      expect(res.status, UpdateCheckStatus.updateAvailable);
      expect(res.release?.version, '2.0.0-rc1');
    });

    test('reports upToDate when release is not newer (mock http)', () async {
      final client = MockClient((request) async => http.Response(
            jsonEncode({
              'tag_name': 'v1.7.0',
              'prerelease': false,
              'assets': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          ));
      final res =
          await AppUpdaterService(httpClient: client).checkForUpdates(
        channel: 'stable',
      );
      expect(res.status, UpdateCheckStatus.upToDate);
    });

    test('reports error on HTTP failure (mock http)', () async {
      final client =
          MockClient((request) async => http.Response('{}', 500));
      final res =
          await AppUpdaterService(httpClient: client).checkForUpdates(
        channel: 'stable',
      );
      expect(res.status, UpdateCheckStatus.error);
    });

    test('reports friendly message on 404 (no releases yet) (mock http)',
        () async {
      final client =
          MockClient((request) async => http.Response('not found', 404));
      final res =
          await AppUpdaterService(httpClient: client).checkForUpdates(
        channel: 'stable',
      );
      expect(res.status, UpdateCheckStatus.error);
      expect(res.message, contains('Релизов пока нет'));
    });

    test('reports error on malformed JSON (mock http)', () async {
      final client = MockClient((request) async => http.Response(
            'not json at all',
            200,
            headers: {'content-type': 'application/json'},
          ));
      final res =
          await AppUpdaterService(httpClient: client).checkForUpdates(
        channel: 'stable',
      );
      expect(res.status, UpdateCheckStatus.error);
    });
  });
}

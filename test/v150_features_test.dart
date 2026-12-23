import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/custom_event.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/olympiad_models.dart';
import 'package:meshup_app/core/models/pinned_material.dart';
import 'package:meshup_app/core/services/app_updater_service.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/core/theme/mesh_theme.dart';

void main() {
  group('Item #1 — Subject-isolated pinned materials', () {
    test('normalizes subject keys (including subgroups) and never mixes different subjects', () {
      final kAlg1 = PinnedMaterial.normalizeSubjectKey('Алгебра');
      final kAlg2 = PinnedMaterial.normalizeSubjectKey('  алгебра (1 гр.)  ');
      final kGeom = PinnedMaterial.normalizeSubjectKey('Геометрия');
      final kYo1 = PinnedMaterial.normalizeSubjectKey('Черчение и счёт');
      final kYo2 = PinnedMaterial.normalizeSubjectKey('Черчение и счет');

      expect(kAlg1, equals(kAlg2));
      expect(kAlg1, isNot(equals(kGeom)));
      expect(kYo1, equals(kYo2));
    });

    test('matches pinned attachment only within its own subject and strips localUri on backup', () {
      const algAtt = LessonAttachment(
        id: 'att-101',
        name: 'Мордкович_10кл_учебник.pdf',
        url: 'https://school.mos.ru/ej/attachments/mordkovich10.pdf',
      );
      final pinned = PinnedMaterial(
        id: 'pin-1',
        subjectKey: PinnedMaterial.normalizeSubjectKey('Алгебра'),
        subjectName: 'Алгебра',
        title: 'Учебник Алгебра 10 кл. (Мордкович)',
        originalFileName: algAtt.name,
        url: algAtt.url,
        sourceDateIso: '2026-09-02',
        pinnedAtMs: 1756807200000,
        localUri: PinnedMaterial.privateCopy,
      );

      expect(pinned.extensionBadge, 'PDF');
      expect(pinned.hasOfflineCopy, isTrue);
      expect(
        pinned.matchesAttachment(
          subject: 'Алгебра',
          attachmentUrl: algAtt.url,
          attachmentTitle: algAtt.name,
        ),
        isTrue,
      );
      expect(
        pinned.matchesAttachment(
          subject: 'Геометрия',
          attachmentUrl: algAtt.url,
          attachmentTitle: algAtt.name,
        ),
        isFalse,
      );

      // Local persistence retains only the private cache marker.
      final localRestored = PinnedMaterial.fromJson(pinned.toJson());
      expect(localRestored.localUri, PinnedMaterial.privateCopy);
      expect(PinnedMaterial.fromJson({...pinned.toJson(), 'localUri': 'content://media/external/downloads/555'}).hasOfflineCopy, isFalse);

      // Cross-device backup strips device-specific localUri
      final backupRestored = PinnedMaterial.fromJson(
        pinned.toJson(includeLocalUri: false),
        allowLocalUri: false,
      );
      expect(backupRestored.localUri, isEmpty);
      expect(backupRestored.title, pinned.title);
      expect(backupRestored.url, pinned.url);
    });
  });

  group('Item #2 — Block background & border / Today frame styling', () {
    test('persists block fill, borderless mode, and Today frame color', () {
      final custom = AppSettings.fromJson({
        'customBlockColor': 0xFF1A2230,
        'customBlockBorderColor': AppSettings.borderlessSentinel,
        'todayBlockBorderColor': 0xFF34D399,
        'highlightTodayBlocks': true,
        'highlightTomorrowHomework': false,
        'blockBorderWidth': 2.0,
      });

      final restored = AppSettings.fromJson(custom.toJson());
      expect(restored.customBlockColor, 0xFF1A2230);
      expect(restored.customBlockBorderColor, AppSettings.borderlessSentinel);
      final now = DateTime(2026, 11, 18);
      final frame =
          MeshTheme.frameFor(restored, FrameTarget.marks, now, now: now);
      expect(frame, const Color(0xFF34D399));
      expect(
          MeshTheme.frameFor(
              restored, FrameTarget.homework, DateTime(2026, 11, 19),
              now: now),
          isNull);
      expect(restored.blockBorderWidth, 2.0);

      // Regular block has BorderSide.none in borderless mode
      final normalShape = MeshTheme.blockShape(restored);
      expect(normalShape.side, BorderSide.none);

      // Today block gets highlighted custom border
      final todayShape = MeshTheme.blockShape(restored, frame: frame);
      expect(todayShape.side.color, const Color(0xFF34D399));
      expect(todayShape.side.width, 2.0);

      // Reset restores clean defaults
      final reset = restored.resetBlockStyleDefaults();
      expect(reset.customBlockColor, isNull);
      expect(reset.customBlockBorderColor, isNull);
      expect(reset.blockFrameRules, BlockFrameRule.defaults);
    });
  });

  group('Item #3 — Trimester final marks & new trimester reset lifecycle', () {
    final subject = SubjectMarksSummary.fromJson({
      'subject_id': 5,
      'subject_name': 'Биология',
      'periods': [
        {
          'title': '1 триместр',
          'start_iso': '2026-09-01',
          'end_iso': '2026-11-18',
          'value': '4.67',
          'fixed_value': '5',
          'marks': [
            {'id': 1, 'value': '5', 'weight': 1, 'date': '2026-09-15'},
            {'id': 2, 'value': '4', 'weight': 1, 'date': '2026-10-10'},
            {'id': 3, 'value': '5', 'weight': 1, 'date': '2026-11-12'},
          ],
        },
        {
          'title': '2 триместр',
          'start_iso': '2026-11-23',
          'end_iso': '2027-02-19',
          'value': '0',
          'fixed_value': null,
          'marks': [],
        },
      ],
    });

    test('shows posted trimester final mark at end of T1 and during holiday break', () {
      final onLastDay = subject.activePeriod(DateTime(2026, 11, 18))!;
      expect(onLastDay.title, '1 триместр');
      expect(onLastDay.fixedValue, '5');

      final duringBreak = subject.activePeriod(DateTime(2026, 11, 21))!;
      expect(duringBreak.title, '1 триместр');
      expect(duringBreak.fixedValue, '5');
      expect(subject.hasAnyFinalMark, isTrue);
    });

    test('switches cleanly to empty T2 («нет оценок») once new trimester starts', () {
      final newTrimDay1 = subject.activePeriod(DateTime(2026, 11, 24))!;
      expect(newTrimDay1.title, '2 триместр');
      expect(newTrimDay1.fixedValue, isNull);
      expect(newTrimDay1.marks, isEmpty);
      expect(newTrimDay1.average, 0.0);
    });
  });

  group('Item #4 — Attestation remaining marks & biweekly subjects', () {
    test('handles 1h per 2 weeks (min 2, recommended 3) and standard workloads', () {
      const s = AppSettings();

      // 1 hour every 2 weeks (0.5 h/week) with 1 mark -> needs 1 to min, 2 to recommended
      final biweekly1 = s.evaluateAttestation(
        subjectName: 'Черчение',
        gradedMarksCount: 1,
        weeklyHours: 0.5,
      );
      expect(biweekly1.minRequired, 2);
      expect(biweekly1.recommendedCount, 3);
      expect(biweekly1.remainingToMin, 1);
      expect(biweekly1.hasMetMinimum, isFalse);

      // Same biweekly subject with 2 marks -> min met, 1 recommended buffer mark left
      final biweekly2 = s.evaluateAttestation(
        subjectName: 'Черчение',
        gradedMarksCount: 2,
        weeklyHours: 0.5,
      );
      expect(biweekly2.hasMetMinimum, isTrue);
      expect(biweekly2.hasMetRecommended, isFalse);
      expect(biweekly2.remainingToRecommended, 1);

      // 1h/week -> 3, 2h/week -> 4, 4h/week -> 5
      expect(
        s
            .evaluateAttestation(
              subjectName: 'География',
              gradedMarksCount: 2,
              weeklyHours: 1.0,
            )
            .minRequired,
        3,
      );
      expect(
        s
            .evaluateAttestation(
              subjectName: 'Физика',
              gradedMarksCount: 2,
              weeklyHours: 2.0,
            )
            .minRequired,
        4,
      );
      expect(
        s
            .evaluateAttestation(
              subjectName: 'Алгебра',
              gradedMarksCount: 2,
              weeklyHours: 4.0,
            )
            .minRequired,
        5,
      );
    });

    test('honors per-subject manual attestation override', () {
      final s = AppSettings(
        subjectAttestationOverrides: {
          PinnedMaterial.normalizeSubjectKey('Химия'): 4,
        },
      );
      final status = s.evaluateAttestation(
        subjectName: 'Химия',
        gradedMarksCount: 2,
        weeklyHours: 1.0,
      );
      expect(status.isCustomOverride, isTrue);
      expect(status.minRequired, 4);
      expect(status.remainingToMin, 2);
    });
  });

  group('Items #5, #7 & #8 — Backup bundle, optional MESH extras & School tiles', () {
    test('all secondary MESH features are disabled by default', () {
      const defaults = AppSettings();
      expect(defaults.enabledMeshExtras, isEmpty);
      expect(defaults.enabledOptionalMeshCount, 0);
      expect(
        defaults.schoolTiles.any((t) => t.isOptionalMeshExtra),
        isFalse,
      );
      expect(defaults.schoolTiles, AppSettings.defaultSchoolTiles);

      // Every optional MESH URL must be trusted https://*.mos.ru
      for (final t in SchoolTileId.values) {
        if (t.meshWebUrl != null) {
          expect(
            MeshApiClient.isTrustedMeshUri(Uri.parse(t.meshWebUrl!)),
            isTrue,
            reason: 'Untrusted URL on ${t.name}: ${t.meshWebUrl}',
          );
        }
      }
      for (final sc in MeshExtraShortcut.all) {
        expect(
          MeshApiClient.isTrustedMeshUri(Uri.parse(sc.url)),
          isTrue,
          reason: 'Untrusted URL on ${sc.id}: ${sc.url}',
        );
      }
    });

    test('exports & re-imports complete SettingsBackupBundle with zero secrets', () {
      final original = SettingsBackupBundle(
        appVersion: AppUpdaterService.currentVersion,
        exportedAt: '2026-11-17T18:30:00',
        settings: AppSettings(
          themePreset: ThemePresetId.midnight,
          customBlockColor: 0xFF151C28,
          blockFrameRules: const [
            BlockFrameRule(FrameTarget.lesson, FrameWhen.weekly,
                weekday: 1, number: 1, color: 0xFF123456)
          ],
          homeworkFilterLayout: HomeworkFilterLayout.menu,
          schoolTiles: const [
            SchoolTileId.olympiads,
            SchoolTileId.moskvenokBalance,
            SchoolTileId.foodMenu,
            SchoolTileId.bookFund,
          ],
          enabledMeshExtras: const [MeshExtraShortcut.marksRating],
          subjectAttestationOverrides: {
            PinnedMaterial.normalizeSubjectKey('Физика'): 4,
          },
          interactions: const InteractionStyle()
              .setRule(
                  DisplayTarget('chrome/nav/tab.school',
                      'chrome/nav/tab.school', '2026-11-19',
                      alternatives: {
                        'chrome/nav/all': 'Все кнопки нижней панели'
                      }),
                  RuleWindow(DisplayPeriod.always), DisplayEffect.color,
                  color: 0xff00cc66,
                  family: 'chrome/nav/tab.school')
              .setRule(
                  DisplayTarget('p/schedule/lesson-a/title',
                      'p/subject/alg/title', '2026-11-19',
                      defaultSelector: 'p/subject/alg/title'),
                  RuleWindow(DisplayPeriod.always), DisplayEffect.label,
                  label: 'Математика',
                  note: 'Текст «Алгебра»',
                  family: 'p/subject/alg/title'),
        ),
        customEvents: const [
          CustomEvent(
            id: 'ev-42',
            title: 'Кружок робототехники',
            startTime: '16:30',
            endTime: '18:00',
            dateIso: '2026-11-19',
          ),
        ],
        trackedOlympiads: const [
          TrackedOlympiad(
            id: 'oly-1',
            title: 'ВсОШ по информатике',
            subject: 'Информатика',
            stage: 'Муниципальный этап',
            dateIso: '2026-11-28',
          ),
        ],
        pinnedMaterials: [
          PinnedMaterial(
            id: 'pin-9',
            subjectKey: PinnedMaterial.normalizeSubjectKey('Алгебра'),
            subjectName: 'Алгебра',
            title: 'Сборник формул.pdf',
            originalFileName: 'formulas.pdf',
            url: 'https://school.mos.ru/ej/attachments/formulas.pdf',
            pinnedAtMs: 1759309200000,
            localUri: 'content://media/external/downloads/999',
          ),
        ],
      );

      final jsonStr = original.toPrettyJson();
      expect(jsonStr, isNot(contains('aupd_token')));
      expect(jsonStr, isNot(contains('cookieHeader')));
      expect(jsonStr, isNot(contains('content://media/')));

      final parsed = SettingsBackupBundle.parse(jsonStr);
      expect(parsed.appVersion, AppUpdaterService.currentVersion);
      expect(parsed.settings.blockFrameRules.single.toJson(),
          original.settings.blockFrameRules.single.toJson());
      // Rules of the design studio (colors, renames with notes) survive the
      // backup round-trip together with the frame rules.
      final colorRule = parsed.settings.interactions.rules
          .where((r) => r.effect == DisplayEffect.color)
          .single;
      expect(colorRule.selector, 'chrome/nav/tab.school');
      expect(colorRule.color, 0xff00cc66);
      final renameRule = parsed.settings.interactions.rules
          .where((r) => r.effect == DisplayEffect.label)
          .single;
      expect(renameRule.label, 'Математика');
      expect(renameRule.note, 'Текст «Алгебра»');
      expect(parsed.settings.homeworkFilterLayout, HomeworkFilterLayout.menu);
      expect(parsed.settings.themePreset, ThemePresetId.midnight);
      expect(parsed.settings.customBlockColor, 0xFF151C28);
      expect(parsed.settings.schoolTiles, [
        SchoolTileId.olympiads,
        SchoolTileId.moskvenokBalance,
        SchoolTileId.foodMenu,
        SchoolTileId.bookFund,
      ]);
      expect(
        parsed.settings.isMeshExtraEnabled(MeshExtraShortcut.marksRating),
        isTrue,
      );
      expect(parsed.settings.enabledOptionalMeshCount, 2);
      expect(parsed.settings.attestationOverrideFor('Физика'), 4);
      expect(parsed.customEvents?.single.title, 'Кружок робототехники');
      expect(parsed.trackedOlympiads?.single.title, 'ВсОШ по информатике');
      expect(parsed.pinnedMaterials?.single.title, 'Сборник формул.pdf');
      expect(parsed.pinnedMaterials?.single.localUri, isEmpty);
    });

    test('rejects invalid backup JSON with clear FormatException', () {
      expect(
        () => SettingsBackupBundle.parse('not json'),
        throwsFormatException,
      );
      expect(
        () => SettingsBackupBundle.parse('{"format":"wrong","settings":{}}'),
        throwsFormatException,
      );
    });
  });
}

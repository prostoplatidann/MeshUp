import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/core/utils/date_utils.dart';

void main() {
  group('AuthSession cookie parsing', () {
    test('prioritizes aupd_token and safely handles numeric aupd_current_role', () {
      final session = AuthSession.parseFromCookies({
        'https://school.mos.ru':
            'auth_token=old_token_123456789012345; aupd_token=real_aupd_token_9876543210; '
                'aupd_current_role=4:1; profile_id=14930219; '
                'person_id=a1b2c3d4-e5f6-4789-abcd-0123456789ab',
      });
      expect(session, isNotNull);
      expect(session!.token, 'real_aupd_token_9876543210');
      // Must never emit numeric role "4" into X-Mes-Role
      expect(session.normalizedRole, 'student');
      expect(session.profileId, 14930219);
      expect(session.personGuid, 'a1b2c3d4-e5f6-4789-abcd-0123456789ab');
    });

    test('detects parent role from aupd_current_role=2:1', () {
      final session = AuthSession.parseFromCookies({
        'https://school.mos.ru':
            'aupd_token=parent_token_1234567890123456; aupd_current_role=2:1',
      });
      expect(session, isNotNull);
      expect(session!.normalizedRole, 'parent');
    });
  });

  group('Real MESH events, lesson details & attachments', () {
    test('parses eventcalendar response without conflating is_missed_lesson and cancelled', () {
      final lessons = MeshApiClient.parseEventsPayload(
        {
          'total_count': 1,
          'response': [
            {
              'id': 659102341,
              'source_id': '88112233',
              'source': 'PLAN',
              'start_at': '2026-11-17T08:30:00+03:00',
              'finish_at': '2026-11-17T09:15:00+03:00',
              'cancelled': false,
              'is_missed_lesson': true,
              'replaced': true,
              'course_lesson_type': 'THEMATIC_TEST',
              'room_number': '305',
              'subject_id': 77,
              'subject_name': 'Физика',
              'homework': {
                'descriptions': ['§ 24, решить задачи 1–3'],
                'materials': {'count_execute': 1, 'count_learn': 2},
              },
              'marks': [
                {'id': 501, 'value': '5', 'weight': 2, 'is_exam': true},
              ],
            },
          ],
        },
        fallbackDate: '2026-11-17',
      );

      expect(lessons.length, 1);
      final l = lessons.first;
      expect(l.id, '659102341');
      expect(l.sourceId, '88112233');
      expect(l.subjectName, 'Физика');
      expect(l.startTime, '08:30');
      expect(l.endTime, '09:15');
      expect(l.room, 'каб. 305');
      expect(l.isCanceled, isFalse);
      expect(l.isMissed, isTrue);
      expect(l.isReplacement, isTrue);
      expect(l.controlBadgeLabel, 'Контрольная работа');
      expect(l.hwCountExecute, 1);
      expect(l.hwCountLearn, 2);
      expect(l.marks.first.numericValue, 5);
      expect(l.marks.first.weight, 2);
    });

    test('merges lesson_schedule_items teacher, topic, ЦДЗ and type=attachments files', () {
      const base = LessonItem(
        id: '88112233',
        sourceId: '88112233',
        subjectId: 77,
        subjectName: 'Физика',
        date: '2026-11-17',
        startTime: '08:30',
        endTime: '09:15',
      );

      final merged = MeshApiClient.mergeLessonDetailsJson(base, {
        'teacher': {
          'last_name': 'Гуляева',
          'first_name': 'Татьяна',
          'middle_name': 'Владимировна',
        },
        'details': {
          'lesson_topic': 'Сила упругости. Закон Гука',
        },
        'lesson_homeworks': [
          {
            'homework': 'Выполнить лабораторную работу',
            'homework_entry_id': 444555,
            'homework_entry_student_id': 999888,
            'is_done': false,
            'additional_materials': [
              {
                'type': 'attachments',
                'action_id': 2,
                'items': [
                  {
                    'id': 123,
                    'title': '10_лаб_упругость.pdf',
                    'urls': [
                      {
                        'url': 'https://school.mos.ru/ej/attachments/files/lab.pdf',
                        'type': 'file_link',
                      },
                    ],
                  },
                ],
              },
              {
                'type': 'test_spec_binding',
                'type_name': 'Тест',
                'action_id': 1,
                'action_name': 'Пройти',
                'items': [
                  {
                    'uuid': 'cdz-uuid-1',
                    'title': 'Закон Гука (ЦДЗ)',
                    'selected_mode': 'execute',
                  },
                ],
              },
            ],
          },
        ],
      });

      expect(merged.teacherName, 'Гуляева Татьяна Владимировна');
      expect(merged.lessonTopic, 'Сила упругости. Закон Гука');
      expect(merged.homeworkEntryStudentId, 999888);
      expect(merged.attachments.length, 1);
      expect(merged.attachments.first.name, '10_лаб_упругость.pdf');
      expect(
        merged.attachments.first.url,
        'https://school.mos.ru/ej/attachments/files/lab.pdf',
      );
      expect(merged.testMaterials.length, 1);
      expect(merged.testMaterials.first.uuid, 'cdz-uuid-1');
    });
  });

  group('ЦДЗ materials, launch URLs & LRS v2', () {
    test('classifies action_id=1 as executable test and action_id=2 as study material', () {
      final testMat = CdzMaterial.fromJson({
        'uuid': 'uuid-exec',
        'title': 'Тест по кинематике',
        'type': 'test_spec_binding',
        'action_id': 1,
        'action_name': 'Выполнить',
        'selected_mode': 'execute',
      });
      final learnMat = CdzMaterial.fromJson({
        'uuid': 'uuid-learn',
        'title': 'Видеоурок',
        'type': 'atomic_object',
        'action_id': 2,
        'action_name': 'Изучить',
      });

      expect(testMat.isTest, isTrue);
      expect(learnMat.isTest, isFalse);
    });

    test('blocks unsigned /exam/challenge/ URLs and resolves relative 302 launcher links', () {
      expect(
        CdzMaterial.isSafeDirectUrl(
          'https://uchebnik.mos.ru/exam/challenge/12345/launch',
        ),
        isFalse,
      );
      final parsed = MeshApiClient.parseLaunchResponseText(
        '"/api/launcher/v1/launch?token=signed123"',
      );
      expect(parsed, isNotNull);
      expect(
        parsed,
        startsWith('https://school.mos.ru/api/launcher/v1/launch?'),
      );
      expect(parsed, contains('token=signed123'));
      expect(parsed, contains('utm_source=familyw'));
    });

    test('extracts best LRS v2 test result', () {
      final res = LrsResult.fromApiResponse(
        {
          'content': [
            {
              'status': 2,
              'score': 6,
              'max_score': 10,
              'duration': 240,
            },
            {
              'status': 2,
              'score': 9,
              'max_score': 10,
              'duration': 310,
            },
          ],
        },
        materialId: 'uuid-exec',
      );
      expect(res, isNotNull);
      expect(res!.isCompleted, isTrue);
      expect(res.badgeText, '9/10 (90%)');
      expect(res.percent, 90);
    });
  });

  group('Marks ordering, integer weights & food menu', () {
    test('sorts marks chronologically oldest-to-newest and enforces integer weights 1..5', () {
      final summary = SubjectMarksSummary.fromJson({
        'subject_id': 10,
        'subject_name': 'Алгебра',
        'periods': [
          {
            'title': 'I триместр',
            'value': '4.5',
            'marks': [
              {'id': 30, 'value': '5', 'weight': 2, 'date': '2026-11-15'},
              {'id': 10, 'value': '3', 'weight': 1, 'date': '2026-09-10'},
              {'id': 20, 'value': '4', 'weight': 1.5, 'date': '2026-10-02'},
            ],
          },
        ],
      });

      final marks = summary.periods.first.marks;
      expect(marks.map((m) => m.date).toList(), [
        '2026-09-10',
        '2026-10-02',
        '2026-11-15',
      ]);
      expect(marks.map((m) => m.rawValue).toList(), ['3', '4', '5']);
      // All weights are strictly integer 1..5
      expect(marks.every((m) => m.weight >= 1 && m.weight <= 5), isTrue);
    });

    test('parses MESH Food v3 kopeck prices and complexes', () {
      final menu = MeshApiClient.parseMealsMenuPayload([
        {
          'onDate': '2026-11-17',
          'items': [
            {
              'name': 'Завтрак школьников 5-11',
              'kind': 0,
              'price': 14250,
              'allowSelectItems': false,
              'items': [
                {
                  'name': 'Сырники со сметаной',
                  'weight': '150 г',
                  'calories': 320,
                },
              ],
            },
          ],
        },
      ]);

      expect(menu['2026-11-17'], isNotNull);
      final cx = menu['2026-11-17']!.first;
      expect(cx.kind, 'breakfast');
      expect(cx.priceRub, 142.5);
      expect(cx.dishes.first.name, 'Сырники со сметаной');
    });

    test('AppSettings persists colorizeMarks toggle and interface options', () {
      const custom = AppSettings(
        themePreset: ThemePresetId.light,
        colorizeMarks: false,
        colorizeAverages: false,
        showUnitWeight: true,
        compactCards: true,
        fontScale: 1.08,
        cardRadius: 24.0,
        showNavLabels: false,
      );
      final restored = AppSettings.fromJson(custom.toJson());
      expect(restored.themePreset, ThemePresetId.light);
      expect(restored.colorizeMarks, isFalse);
      expect(restored.colorizeAverages, isFalse);
      expect(restored.showUnitWeight, isTrue);
      expect(restored.compactCards, isTrue);
      expect(restored.fontScale, 1.08);
      expect(restored.cardRadius, 24.0);
      expect(restored.showNavLabels, isFalse);
    });
  });

  group('Session security & offline cache helpers', () {
    test('isTrustedMeshUri permits only https://mos.ru and https://*.mos.ru', () {
      expect(
        MeshApiClient.isTrustedMeshUri(
          Uri.parse('https://school.mos.ru/api/family/web/v1/profile'),
        ),
        isTrue,
      );
      expect(
        MeshApiClient.isTrustedMeshUri(
          Uri.parse('https://dnevnik.mos.ru/ej/attachments/file.pdf'),
        ),
        isTrue,
      );
      expect(
        MeshApiClient.isTrustedMeshUri(Uri.parse('https://mos.ru/')),
        isTrue,
      );
      // Reject plaintext HTTP even on school.mos.ru
      expect(
        MeshApiClient.isTrustedMeshUri(
          Uri.parse('http://school.mos.ru/api/family/web/v1/profile'),
        ),
        isFalse,
      );
      // Reject lookalike / suffix-spoofed / external domains
      expect(
        MeshApiClient.isTrustedMeshUri(Uri.parse('https://evilmos.ru/')),
        isFalse,
      );
      expect(
        MeshApiClient.isTrustedMeshUri(
          Uri.parse('https://school.mos.ru.attacker.example/file.pdf'),
        ),
        isFalse,
      );
      expect(
        MeshApiClient.isTrustedMeshUri(
          Uri.parse('https://cdn.example.org/attachment.pdf'),
        ),
        isFalse,
      );
    });

    test('AuthSession strips tracker cookies and redacts token in toString()', () {
      final session = AuthSession.parseFromCookies({
        'https://school.mos.ru':
            'aupd_token=super_secret_jwt_token_1234567890; '
                'profile_id=42; _ym_uid=99999; _ga=GA1.2.3; tmr_lvid=abc',
      });
      expect(session, isNotNull);
      expect(session!.cookieHeader, contains('aupd_token='));
      expect(session.cookieHeader, isNot(contains('_ym_uid')));
      expect(session.cookieHeader, isNot(contains('_ga')));
      expect(session.cookieHeader, isNot(contains('tmr_lvid')));
      expect(session.toString(), isNot(contains('super_secret_jwt_token')));
    });

    test('offline cache timestamp & privacy settings serialize cleanly', () {
      final formatted = MeshDateUtils.formatActualAsOf(
        DateTime(2026, 11, 17, 14, 5),
      );
      expect(formatted, '17 ноября 2026 в 14:05');

      const s = AppSettings(offlineCacheEnabled: false, hideInRecents: true);
      final restored = AppSettings.fromJson(s.toJson());
      expect(restored.offlineCacheEnabled, isFalse);
      expect(restored.hideInRecents, isTrue);
    });
  });
}

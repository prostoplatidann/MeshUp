import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Storage extends SettingsService {
  @override
  Future<AuthSession?> loadSession() async =>
      const AuthSession(token: 'fixture', personGuid: 'fixture', studentId: 1);
}

class _Calendar extends MeshApiClient {
  bool offline = false;
  bool failedHomework = false;
  @override
  Future<List<HomeworkItem>> fetchHomeworks(AuthSession session,
      {required int studentId,
      required String from,
      required String to}) async {
    if (failedHomework) throw Exception('offline');
    return [
      HomeworkItem(
          id: 'a',
          subjectName: 'Урок',
          dueDate: to,
          description: 'Прочитать рассказ')
    ];
  }

  @override
  Future<LessonItem> fetchLessonDetails(AuthSession session, LessonItem base,
      {required int studentId,
      required String personGuid,
      bool loadLrs = true}) async {
    return base.copyWith(homeworkText: 'Из карточки');
  }

  @override
  Future<List<LessonItem>> fetchEvents(AuthSession session,
      {required String personGuid,
      required String beginDate,
      required String endDate}) async {
    if (offline) throw Exception('offline');
    final first = DateTime.parse(beginDate);
    expect(DateTime.parse(endDate).difference(first).inDays, 6);
    return MeshApiClient.parseEventsPayload([
      for (final date in [beginDate, endDate, endDate])
        {
          'id': date,
          'subject_name': 'Урок',
          'start_at': '${date}T10:00:00',
          'finish_at': '${date}T10:45:00'
        },
    ], fallbackDate: beginDate);
  }
}

class _Controller extends AppController {
  _Controller(_Calendar api) : super(storage: _Storage(), api: api);
  @override
  Future<void> refreshAll({bool skipProfileReload = false}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('background job loads calendar and homework without starting the UI',
      () async {
    SharedPreferences.setMockInitialValues({});
    const session =
        AuthSession(token: 'fixture', studentId: 1, personGuid: 'fixture');
    var failTasks = false;
    final client = MockClient((req) async {
      final q = req.url.queryParameters;
      final date = q['begin_date'] ?? q['from'];
      final calendar = req.url.path.endsWith('/events');
      if (!calendar && failTasks) return http.Response('', 503);
      final data = calendar
          ? {
              'response': [
                {
                  'id': '18',
                  'subject_name': 'Geometry',
                  'start_at': '${date}T10:00:00',
                  'finish_at': '${date}T10:45:00'
                }
              ]
            }
          : {
              'payload': [
                {
                  'lesson_id': 18,
                  'date_prepared_for': date,
                  'subject_name': 'Geometry',
                  'homework': 'Task 12'
                }
              ]
            };
      return http.Response(jsonEncode(data), 200,
          headers: {'content-type': 'application/json'});
    });
    final result = await AppController.backgroundWatchSchedule(session, client);
    expect(result!['days'].length, 7);
    expect(result['days'].first['lessons'].single['homework'], 'Task 12');
    failTasks = true;
    expect(await AppController.backgroundWatchSchedule(session, client), isNull);
    failTasks = false;
    SharedPreferences.setMockInitialValues(
        {'meshup.accountErase.pending.v1': true});
    expect(
        await AppController.backgroundWatchSchedule(session, client), isNull);
    expect(
        await AppController.backgroundWatchSchedule(
            const AuthSession(token: ''), client),
        isNull);
  });
  test('cold diary fetches seven days and rejects failed refresh', () async {
    SharedPreferences.setMockInitialValues({});
    final api = _Calendar();
    final ctrl = _Controller(api);
    await ctrl.init();
    final result = await ctrl.prepareWatchSchedule();
    final days = result!['days'] as List;
    expect(days.length, 7);
    expect(days.first['lessons'].single['endTime'], '10:45');
    expect(days.last['lessons'].single['time'], '10:00');
    expect(days.last['lessons'].single['homework'], 'Прочитать рассказ');
    expect(days.first['lessons'].single['homework'], isNull);
    api.failedHomework = true;
    final fallback = await ctrl.prepareWatchSchedule();
    expect(fallback!['homeworkPartial'], true);
    expect(fallback['days'].last['lessons'].single['homework'], 'Из карточки');
    api.offline = true;
    expect(await ctrl.prepareWatchSchedule(), isNull);
  });
}

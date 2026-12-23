import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/auth_session.dart';
import 'package:meshup_app/core/models/mesh_models.dart';
import 'package:meshup_app/core/models/schedule_freshness.dart';
import 'package:meshup_app/core/services/mesh_api_client.dart';
import 'package:meshup_app/core/services/settings_service.dart';
import 'package:meshup_app/features/frog_guide/companion/diary_signals.dart';
import 'package:meshup_app/features/frog_guide/companion/events.dart';
import 'package:meshup_app/state/app_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

final monday = DateTime(2026, 1, 5);
Map<String, dynamic> row(int id,
        {String day = '2026-01-05',
        String start = '10:00',
        String end = '10:45',
        bool canceled = false,
        bool replacement = false,
        String source = 'PLAN'}) =>
    {
      'id': id,
      'source_id': id,
      'source': source,
      'subject_name': 'fixture',
      'start_at': '${day}T$start:00',
      'finish_at': '${day}T$end:00',
      'cancelled': canceled,
      'replaced': replacement,
    };
List<LessonItem> parse(List<Map<String, dynamic>> data) =>
    MeshApiClient.parseEventsPayload(data, fallbackDate: '2026-01-05');

class _Store extends SettingsService {
  @override
  Future<AuthSession?> loadSession() async => const AuthSession(
      token: 'fixture', profileId: 1, personGuid: 'fixture', studentId: 2);
}

class _Api extends MeshApiClient {
  List<Map<String, dynamic>> data = [
    row(1),
    row(2, start: '11:00', end: '11:45')
  ];
  bool fail = false;
  @override
  Future<List<LessonItem>> fetchEvents(AuthSession session,
      {required String personGuid,
      required String beginDate,
      required String endDate}) async {
    if (fail) throw Exception('fixture offline');
    return parse(data);
  }

  @override
  Future<Map<String, List<MealComplex>>> fetchMealsMenu(AuthSession session,
          {required String personGuid,
          required String from,
          required String to}) async =>
      {};
}

class _Controller extends AppController {
  _Controller(_Api api) : super(storage: _Store(), api: api);
  @override
  ChildAccount get activeChild => const ChildAccount(
      id: 2, contingentGuid: 'fixture', firstName: 'fixture', lastName: '');
  @override
  Future<void> refreshAll({bool skipProfileReload = false}) async {}
  @override
  Future<void> prefetchDayLessonDetails(String isoDate) async {}
  @override
  Future<void> syncWatchCache() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('raw PLAN provenance is explicit and never survives cache serialization',
      () {
    final official = parse([row(1)]).single;
    expect(official.officialTimetableEvidence, isTrue);
    final restored = LessonItem.fromJson(official.toJson());
    expect(restored.officialTimetableEvidence, isFalse);
    final ambiguous = row(1)..remove('source');
    expect(parse([ambiguous]).single.officialTimetableEvidence, isFalse);
    final noDate = row(1)
      ..remove('start_at')
      ..remove('finish_at')
      ..['begin_time'] = '10:00'
      ..['end_time'] = '10:45';
    expect(parse([noDate]).single.officialTimetableEvidence, isFalse);
  });
  test(
      'same official identities detect explicit cancellation, replacement and movement; sort/extras do not',
      () {
    final f = ScheduleFreshness();
    void commit(List<Map<String, dynamic>> rows) =>
        f.commit(f.begin(), monday, parse(rows));
    final a = row(1), b = row(2, start: '11:00', end: '11:45');
    commit([a, b]);
    final first = f.stamp(monday, 0)!;
    expect(first.changed, isFalse);
    commit([b, a, row(9, source: 'EC')]);
    final second = f.stamp(monday, 0)!;
    expect(second.changed, isFalse);
    expect(second.previousRevision, first.revision);
    commit([row(1, canceled: true), b]);
    expect(f.stamp(monday, 0)!.changed, isTrue);
    commit([
      row(1, canceled: true),
      row(2, start: '11:00', end: '11:45', replacement: true)
    ]);
    expect(f.stamp(monday, 0)!.changed, isTrue);
    commit([
      row(1, canceled: true, day: '2026-01-06'),
      row(2, start: '11:00', end: '11:45', replacement: true)
    ]);
    expect(f.stamp(monday, 0)!.changed, isTrue);
    expect(f.stamp(monday.add(const Duration(days: 1)), 0)!.changed, isTrue);
  });
  test(
      'partial, anonymous, invalid, empty, cache, stale and owner invalidation fail quiet',
      () {
    final f = ScheduleFreshness();
    void commit(List<Map<String, dynamic>> rows) =>
        f.commit(f.begin(), monday, parse(rows));
    final a = row(1), b = row(2, start: '11:00', end: '11:45');
    commit([a, b]);
    commit([row(1, canceled: true)]); // missing stable ID, not certain
    expect(f.stamp(monday, 0)!.changed, isFalse);
    commit([a, b]);
    expect(f.stamp(monday, 0)!.changed, isFalse);
    commit([row(1), row(1, canceled: true)]);
    expect(f.stamp(monday, 0), isNull);
    commit([]);
    expect(f.stamp(monday, 0), isNull);
    commit([row(0)]);
    expect(f.stamp(monday, 0), isNull);
    commit([row(1, start: '26:00')]);
    expect(f.stamp(monday, 0), isNull);
    f.commit(f.begin(), monday, [
      LessonItem.fromJson(parse([a]).single.toJson())
    ]);
    expect(f.stamp(monday, 0), isNull);
    commit([a, b]);
    final stale = f.begin();
    commit([row(1, canceled: true), b]);
    f.commit(stale, monday, parse([a, b]));
    expect(f.stamp(monday, 0), isNull);
    commit([a, b]);
    f.invalidate();
    expect(f.stamp(monday, 0), isNull);
    commit([row(1, canceled: true), b]);
    expect(f.stamp(monday, 0)!.changed, isFalse);
  });
  test(
      'actual loadWeek successful commit drives one reaction; local sort, date, error and demo do not',
      () async {
    SharedPreferences.setMockInitialValues({});
    const native = MethodChannel('ru.meshup/native');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        native,
        (c) async => switch (c.method) {
              'hasAppPin' ||
              'areNotificationsEnabled' ||
              'isBiometricAvailable' =>
                false,
              'deleteSecureSession' ||
              'saveSecureSession' ||
              'clearDiaryCache' ||
              'clearCookies' ||
              'clearPrivatePins' ||
              'setSecureScreen' =>
                true,
              _ => null,
            });
    addTearDown(() => messenger.setMockMethodCallHandler(native, null));
    final api = _Api(), c = _Controller(api);
    addTearDown(c.dispose);
    await c.init();
    await c.selectDate(monday);
    final tracker = FrogEventTracker();
    FrogCue cue() =>
        tracker.observe(readFrogObservation(c, FrogPlace.schedule)).cue;
    expect(c.freshScheduleStamp(monday), isNotNull);
    expect(cue(), isNot(FrogCue.scheduleChanged));
    api.data = [row(1, canceled: true), row(2, start: '11:00', end: '11:45')];
    await c.loadWeek(monday, force: true);
    expect(cue(), FrogCue.scheduleChanged);
    expect(cue(), isNot(FrogCue.scheduleChanged));
    // Local sort or cached view: no successful revision.
    final previous = c.freshScheduleStamp(monday);
    await c.setDayOrder(c.dayOrderOwner, '2026-01-05', ['2', '1']);
    expect(c.freshScheduleStamp(monday), previous);
    expect(cue(), isNot(FrogCue.scheduleChanged));
    await c.selectDate(monday.add(const Duration(days: 1)));
    await c.selectDate(monday);
    expect(cue(), isNot(FrogCue.scheduleChanged));
    api.fail = true;
    await c.loadWeek(monday, force: true);
    expect(cue(), FrogCue.unavailable);
    api.fail = false;
    api.data = [
      row(1, canceled: true, replacement: true),
      row(2, start: '11:00', end: '11:45')
    ];
    await c.loadWeek(monday, force: true);
    expect(cue(), isNot(FrogCue.scheduleChanged));
    await c.enterDemoMode();
    expect(c.freshScheduleStamp(c.selectedDate), isNull);
    expect(cue(), isNot(FrogCue.scheduleChanged));
  });
}

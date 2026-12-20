import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/models/olympiad_models.dart';
import 'package:meshup_app/core/models/app_settings.dart';
import 'package:meshup_app/core/services/olympiad_sync.dart';
import 'package:meshup_app/features/olympiad_library/planner_options.dart';

OlympiadsSnapshot sample(double? mark, {bool finished = false}) =>
    OlympiadsSnapshot(syncedAtMs: 1, myContests: const [
      OlympiadContestItem(
          contestId: '101',
          contestName: 'Тур',
          isMyContest: true,
          startAt: '2026-01-03',
          finishAt: '2026-01-04',
          statusCode: 'PUBLISHED_FINAL_RESULTS')
    ], cachedDetails: {
      '101': OlympiadContestDetail(
          contestId: '101',
          contestName: 'Тур',
          result: mark == null
              ? null
              : OlympiadResultModel(
                  resultId: '1',
                  contestId: '101',
                  finalResult: finished,
                  score: OlympiadScoreBreakdown(mark: mark, markScale: 50)))
    });
void main() {
  test('registered tour outside catalog needs verified participation', () {
    const snapshot = OlympiadsSnapshot(cachedDetails: {
      '100': OlympiadContestDetail(
        contestId: '100',
        contestName: 'Group',
        registrations: [
          OlympiadContestItem(
              contestId: '101', contestName: 'Tour', startAt: '2026-01-03'),
        ],
      ),
    });
    final now = DateTime(2026, 12, 18);
    expect(scoreRefreshQueue(snapshot, now), contains('101'));
    expect(snapshot.buildUnifiedResults(now: now), isEmpty);
    final verified = snapshot.withCachedDetail(OlympiadContestDetail(
      contestId: '101',
      contestName: 'Tour',
      startAt: '2026-01-03',
      finishAt: '2026-01-04',
      result: sample(7).cachedDetails['101']!.result,
    ));
    expect(verified.buildUnifiedResults(now: now).single.score, 7);
  });
  test('Duplicate portfolio rows cannot send repeated alerts',(){
    const snapshot=OlympiadsSnapshot(syncedAtMs:1,portfolioEvents:[
      PortfolioOlympiadEvent(id:'one',name:'A',contestId:'101',score:4),
      PortfolioOlympiadEvent(id:'two',name:'B',contestId:'101',score:7),
    ]);
    expect(snapshot.buildUnifiedResults(),hasLength(2));
    expect(scoreChanges(snapshot,snapshot,2,{}),0);
  });
  test('Browsing other cards retains the early score',(){
    var state=sample(0);
    for(var i=0;i<35;i++){
      state=state.withCachedDetail(OlympiadContestDetail(contestId:'x$i',contestName:'A',loadedAtMs:i+1));
    }
    expect(state.cachedDetails['101']?.result?.score?.mark,0);
    expect(state.cachedDetails.length,30);
  });
  test('Initial archive, unchanged and disabled results stay silent', () {
    expect(scoreChanges(const OlympiadsSnapshot(), sample(5), 2, {}), 0);
    expect(scoreChanges(sample(0), sample(0), 2, {}), 0);
    expect(scoreChanges(sample(null), sample(5), 0, {}), 0);
  });
  test('Zero is a valid first result and corrections are opt-in', () {
    expect(scoreChanges(sample(null), sample(0), 1, {}), 1);
    expect(scoreChanges(sample(0), sample(1), 1, {}), 0);
    expect(scoreChanges(sample(0), sample(1), 2, {}), 1);
    expect(scoreChanges(sample(0), sample(1), 3, {}), 0);
    expect(scoreChanges(sample(0), sample(1), 3, {'101'}), 1);
  });
  test('A watched tour sends one first-score alert even in off mode', () {
    const watched = {'101'};
    expect(scoreChanges(sample(null), sample(0), 0, {}, watched: watched), 1);
    expect(scoreChanges(sample(0), sample(4), 0, {}, watched: watched), 0);
    expect(scoreChanges(sample(null), sample(0), 0, {}, watched: {'102'}), 0);
    expect(scoreChanges(sample(null), sample(0), 2, {}, watched: watched), 1);
    final settings = const AppSettings(olympiadScoreWatchKeys: ['profile:101']);
    expect(AppSettings.fromJson(settings.toJson()).olympiadScoreWatchKeys,
        ['profile:101']);
  });

  test('Revisit empty and preliminary cards until final', () {
    final now = DateTime(2026, 1, 7);
    expect(scoreRefreshQueue(sample(null), now), ['101']);
    expect(scoreRefreshQueue(sample(0), now), ['101']);
    expect(scoreRefreshQueue(sample(4, finished: true), now), isEmpty);
  });
  test('Alert preferences round trip and invalid settings fail closed', () {
    for (final mode in [0, 1, 2, 3]) {
      final s = const AppSettings().copyWith(olympiadScoreAlerts: mode);
      expect(AppSettings.fromJson(s.toJson()).olympiadScoreAlerts, mode);
    }
    expect(
        AppSettings.fromJson({'olympiadScoreAlerts': '3'}).olympiadScoreAlerts,
        0);
  });
  test('Deadline order includes today and skips closed registration', () {
    final list = [
      for (final date in ['2026-01-20', '2026-01-01', '2026-01-02'])
        TrackedOlympiad(
            id: date,
            title: date,
            dateIso: '2026-01-25',
            registrationDeadlineIso: date)
    ];
    expect(
        registrationDeadlines(list, DateTime(2026, 1, 2, 16)).map((t) => t.id),
        ['2026-01-02', '2026-01-20']);
  });
}

import '../models/olympiad_models.dart';

/// Bounded refresh. Revisit unfinished results even after a successful lookup
/// with no score. Rotate older candidates by age of the last successful read.
List<String> scoreRefreshQueue(OlympiadsSnapshot snapshot, DateTime now) {
  // Registered sibling tours are lookup candidates only. A registration
  // alone must never create a result or count as participation.
  final pool = {
    for (final detail in snapshot.cachedDetails.values)
      for (final item in detail.registrations) item.contestId: item,
    for (final item in snapshot.allMeshContests) item.contestId: item,
  };
  final registered = {
    for (final detail in snapshot.cachedDetails.values)
      for (final item in detail.registrations) item.contestId,
  };
  final candidates = pool.values.where((c) {
    final detail = snapshot.cachedDetails[c.contestId];
    if (!c.isMeshContest ||
        (detail?.result?.finalResult == true &&
            detail?.result?.score?.mark != null)) return false;
    final date = OlympiadParsing.tryParseTimestamp(
        c.finishAt.isEmpty ? c.startAt : c.finishAt);
    if (date != null && date.isAfter(now)) return false;
    if (c.isMyContest || registered.contains(c.contestId) ||
        detail?.participant?.didParticipate == true)
      return true;
    final grade = snapshot.dictionaries.studentParallelId;
    if (grade.isNotEmpty &&
        c.parallelIds.isNotEmpty &&
        !c.parallelIds.contains(grade)) return false;
    return c.isPendingResults ||
        (date != null && now.difference(date).inDays <= 90);
  }).toList();
  int age(OlympiadContestItem item) =>
      snapshot.cachedDetails[item.contestId]?.loadedAtMs ?? 0;
  candidates.sort((a, b) {
    final priorityA = (a.isMyContest || registered.contains(a.contestId)) &&
        now.millisecondsSinceEpoch - age(a) >= 300000;
    final priorityB = (b.isMyContest || registered.contains(b.contestId)) &&
        now.millisecondsSinceEpoch - age(b) >= 300000;
    if(priorityA!=priorityB){return priorityA ? -1 : 1;}
    final ageOrder = age(a).compareTo(age(b));
    if (ageOrder != 0) return ageOrder;
    if (a.isMyContest != b.isMyContest) return a.isMyContest ? -1 : 1;
    return b.startAt.compareTo(a.startAt);
  });
  final ids = <String>{};
  // Reserve one rotating slot even if several earlier requests keep failing.
  if(candidates.length>4){
    ids.add(candidates[(now.millisecondsSinceEpoch ~/ 300000)%candidates.length].contestId);
  }
  for (final c in candidates.take(4)) {
    ids.add(c.contestId);
  }
  for (final event in snapshot.portfolioEvents) {
    if (ids.length >= 6) break;
    final id = event.contestId;
    if (OlympiadParsing.isSafePathSegmentId(id) &&
        snapshot.cachedDetails[id]?.result?.finalResult != true) ids.add(id);
  }
  for (final c in candidates) {
    if (ids.length >= 6) break;
    ids.add(c.contestId);
  }
  return ids.toList();
}

/// 0 off, 1 first score, 2 first and corrections, 3 tracked only.
/// Treat the initial sync as baseline, including results with zero points.
int scoreChanges(OlympiadsSnapshot before, OlympiadsSnapshot after, int mode,
    Set<String> tracked, {Set<String> watched = const {}}) {
  if (before.syncedAtMs == 0 && watched.isEmpty) return 0;
  Map<String,Set<double>> scores(OlympiadsSnapshot snapshot) {
    final values=<String,Set<double>>{};
    for(final r in snapshot.buildUnifiedResults()){
      final id=r.contestId;
      if (id.isEmpty || r.score == null) continue;
      (values[id]??=<double>{}).add(r.score!);
    }
    return values;
  }
  final old=scores(before);
  return scores(after).entries.where((e){
    final prior=old[e.key];
    final global = before.syncedAtMs != 0 &&
        (mode == 1 || mode == 2 || (mode == 3 && tracked.contains(e.key)));
    if (prior == null) return global || watched.contains(e.key);
    return global && mode != 1 && !prior.containsAll(e.value);
  }).length;
}

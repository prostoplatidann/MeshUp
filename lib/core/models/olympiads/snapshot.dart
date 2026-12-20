part of '../olympiad_models.dart';

class OlympiadsSnapshot {
  final List<OlympiadContestItem> myContests;
  final List<OlympiadContestItem> catalogContests;
  final List<OlympiadContestItem> calendarOlympiads;
  final List<PortfolioOlympiadEvent> portfolioEvents;
  final List<PortfolioOlympiadReward> portfolioRewards;
  final List<OlympiadRegulatoryDoc> regulatoryDocs;
  final OlympiadDictionaries dictionaries;
  final Map<String, OlympiadContestDetail> cachedDetails;
  final int catalogTotal;
  final int catalogPage;
  final int syncedAtMs;
  final bool contestsAvailable;
  final bool portfolioAvailable;

  const OlympiadsSnapshot({
    this.myContests = const [],
    this.catalogContests = const [],
    this.calendarOlympiads = const [],
    this.portfolioEvents = const [],
    this.portfolioRewards = const [],
    this.regulatoryDocs = const [],
    this.dictionaries = const OlympiadDictionaries(),
    this.cachedDetails = const {},
    this.catalogTotal = 0,
    this.catalogPage = 0,
    this.syncedAtMs = 0,
    this.contestsAvailable = false,
    this.portfolioAvailable = false,
  });

  DateTime? get syncedAt =>
      syncedAtMs > 0 ? DateTime.fromMillisecondsSinceEpoch(syncedAtMs) : null;

  bool get hasAnyData =>
      myContests.isNotEmpty ||
      catalogContests.isNotEmpty ||
      calendarOlympiads.isNotEmpty ||
      portfolioEvents.isNotEmpty ||
      portfolioRewards.isNotEmpty;

  List<OlympiadRegulatoryDoc> get effectiveDocs =>
      regulatoryDocs.isNotEmpty ? regulatoryDocs : OlympiadRegulatoryDoc.defaults;

  /// All known MESH contests deduplicated by `contestId` (preserving `isMyContest`).
  List<OlympiadContestItem> get allMeshContests {
    final map = <String, OlympiadContestItem>{};
    final myIds = <String>{
      for (final c in myContests) c.contestId,
      for (final e in portfolioEvents)
        if (e.contestId.isNotEmpty) e.contestId,
      for (final d in cachedDetails.values)
        if (d.result != null || (d.participant?.didParticipate ?? false))
          d.contestId,
    };

    // A verified result can belong to a tour outside the catalog pages.
    for (final c in [
      ...myContests,
      ...catalogContests,
      for (final d in cachedDetails.values)
        if ((d.result != null || d.participant?.didParticipate == true) &&
            OlympiadParsing.isSafePathSegmentId(d.contestId))
          OlympiadContestItem(
            contestId: d.contestId,
            contestName: d.contestName,
            startAt: d.startAt,
            finishAt: d.finishAt,
            stageCode: d.stageCode,
            subjectIds: d.subjectIds,
            parallelIds: d.parallelIds,
            statusCode: d.statusCode,
            isMyContest: true,
          ),
    ]) {
      final existing = map[c.contestId];
      final mine = c.isMyContest || myIds.contains(c.contestId);
      if (existing == null) {
        map[c.contestId] = mine ? c.copyWith(isMyContest: true) : c;
      } else if (mine && !existing.isMyContest) {
        map[c.contestId] = existing.copyWith(isMyContest: true);
      }
    }
    return map.values.toList();
  }

  List<OlympiadContestItem> ongoingContests({DateTime? now}) {
    final current = now ?? DateTime.now();
    final seenIds = <String>{};
    final seenNames = <String>{};
    final out = <OlympiadContestItem>[];

    for (final c in [...allMeshContests, ...calendarOlympiads]) {
      if (c.liveState(now: current) != OlympiadLiveState.ongoing) continue;
      if (!seenIds.add(c.contestId)) continue;
      final normName = c.contestName.trim().toLowerCase();
      if (c.source == 'calendar' && seenNames.contains(normName)) continue;
      seenNames.add(normName);
      out.add(c);
    }

    out.sort((a, b) {
      // Student's own contests first, then soonest closing date.
      if (a.isMyContest != b.isMyContest) return a.isMyContest ? -1 : 1;
      final fa = a.finishAt.isNotEmpty ? a.finishAt : '9999';
      final fb = b.finishAt.isNotEmpty ? b.finishAt : '9999';
      return fa.compareTo(fb);
    });
    return out;
  }

  List<OlympiadContestItem> upcomingContests({DateTime? now}) {
    final current = now ?? DateTime.now();
    final studentPar = dictionaries.studentParallelId;
    final seenIds = <String>{};
    final seenNames = <String>{};
    final out = <OlympiadContestItem>[];

    for (final c in [...myContests, ...calendarOlympiads, ...allMeshContests]) {
      if (c.liveState(now: current) != OlympiadLiveState.upcoming) continue;
      if (!seenIds.add(c.contestId)) continue;
      final normName = c.contestName.trim().toLowerCase();
      if (c.source == 'calendar' && seenNames.contains(normName)) continue;
      // Filter general catalog to student's parallel when known.
      if (!c.isMyContest &&
          c.source == 'constuweb' &&
          studentPar.isNotEmpty &&
          c.parallelIds.isNotEmpty &&
          !c.parallelIds.contains(studentPar)) {
        continue;
      }
      seenNames.add(normName);
      out.add(c);
    }

    out.sort((a, b) {
      final sa = a.startAt.isNotEmpty ? a.startAt : '9999';
      final sb = b.startAt.isNotEmpty ? b.startAt : '9999';
      return sa.compareTo(sb);
    });
    return out;
  }

  /// Joins `studentportfolioweb` rewards with olympiad events via `entityId`/`entityIds[]`.
  List<LinkedOlympiadReward> get linkedRewards {
    final eventById = <String, PortfolioOlympiadEvent>{
      for (final e in portfolioEvents) e.id: e,
    };
    final out = <LinkedOlympiadReward>[];
    for (final r in portfolioRewards) {
      PortfolioOlympiadEvent? matched;
      for (final eid in r.entityIds) {
        final ev = eventById[eid];
        if (ev != null) {
          matched = ev;
          break;
        }
      }
      // Keep rewards bound to an olympiad event, from МЭШ Олимпиады (18), or explicitly mentioning olympiad.
      final blob =
          '${r.name} ${r.sourceName} ${r.description} ${r.rewardTypeName}'
              .toLowerCase()
              .replaceAll('ё', 'е');
      final isOlympiadReward = matched != null ||
          r.sourceId == 18 ||
          blob.contains('олимпиад') ||
          blob.contains('всош') ||
          blob.contains('мош');
      if (!isOlympiadReward) continue;
      out.add(LinkedOlympiadReward(reward: r, event: matched));
    }

    out.sort((a, b) => b.dateIso.compareTo(a.dateIso));
    return out;
  }

  int get diplomaCount =>
      linkedRewards.where((r) => r.reward.isHighAward).length;

  /// Builds unified, deduplicated student olympiad results list across
  /// `constuweb` (live review status + task breakdown) and `studentportfolioweb` (all years + multi-tour scores).
  List<UnifiedOlympiadResult> buildUnifiedResults({DateTime? now}) {
    final current = now ?? DateTime.now();
    final contestById = <String, OlympiadContestItem>{
      for (final c in allMeshContests) c.contestId: c,
    };

    // Best reward per event id (prefer winner > awardee > commendation > participant).
    int rankPriority(RewardRankKind k) {
      switch (k) {
        case RewardRankKind.winner:
          return 4;
        case RewardRankKind.awardee:
          return 3;
        case RewardRankKind.commendation:
          return 2;
        case RewardRankKind.participant:
          return 1;
        case RewardRankKind.other:
          return 0;
      }
    }

    final rewardByEventId = <String, PortfolioOlympiadReward>{};
    for (final r in portfolioRewards) {
      for (final eid in r.entityIds) {
        final prev = rewardByEventId[eid];
        if (prev == null ||
            rankPriority(r.rankKind) > rankPriority(prev.rankKind)) {
          rewardByEventId[eid] = r;
        }
      }
    }

    final usedContestIds = <String>{};
    final results = <UnifiedOlympiadResult>[];

    // 1. Portfolio events (enriched with `constuweb` contest & resultModel when `contestId` matches).
    for (final ev in portfolioEvents) {
      final contest = ev.contestId.isNotEmpty ? contestById[ev.contestId] : null;
      final detail =
          ev.contestId.isNotEmpty ? cachedDetails[ev.contestId] : null;
      final meshRes = detail?.result;
      final reward = rewardByEventId[ev.id];
      if (ev.contestId.isNotEmpty) usedContestIds.add(ev.contestId);

      final statusCode = detail?.statusCode.isNotEmpty == true
          ? detail!.statusCode
          : (contest?.statusCode ?? 'PUBLISHED_FINAL_RESULTS');
      final pending = OlympiadParsing.isPendingResultsCode(statusCode);
      final statusLabel = OlympiadParsing.formatStatusLabel(
        statusCode,
        OlympiadLiveState.finished,
      );

      var badge = '';
      RewardRankKind? kind;
      if (meshRes != null && meshRes.rewardLabel(dictionaries).isNotEmpty) {
        badge = meshRes.rewardLabel(dictionaries);
        if (meshRes.isWinner) {
          kind = RewardRankKind.winner;
        } else if (meshRes.isAwardee) {
          kind = RewardRankKind.awardee;
        } else if (meshRes.isCommendation) {
          kind = RewardRankKind.commendation;
        } else {
          kind = RewardRankKind.participant;
        }
      } else if (reward != null) {
        badge = reward.badgeLabel;
        kind = reward.rankKind;
      }

      final scoreVal = meshRes?.score?.mark ?? ev.effectiveScore;
      final maxVal = meshRes?.score?.markScale ?? ev.effectiveMaxScore;
      final scoreStr = meshRes?.score?.scoreLabel.isNotEmpty == true
          ? meshRes!.score!.scoreLabel
          : ev.scoreLabel;

      final subject = ev.primarySubject.isNotEmpty
          ? ev.primarySubject
          : (contest?.primarySubject(dictionaries) ?? '');
      final stage = ev.stageEvent.isNotEmpty
          ? ev.stageEvent
          : (contest?.stageLabel(dictionaries) ?? '');
      final level = ev.levelOlympiad.isNotEmpty
          ? ev.levelOlympiad
          : (detail != null ? dictionaries.levelLabel(detail.levelCode) : '');

      results.add(
        UnifiedOlympiadResult(
          key: 'pf_${ev.id}',
          title: ev.name,
          subject: subject,
          stage: stage,
          level: level,
          parallelLabel: ev.parallelLabel.isNotEmpty
              ? ev.parallelLabel
              : (contest?.parallelsLabel(dictionaries) ?? ''),
          dateIso: ev.effectiveDateIso.isNotEmpty
              ? ev.effectiveDateIso
              : MeshDateUtils.normalizeIsoDate(contest?.startAt ?? ''),
          academicYear: ev.academicYear.isNotEmpty
              ? ev.academicYear
              : (contest?.academicYear ?? ''),
          scoreLabel: scoreStr,
          score: scoreVal,
          maxScore: maxVal,
          statusCode: statusCode,
          statusLabel: statusLabel,
          isPendingReview: pending,
          rewardBadge: badge,
          rewardKind: kind,
          contestId: ev.contestId,
          contest: contest,
          meshResult: meshRes,
          portfolioEvent: ev,
          linkedReward: reward,
        ),
      );
    }

    // 2. MESH contests where student participated or results are under review (not yet in portfolio).
    for (final c in allMeshContests) {
      if (usedContestIds.contains(c.contestId)) continue;
      final detail = cachedDetails[c.contestId];
      final meshRes = detail?.result;
      final didTake = c.isMyContest ||
          meshRes != null ||
          (detail?.participant?.passingState.toUpperCase() == 'FINISHED_TEST');
      if (!didTake) continue;
      final state = c.liveState(now: current);
      if (state == OlympiadLiveState.upcoming) continue;
      if (state == OlympiadLiveState.ongoing && meshRes == null) continue;

      final statusCode = detail?.statusCode.isNotEmpty == true
          ? detail!.statusCode
          : c.statusCode;
      final pending = OlympiadParsing.isPendingResultsCode(statusCode);
      final statusLabel = OlympiadParsing.formatStatusLabel(statusCode, state);

      var badge = '';
      RewardRankKind? kind;
      if (meshRes != null) {
        badge = meshRes.rewardLabel(dictionaries);
        if (meshRes.isWinner) {
          kind = RewardRankKind.winner;
        } else if (meshRes.isAwardee) {
          kind = RewardRankKind.awardee;
        } else if (meshRes.isCommendation) {
          kind = RewardRankKind.commendation;
        } else if (badge.isNotEmpty) {
          kind = RewardRankKind.participant;
        }
      }

      results.add(
        UnifiedOlympiadResult(
          key: 'mc_${c.contestId}',
          title: c.contestName,
          subject: c.primarySubject(dictionaries),
          stage: c.stageLabel(dictionaries),
          level:
              detail != null ? dictionaries.levelLabel(detail.levelCode) : '',
          parallelLabel: c.parallelsLabel(dictionaries),
          dateIso: MeshDateUtils.normalizeIsoDate(
            meshRes?.startedAt.isNotEmpty == true
                ? meshRes!.startedAt
                : c.startAt,
          ),
          academicYear: c.academicYear,
          scoreLabel: meshRes?.score?.scoreLabel ?? '',
          score: meshRes?.score?.mark,
          maxScore: meshRes?.score?.markScale,
          statusCode: statusCode,
          statusLabel: statusLabel,
          isPendingReview: pending,
          rewardBadge: badge,
          rewardKind: kind,
          contestId: c.contestId,
          contest: c,
          meshResult: meshRes,
        ),
      );
    }

    results.sort((a, b) {
      final aWeb = a.portfolioEvent?.isWebResult ?? false;
      final bWeb = b.portfolioEvent?.isWebResult ?? false;
      if (aWeb != bWeb) return aWeb ? -1 : 1;
      // A score already visible in MESH must not be buried by old pending tours.
      final byDate = b.dateIso.compareTo(a.dateIso);
      if (byDate != 0) return byDate;
      if ((a.score == null) != (b.score == null)) return a.score == null ? 1 : -1;
      return a.key.compareTo(b.key);
    });
    return results;
  }

  OlympiadsSnapshot withCachedDetail(OlympiadContestDetail detail) {
    final next = Map<String, OlympiadContestDetail>.from(cachedDetails);
    next[detail.contestId] = detail;
    // Keep the score baseline when browsing unrelated cards. Evict ungraded
    // details first so a cache miss does not become a new score notification.
    if (next.length > 30) {
      final sorted = next.entries.toList()
        ..sort((a,b){
          final gradedA=a.value.result?.score?.mark!=null;
          final gradedB=b.value.result?.score?.mark!=null;
          if(gradedA!=gradedB) return gradedA ? -1 : 1;
          return b.value.loadedAtMs.compareTo(a.value.loadedAtMs);
        });
      next
        ..clear()
        ..addEntries(sorted.where((e)=>e.value.result?.score?.mark!=null))
        ..addEntries(sorted.take(30));
    }
    return copyWith(cachedDetails: next);
  }

  OlympiadsSnapshot copyWith({
    List<OlympiadContestItem>? myContests,
    List<OlympiadContestItem>? catalogContests,
    List<OlympiadContestItem>? calendarOlympiads,
    List<PortfolioOlympiadEvent>? portfolioEvents,
    List<PortfolioOlympiadReward>? portfolioRewards,
    List<OlympiadRegulatoryDoc>? regulatoryDocs,
    OlympiadDictionaries? dictionaries,
    Map<String, OlympiadContestDetail>? cachedDetails,
    int? catalogTotal,
    int? catalogPage,
    int? syncedAtMs,
    bool? contestsAvailable,
    bool? portfolioAvailable,
  }) {
    return OlympiadsSnapshot(
      myContests: myContests ?? this.myContests,
      catalogContests: catalogContests ?? this.catalogContests,
      calendarOlympiads: calendarOlympiads ?? this.calendarOlympiads,
      portfolioEvents: portfolioEvents ?? this.portfolioEvents,
      portfolioRewards: portfolioRewards ?? this.portfolioRewards,
      regulatoryDocs: regulatoryDocs ?? this.regulatoryDocs,
      dictionaries: dictionaries ?? this.dictionaries,
      cachedDetails: cachedDetails ?? this.cachedDetails,
      catalogTotal: catalogTotal ?? this.catalogTotal,
      catalogPage: catalogPage ?? this.catalogPage,
      syncedAtMs: syncedAtMs ?? this.syncedAtMs,
      contestsAvailable: contestsAvailable ?? this.contestsAvailable,
      portfolioAvailable: portfolioAvailable ?? this.portfolioAvailable,
    );
  }

  Map<String, dynamic> toJson() => {
        'myContests': myContests.map((e) => e.toJson()).toList(),
        'catalogContests': catalogContests.map((e) => e.toJson()).toList(),
        'calendarOlympiads': calendarOlympiads.map((e) => e.toJson()).toList(),
        'portfolioEvents': portfolioEvents.map((e) => e.toJson()).toList(),
        'portfolioRewards': portfolioRewards.map((e) => e.toJson()).toList(),
        'regulatoryDocs': regulatoryDocs.map((e) => e.toJson()).toList(),
        'dictionaries': dictionaries.toJson(),
        'cachedDetails': cachedDetails.map((k, v) => MapEntry(k, v.toJson())),
        'catalogTotal': catalogTotal,
        'catalogPage': catalogPage,
        'syncedAtMs': syncedAtMs,
        'contestsAvailable': contestsAvailable,
        'portfolioAvailable': portfolioAvailable,
      };

  factory OlympiadsSnapshot.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OlympiadsSnapshot();
    List<T> readList<T>(String key, T Function(Map<String, dynamic>) parse) {
      final raw = json[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => parse(Map<String, dynamic>.from(m)))
          .toList();
    }

    final details = <String, OlympiadContestDetail>{};
    if (json['cachedDetails'] is Map) {
      (json['cachedDetails'] as Map).forEach((k, v) {
        if (v is Map) {
          final d =
              OlympiadContestDetail.fromApiJson(Map<String, dynamic>.from(v));
          if (d.contestId.isNotEmpty) details[k.toString()] = d;
        }
      });
    }

    return OlympiadsSnapshot(
      myContests: readList(
        'myContests',
        (m) => OlympiadContestItem.fromJson(m, isMyContest: true),
      ),
      catalogContests: readList('catalogContests', OlympiadContestItem.fromJson),
      calendarOlympiads:
          readList('calendarOlympiads', OlympiadContestItem.fromJson),
      portfolioEvents:
          readList('portfolioEvents', PortfolioOlympiadEvent.fromJson),
      portfolioRewards:
          readList('portfolioRewards', PortfolioOlympiadReward.fromJson),
      regulatoryDocs:
          readList('regulatoryDocs', OlympiadRegulatoryDoc.fromJson),
      dictionaries: json['dictionaries'] is Map
          ? OlympiadDictionaries.fromJson(
              Map<String, dynamic>.from(json['dictionaries'] as Map),
            )
          : const OlympiadDictionaries(),
      cachedDetails: details,
      catalogTotal: OlympiadParsing.tryInt(json['catalogTotal']) ?? 0,
      catalogPage: OlympiadParsing.tryInt(json['catalogPage']) ??
          (json['catalogContests'] is List && (json['catalogContests'] as List).isNotEmpty
              ? ((json['catalogContests'] as List).length - 1) ~/ 10
              : 0),
      syncedAtMs: OlympiadParsing.tryInt(json['syncedAtMs']) ?? 0,
      contestsAvailable: json['contestsAvailable'] == true,
      portfolioAvailable: json['portfolioAvailable'] == true,
    );
  }
}

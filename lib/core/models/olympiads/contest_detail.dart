part of '../olympiad_models.dart';

class OlympiadContestDetail {
  final String contestId;
  final String contestName;
  final String statusCode;
  final String startAt;
  final String finishAt;
  final List<String> parallelIds;
  final bool teamContest;
  final String address;
  final List<String> subjectIds;
  final String stageCode;
  final String levelCode;
  final bool resultUnavailable;
  final List<OlympiadContestItem> registrations;
  final String organizer;
  final String registrationFrom;
  final String registrationTo;
  final String duration;
  final String regulation;
  final String recommendation;
  final String entryCode;
  final String launchUrl;
  final String coverage;
  final String groupId;
  final String descriptionRaw;
  final List<String> testContestUrls;
  final Map<String,List<int>> trialGrades;
  final OlympiadAppealConfig? appealConfig;
  final OlympiadParticipantInfo? participant;
  final OlympiadResultModel? result;
  final int loadedAtMs;

  const OlympiadContestDetail({
    required this.contestId,
    required this.contestName,
    this.statusCode = '',
    this.startAt = '',
    this.finishAt = '',
    this.parallelIds = const [],
    this.teamContest = false,
    this.address = '',
    this.subjectIds = const [],
    this.stageCode = '',
    this.levelCode = '',
    this.resultUnavailable = false,
    this.registrations = const [],
    this.organizer = '',
    this.registrationFrom = '',
    this.registrationTo = '',
    this.duration = '',
    this.regulation = '',
    this.recommendation = '',
    this.entryCode = '',
    this.launchUrl = '',
    this.coverage = '',
    this.groupId = '',
    this.descriptionRaw = '',
    this.testContestUrls = const [],
    this.trialGrades=const {},
    this.appealConfig,
    this.participant,
    this.result,
    this.loadedAtMs = 0,
  });

  DraftJsContent get parsedDescription => DraftJsContent.parse(descriptionRaw);

  OlympiadLiveState liveState({DateTime? now}) => OlympiadParsing.classifyState(
        startAt: startAt,
        finishAt: finishAt,
        statusCode: statusCode,
        now: now,
      );

  String statusLabel({DateTime? now}) => OlympiadParsing.formatStatusLabel(
        statusCode,
        liveState(now: now),
      );

  String get aboutWebUrl =>
      OlympiadParsing.isSafePathSegmentId(contestId)
          ? 'https://school.mos.ru/contests/$contestId/about'
          : '';

  String get resultWebUrl =>
      OlympiadParsing.isSafePathSegmentId(contestId)
          ? 'https://school.mos.ru/contests/$contestId/result'
          : '';

  factory OlympiadContestDetail.fromApiJson(
    Map<String, dynamic> json, {
    OlympiadParticipantInfo? participant,
    OlympiadResultModel? result,
    Map<String, dynamic>? appealResponse,
    int? loadedAtMs,
  }) {
    List<String> readIds(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .map(OlympiadParsing.cleanStr)
          .where((s) => s.isNotEmpty)
          .toList();
    }

    final partInfo = json['participationInfo'] is Map
        ? Map<String, dynamic>.from(json['participationInfo'] as Map)
        : const <String, dynamic>{};
    final commonInfo = json['commonInfo'] is Map
        ? Map<String, dynamic>.from(json['commonInfo'] as Map)
        : const <String, dynamic>{};
    final addInfo = json['additionalInfo'] is Map
        ? Map<String, dynamic>.from(json['additionalInfo'] as Map)
        : const <String, dynamic>{};
    final rawAppeal = json['appealConfig'] is Map
        ? Map<String, dynamic>.from(json['appealConfig'] as Map)
        : null;

    final rawTests =
        (addInfo['testContests'] ?? json['testContestUrls']) as List? ??
            const [];
    final testUrls = <String>[];
    final trialGrades=<String,List<int>>{};
    for (final entry in rawTests) {
      final rawUrl = entry is Map
          ? OlympiadParsing.cleanStr(entry['url'] ?? entry['link'])
          : OlympiadParsing.cleanStr(entry);
      final safe =
          OlympiadParsing.sanitizeHttpUrl(rawUrl, allowBareDomain: true);
      if (safe.isNotEmpty && !testUrls.contains(safe)) {
        testUrls.add(safe);
        // Read only metadata of this test entry. Contest-wide parallelIds are not task grades.
        if(entry is Map){
          final grades=PracticeGrade.numbers(entry['grades']??entry['classNumber']??entry['classLevel']);
          trialGrades[safe]=grades.isNotEmpty?grades:PracticeGrade.explicitCaption(OlympiadParsing.cleanStr(entry['title']??entry['name']));
        } else if(json['trialGrades'] is Map) {trialGrades[safe]=PracticeGrade.numbers(json['trialGrades'][safe]);}

      }
    }

    final appeal = (rawAppeal != null || appealResponse != null)
        ? OlympiadAppealConfig.fromJson(
            rawAppeal ?? const {},
            appealResponse: appealResponse,
          )
        : null;

    final cid = OlympiadParsing.cleanStr(json['contestId'] ?? json['id']);
    final cachedParticipant = participant ??
        (json['participant'] is Map
            ? OlympiadParticipantInfo.fromJson(
                Map<String, dynamic>.from(json['participant'] as Map),
              )
            : null);
    final cachedResult = result ??
        (json['result'] is Map
            ? OlympiadResultModel.fromJson(
                Map<String, dynamic>.from(json['result'] as Map),
                fallbackContestId: cid,
              )
            : null);

    return OlympiadContestDetail(
      contestId: cid,
      contestName: OlympiadParsing.cleanStr(json['contestName'] ?? json['name']),
      statusCode: OlympiadParsing.cleanStr(json['statusCode']),
      startAt: OlympiadParsing.cleanStr(partInfo['startAt'] ?? json['startAt']),
      finishAt:
          OlympiadParsing.cleanStr(partInfo['finishAt'] ?? json['finishAt']),
      parallelIds: readIds(partInfo['parallelIds'] ?? json['parallelIds']),
      teamContest:
          partInfo['teamContest'] == true || json['teamContest'] == true,
      address: OlympiadParsing.cleanStr(partInfo['address'] ?? json['address']),
      subjectIds: readIds(commonInfo['subjectIds'] ?? json['subjectIds']),
      stageCode: OlympiadParsing.cleanStr(
          commonInfo['stageCode'] ?? json['stageCode']),
      levelCode: OlympiadParsing.cleanStr(
          commonInfo['levelCode'] ?? json['levelCode']),
      resultUnavailable: json['resultUnavailable'] == true,
      registrations: [
        if (json['registrations'] is List)
          for (final r in (json['registrations'] as List).whereType<Map>())
            OlympiadContestItem.fromJson(Map<String, dynamic>.from(r),
                isMyContest: true)
      ],
      organizer: OlympiadParsing.cleanStr(
          commonInfo['organizerName'] ?? json['organizer']),
      registrationFrom: OlympiadParsing.cleanStr(
          partInfo['registrationStartAt'] ?? json['registrationFrom']),
      registrationTo: OlympiadParsing.cleanStr(
          partInfo['registrationFinishAt'] ?? json['registrationTo']),
      duration: OlympiadParsing.cleanStr(
          partInfo['durationMinutes'] ?? json['duration']),
      regulation: OlympiadParsing.cleanStr(
          addInfo['regulations'] ?? json['regulation']),
      recommendation: OlympiadParsing.cleanStr(json['recommendation']),
      entryCode: OlympiadParsing.cleanStr(
          partInfo['participationCode'] ?? json['entryCode']),
      launchUrl:
          OlympiadParsing.cleanStr(partInfo['launchUrl'] ?? json['launchUrl']),
      coverage:
          OlympiadParsing.cleanStr(json['coverageLabel'] ?? json['coverage']),
      groupId:
          OlympiadParsing.cleanStr(commonInfo['groupId'] ?? json['groupId']),
      descriptionRaw: OlympiadParsing.cleanStr(
        addInfo['contestDescription'] ?? json['descriptionRaw'],
      ),
      testContestUrls: testUrls,
      trialGrades:trialGrades,
      appealConfig: (appeal != null && appeal.hasAnyInfo) ? appeal : null,
      participant: cachedParticipant,
      result: cachedResult,
      loadedAtMs: loadedAtMs ??
          OlympiadParsing.tryInt(json['loadedAtMs']) ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toJson() => {
        'contestId': contestId,
        'contestName': contestName,
        'statusCode': statusCode,
        'startAt': startAt,
        'finishAt': finishAt,
        'parallelIds': parallelIds,
        'teamContest': teamContest,
        'address': address,
        'subjectIds': subjectIds,
        'stageCode': stageCode,
        'levelCode': levelCode,
        'resultUnavailable': resultUnavailable,
        'registrations': registrations.map((r) => r.toJson()).toList(),
        'organizer': organizer,
        'registrationFrom': registrationFrom,
        'registrationTo': registrationTo,
        'duration': duration,
        'regulation': regulation,
        'recommendation': recommendation,
        // Entry codes and short-lived launch links are never written to disk.
        'coverage': coverage,
        'groupId': groupId,
        'descriptionRaw': descriptionRaw,
        'testContestUrls': testContestUrls,
        'trialGrades':trialGrades,
        if (appealConfig != null) 'appealConfig': appealConfig!.toJson(),
        if (participant != null) 'participant': participant!.toJson(),
        if (result != null) 'result': result!.toJson(),
        'loadedAtMs': loadedAtMs,
      };
}

class OlympiadFileRef {
  final String id;
  final String name;
  final String url;

  const OlympiadFileRef({
    required this.id,
    required this.name,
    required this.url,
  });

  factory OlympiadFileRef.fromJson(Map<String, dynamic> json) {
    final rawUrl = OlympiadParsing.cleanStr(
      json['url'] ?? json['link'] ?? json['downloadUrl'] ?? json['fileUrl'],
    );
    return OlympiadFileRef(
      id: OlympiadParsing.cleanStr(json['id'] ?? json['fileId']),
      name: OlympiadParsing.cleanStr(
        json['name'] ?? json['fileName'] ?? json['title'] ?? 'Документ',
      ),
      url: OlympiadParsing.sanitizeHttpUrl(rawUrl),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
      };

  static List<OlympiadFileRef> parseList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => OlympiadFileRef.fromJson(Map<String, dynamic>.from(m)))
        .where((f) => f.url.isNotEmpty)
        .toList();
  }
}

/// Per-tour score entry from `studentportfolioweb` (`events/list -> olympiadResult[]`).
/// `olympiadTypeCode`: `1` = итоговый результат, `2` = теоретический тур, `3` = практический тур.
class OlympiadSubScore {
  final String contestScoreId;
  final int olympiadTypeCode;
  final String nameContest;
  final double? contestScore;
  final double? maxContestScore;

  const OlympiadSubScore({
    this.contestScoreId = '',
    required this.olympiadTypeCode,
    this.nameContest = '',
    this.contestScore,
    this.maxContestScore,
  });

  bool get isTotal => olympiadTypeCode == 1;

  String get tourLabel {
    if (nameContest.isNotEmpty) return nameContest;
    switch (olympiadTypeCode) {
      case 1:
        return 'Итоговый результат';
      case 2:
        return 'Теоретический тур';
      case 3:
        return 'Практический тур';
      default:
        return 'Тур';
    }
  }

  String get shortTourLabel {
    switch (olympiadTypeCode) {
      case 1:
        return 'Итог';
      case 2:
        return 'Теория';
      case 3:
        return 'Практика';
      default:
        return nameContest.isNotEmpty ? nameContest : 'Тур';
    }
  }

  String get scoreLabel =>
      OlympiadParsing.formatScorePair(contestScore, maxContestScore);

  factory OlympiadSubScore.fromJson(Map<String, dynamic> json) {
    return OlympiadSubScore(
      contestScoreId: OlympiadParsing.cleanStr(json['contestScoreId']),
      olympiadTypeCode: OlympiadParsing.tryInt(json['olympiadTypeCode']) ?? 0,
      nameContest: OlympiadParsing.cleanStr(json['nameContest']),
      contestScore: OlympiadParsing.tryDouble(json['contestScore']),
      maxContestScore: OlympiadParsing.tryDouble(json['maxContestScore']),
    );
  }

  Map<String, dynamic> toJson() => {
        'contestScoreId': contestScoreId,
        'olympiadTypeCode': olympiadTypeCode,
        'nameContest': nameContest,
        if (contestScore != null) 'contestScore': contestScore,
        if (maxContestScore != null) 'maxContestScore': maxContestScore,
      };
}

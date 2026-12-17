part of '../olympiad_models.dart';

class OlympiadScoreBreakdown {
  final double? mark;
  final double? markScale;
  final int totalCount;
  final int passedCount;
  final int partialPassedCount;
  final int wrongCount;

  const OlympiadScoreBreakdown({
    this.mark,
    this.markScale,
    this.totalCount = 0,
    this.passedCount = 0,
    this.partialPassedCount = 0,
    this.wrongCount = 0,
  });

  String get scoreLabel => OlympiadParsing.formatScorePair(mark, markScale);

  double? get scorePercent {
    if (mark == null || markScale == null || markScale! <= 0) return null;
    return (mark! / markScale!).clamp(0.0, 1.0);
  }

  int get effectiveTotalTasks {
    final sum = passedCount + partialPassedCount + wrongCount;
    return totalCount >= sum ? totalCount : sum;
  }

  int get unansweredCount {
    final diff =
        totalCount - (passedCount + partialPassedCount + wrongCount);
    return diff > 0 ? diff : 0;
  }

  bool get hasTaskBreakdown => effectiveTotalTasks > 0;

  factory OlympiadScoreBreakdown.fromJson(Map<String, dynamic> json) {
    return OlympiadScoreBreakdown(
      mark: OlympiadParsing.tryDouble(json['mark'] ?? json['score']),
      markScale: OlympiadParsing.tryDouble(json['markScale'] ?? json['maxScore']),
      totalCount: OlympiadParsing.tryInt(json['totalCount']) ?? 0,
      passedCount: OlympiadParsing.tryInt(json['passedCount']) ?? 0,
      partialPassedCount:
          OlympiadParsing.tryInt(json['partialPassedCount']) ?? 0,
      wrongCount: OlympiadParsing.tryInt(json['wrongCount']) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        if (mark != null) 'mark': mark,
        if (markScale != null) 'markScale': markScale,
        'totalCount': totalCount,
        'passedCount': passedCount,
        'partialPassedCount': partialPassedCount,
        'wrongCount': wrongCount,
      };
}

/// Per-task scores are optional; aggregate counters do not identify individual tasks.
class OlympiadTaskScore {
  final String title;
  final double? points, maximum;
  final String status;
  const OlympiadTaskScore(this.title, this.points, this.maximum, this.status);
  factory OlympiadTaskScore.fromJson(Map json, int number) {
    final earned = OlympiadParsing.tryDouble(json['mark'] ?? json['score']);
    final max =
        OlympiadParsing.tryDouble(json['markScale'] ?? json['maxScore']);
    final code = OlympiadParsing.cleanStr(json['status']).toUpperCase();
    final state = switch (code) {
      'PASSED' || 'CORRECT' => 'Верно',
      'PARTIAL' || 'PARTIALLY_CORRECT' => 'Частично',
      'WRONG' || 'INCORRECT' => 'Неверно',
      _ => earned == null || max == null || max <= 0
          ? ''
          : earned >= max
              ? 'Верно'
              : earned > 0
                  ? 'Частично'
                  : 'Неверно',
    };
    return OlympiadTaskScore(
        OlympiadParsing.cleanStr(json['name'] ?? 'Задание $number'),
        earned,
        max,
        state);
  }
  Map<String, dynamic> toJson() => {
        'name': title,
        'score': points,
        'maxScore': maximum,
        'status': {
          'Верно': 'CORRECT',
          'Частично': 'PARTIAL',
          'Неверно': 'WRONG'
        }[status]
      };
}

class OlympiadResultModel {
  final String resultId;
  final String contestId;
  final String participantId;
  final String startedAt;
  final String finishedAt;
  final bool? success;
  final int? rank;
  final bool finalResult;
  final String detailsUrl;
  final OlympiadScoreBreakdown? score;
  final String rewardCode;
  final String rewardName;
  final String participationStatusCode;
  final String participationStatusName;
  final String participationJustification;
  final List<OlympiadTaskScore> tasks;
  final bool inPortfolio;

  const OlympiadResultModel({
    required this.resultId,
    this.contestId = '',
    this.participantId = '',
    this.startedAt = '',
    this.finishedAt = '',
    this.success,
    this.rank,
    this.finalResult = false,
    this.detailsUrl = '',
    this.score,
    this.rewardCode = '',
    this.rewardName = '',
    this.participationStatusCode = '',
    this.participationStatusName = '',
    this.participationJustification = '',
    this.inPortfolio = false,
    this.tasks = const [],
  });

  bool get isWinner => rewardCode.toUpperCase() == 'WINNER';
  bool get isAwardee => rewardCode.toUpperCase() == 'AWARDEE';
  bool get isCommendation => rewardCode.toUpperCase() == 'HONOURABLE_MENTION';
  bool get isHighAward => isWinner || isAwardee || isCommendation;

  String rewardLabel(OlympiadDictionaries dict) {
    final code = rewardCode.trim().toUpperCase();
    if (code == 'NOT_ASSIGNED') return '';
    if (code.isNotEmpty) {
      final mapped = dict.rewardLabel(code);
      if (mapped.isNotEmpty && mapped != 'Без статуса') return mapped;
    }
    return rewardName;
  }

  String participationLabel(OlympiadDictionaries dict) {
    if (participationStatusName.isNotEmpty) return participationStatusName;
    return dict.participationStatusLabel(participationStatusCode);
  }

  int? get durationMinutes {
    final s = OlympiadParsing.tryParseTimestamp(startedAt);
    final f = OlympiadParsing.tryParseTimestamp(finishedAt);
    if (s == null || f == null || !f.isAfter(s)) return null;
    final mins = f.difference(s).inMinutes;
    return mins > 0 && mins <= 1440 ? mins : null;
  }

  static OlympiadResultModel? fromApiPayload(
    dynamic decoded, {
    String contestId = '',
  }) {
    if (decoded is! Map) return null;
    if (decoded['hasResult'] == false) return null;
    final inner = decoded['resultModel'] is Map
        ? Map<String, dynamic>.from(decoded['resultModel'] as Map)
        : (decoded.containsKey('resultId') || decoded.containsKey('score')
            ? Map<String, dynamic>.from(decoded)
            : null);
    if (inner == null) return null;
    return OlympiadResultModel.fromJson(inner, fallbackContestId: contestId);
  }

  factory OlympiadResultModel.fromJson(
    Map<String, dynamic> json, {
    String fallbackContestId = '',
  }) {
    var rewardCode = '';
    var rewardName = '';
    final rawReward = json['reward'];
    if (rawReward is Map) {
      rewardCode = OlympiadParsing.cleanStr(rawReward['code'] ?? rawReward['id']);
      rewardName = OlympiadParsing.cleanStr(rawReward['name'] ?? rawReward['fullName']);
    } else if (rawReward != null) {
      rewardCode = OlympiadParsing.cleanStr(rawReward);
    }
    if (rewardCode.isEmpty) {
      rewardCode = OlympiadParsing.cleanStr(json['rewardCode']);
    }
    if (rewardName.isEmpty) {
      rewardName = OlympiadParsing.cleanStr(json['rewardName']);
    }

    var pCode = '';
    var pName = '';
    var pJust = '';
    final rawPStatus = json['participationStatus'];
    if (rawPStatus is Map) {
      pCode = OlympiadParsing.cleanStr(rawPStatus['code'] ?? rawPStatus['id']);
      pName = OlympiadParsing.cleanStr(rawPStatus['name']);
      pJust = OlympiadParsing.cleanStr(rawPStatus['justification']);
    } else if (rawPStatus != null) {
      pCode = OlympiadParsing.cleanStr(rawPStatus);
    }
    if (pCode.isEmpty) {
      pCode = OlympiadParsing.cleanStr(json['participationStatusCode']);
    }
    if (pName.isEmpty) {
      pName = OlympiadParsing.cleanStr(json['participationStatusName']);
    }
    if (pJust.isEmpty) {
      pJust = OlympiadParsing.cleanStr(json['participationJustification']);
    }

    final score = json['score'] is Map
        ? OlympiadScoreBreakdown.fromJson(
            Map<String, dynamic>.from(json['score'] as Map),
          )
        : null;

    final rawDetails = OlympiadParsing.cleanStr(json['detailsUrl']);
    final safeDetails = OlympiadParsing.sanitizeHttpUrl(rawDetails);

    final tasks = json['tasks'] ?? json['taskResults'];
    return OlympiadResultModel(
      tasks: [
        if (tasks is List)
          for (final (i, task) in tasks.whereType<Map>().indexed)
            OlympiadTaskScore.fromJson(task, i + 1)
      ],
      resultId: OlympiadParsing.cleanStr(json['resultId'] ?? json['id']),
      contestId: OlympiadParsing.cleanStr(json['contestId']).isNotEmpty
          ? OlympiadParsing.cleanStr(json['contestId'])
          : fallbackContestId,
      participantId: OlympiadParsing.cleanStr(json['participantId']),
      startedAt: OlympiadParsing.cleanStr(json['startedAt']),
      finishedAt: OlympiadParsing.cleanStr(json['finishedAt']),
      success: json['success'] is bool ? json['success'] as bool : null,
      rank: OlympiadParsing.tryInt(json['rank']),
      finalResult: json['finalResult'] == true,
      detailsUrl: safeDetails,
      score: score,
      rewardCode: rewardCode,
      rewardName: rewardName,
      participationStatusCode: pCode,
      participationStatusName: pName,
      participationJustification: pJust,
      inPortfolio: json['inPortfolio'] == true || json['portfolioInfo'] != null,
    );
  }

  Map<String, dynamic> toJson() => {
        'resultId': resultId,
        'contestId': contestId,
        'participantId': participantId,
        'startedAt': startedAt,
        'finishedAt': finishedAt,
        if (success != null) 'success': success,
        if (rank != null) 'rank': rank,
        'finalResult': finalResult,
        'detailsUrl': detailsUrl,
        if (score != null) 'score': score!.toJson(),
        'rewardCode': rewardCode,
        'rewardName': rewardName,
        'participationStatusCode': participationStatusCode,
        'participationStatusName': participationStatusName,
        'participationJustification': participationJustification,
        'inPortfolio': inPortfolio,
        'tasks': tasks.map((t) => t.toJson()).toList(),
      };
}

class OlympiadParticipantInfo {
  final String id;
  final String registeredAt;
  final String passingState;
  final String participationStatusCode;
  final String participationStatusName;
  final bool covered;
  final String orgName;
  final String resultsPublicationInfoCode;
  final String checkResultsLink;

  const OlympiadParticipantInfo({
    this.id = '',
    this.registeredAt = '',
    this.passingState = '',
    this.participationStatusCode = '',
    this.participationStatusName = '',
    this.covered = false,
    this.orgName = '',
    this.resultsPublicationInfoCode = '',
    this.checkResultsLink = '',
  });

  bool get didParticipate {
    final s = passingState.trim().toUpperCase();
    return s == 'FINISHED_TEST' ||
        s == 'FINISHED' ||
        s == 'STARTED' ||
        s == 'IN_PROGRESS' ||
        s == 'REGISTERED' ||
        registeredAt.isNotEmpty;
  }

  String get passingStateLabel {
    switch (passingState.trim().toUpperCase()) {
      case 'FINISHED_TEST':
      case 'FINISHED':
        return 'Работа сдана';
      case 'STARTED':
      case 'IN_PROGRESS':
        return 'Выполняется';
      case 'REGISTERED':
        return 'Вы зарегистрированы';
      case 'UNREGISTERED':
        return resultsPublicationInfoCode.toUpperCase() ==
                'CONTEST_FINISHED_RESULTS_NOT_EXIST'
            ? 'Вы не участвовали'
            : 'Регистрация не пройдена';
      default:
        if (resultsPublicationInfoCode.toUpperCase() ==
            'CONTEST_FINISHED_RESULTS_NOT_EXIST') {
          return 'Результаты отсутствуют';
        }
        return '';
    }
  }

  factory OlympiadParticipantInfo.fromJson(Map<String, dynamic> json) {
    var pCode = '';
    var pName = '';
    final rawStatus = json['participationStatus'];
    if (rawStatus is Map) {
      pCode = OlympiadParsing.cleanStr(rawStatus['code'] ?? rawStatus['id']);
      pName = OlympiadParsing.cleanStr(rawStatus['name']);
    } else if (rawStatus != null) {
      pCode = OlympiadParsing.cleanStr(rawStatus);
    }
    final personal = json['personalInfo'] is Map
        ? Map<String, dynamic>.from(json['personalInfo'] as Map)
        : null;
    final org = OlympiadParsing.cleanStr(
      json['orgName'] ?? personal?['orgName'],
    );
    final checkLink = OlympiadParsing.sanitizeHttpUrl(
      OlympiadParsing.cleanStr(json['checkResultsLink']),
      allowBareDomain: true,
    );
    return OlympiadParticipantInfo(
      id: OlympiadParsing.cleanStr(json['id']),
      registeredAt: OlympiadParsing.cleanStr(json['registeredAt']),
      passingState: OlympiadParsing.cleanStr(json['passingState']),
      participationStatusCode: pCode.isNotEmpty
          ? pCode
          : OlympiadParsing.cleanStr(json['participationStatusCode']),
      participationStatusName: pName.isNotEmpty
          ? pName
          : OlympiadParsing.cleanStr(json['participationStatusName']),
      covered: json['covered'] == true,
      orgName: org,
      resultsPublicationInfoCode:
          OlympiadParsing.cleanStr(json['resultsPublicationInfoCode']),
      checkResultsLink: checkLink,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'registeredAt': registeredAt,
        'passingState': passingState,
        'participationStatusCode': participationStatusCode,
        'participationStatusName': participationStatusName,
        'covered': covered,
        'orgName': orgName,
        'resultsPublicationInfoCode': resultsPublicationInfoCode,
        'checkResultsLink': checkResultsLink,
      };
}

class OlympiadAppealConfig {
  final String applicationDeadline;
  final String conclusionDeadline;
  final String applicationDeadlineDate;
  final bool hasSubmittedAppeal;
  final String appealStatus;
  final String statement, conclusion;

  const OlympiadAppealConfig({
    this.applicationDeadline = '',
    this.conclusionDeadline = '',
    this.applicationDeadlineDate = '',
    this.hasSubmittedAppeal = false,
    this.appealStatus = '',
    this.statement = '',
    this.conclusion = '',
  });

  String get effectiveDeadline => applicationDeadlineDate.isNotEmpty
      ? applicationDeadlineDate
      : applicationDeadline;

  bool get hasAnyInfo =>
      effectiveDeadline.isNotEmpty ||
      conclusionDeadline.isNotEmpty ||
      statement.isNotEmpty ||
      conclusion.isNotEmpty ||
      hasSubmittedAppeal ||
      appealStatus.isNotEmpty;

  bool isAppealWindowOpen({DateTime? now}) {
    final dt = OlympiadParsing.tryParseTimestamp(effectiveDeadline);
    if (dt == null) return false;
    return (now ?? DateTime.now()).toLocal().isBefore(dt);
  }

  factory OlympiadAppealConfig.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? appealResponse,
  }) {
    var submitted = json['hasSubmittedAppeal'] == true;
    var status = OlympiadParsing.cleanStr(json['appealStatus']);
    if (appealResponse != null) {
      final rawSt = OlympiadParsing.cleanStr(
        appealResponse['appealSummaryStatus'] ??
            appealResponse['status'] ??
            appealResponse['statusName'] ??
            appealResponse['state'] ??
            appealResponse['appealStatus'],
      );
      if (appealResponse['hasAppeal'] == true ||
          OlympiadParsing.cleanStr(appealResponse['id']).isNotEmpty ||
          OlympiadParsing.cleanStr(appealResponse['appealId']).isNotEmpty) {
        submitted = true;
      }
      if (rawSt.isNotEmpty) status = rawSt;
    }

    final appeals = appealResponse?['appeals'];
    final messages = appeals is List ? appeals.whereType<Map>() : const <Map>[];
    String field(String key) => messages
        .map((a) => OlympiadParsing.cleanStr(a[key]))
        .where((s) => s.isNotEmpty)
        .join('\n');
    return OlympiadAppealConfig(
      statement: OlympiadParsing.cleanStr(
          appealResponse?['text'] ?? json['statement'] ?? field('text')),
      conclusion: OlympiadParsing.cleanStr(appealResponse?['conclusion'] ??
          json['conclusion'] ??
          field('conclusion')),
      applicationDeadline: OlympiadParsing.cleanStr(
        json['appealApplicationDeadline'] ?? json['applicationDeadline'],
      ),
      conclusionDeadline: OlympiadParsing.cleanStr(
        json['appealConclusionDeadline'] ?? json['conclusionDeadline'],
      ),
      applicationDeadlineDate: OlympiadParsing.cleanStr(
        json['appealApplicationDeadlineDate'] ??
            json['applicationDeadlineDate'],
      ),
      hasSubmittedAppeal: submitted,
      appealStatus: status,
    );
  }

  Map<String, dynamic> toJson() => {
        'applicationDeadline': applicationDeadline,
        'conclusionDeadline': conclusionDeadline,
        'applicationDeadlineDate': applicationDeadlineDate,
        'hasSubmittedAppeal': hasSubmittedAppeal,
        'appealStatus': appealStatus,
        'statement': statement,
        'conclusion': conclusion,
      };
}

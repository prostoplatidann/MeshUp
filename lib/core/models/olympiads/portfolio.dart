part of '../olympiad_models.dart';

class PortfolioOlympiadEvent {
  final String id;
  final bool importedWebScore;
  final String name;
  final String description;
  final int? sourceId;
  final String sourceName;
  final int? typeCode;
  final String categoryName;
  final String levelEvent;
  final String levelOlympiad;
  final String stageEvent;
  final String format;
  final String organizators;
  final String startDate;
  final String endDate;
  final String participatedFrom;
  final String participatedTo;
  final double? score;
  final double? maxScore;
  final String resultText;
  final String contestId;
  final String resultId;
  final String resultUrl;
  final String parallelLabel;
  final String participationStatus;
  final List<OlympiadSubScore> subScores;
  final List<String> subjects;
  final List<OlympiadFileRef> fileReferences;

  const PortfolioOlympiadEvent({
    required this.id,
    this.importedWebScore = false,
    required this.name,
    this.description = '',
    this.sourceId,
    this.sourceName = '',
    this.typeCode,
    this.categoryName = '',
    this.levelEvent = '',
    this.levelOlympiad = '',
    this.stageEvent = '',
    this.format = '',
    this.organizators = '',
    this.startDate = '',
    this.endDate = '',
    this.participatedFrom = '',
    this.participatedTo = '',
    this.score,
    this.maxScore,
    this.resultText = '',
    this.contestId = '',
    this.resultId = '',
    this.resultUrl = '',
    this.parallelLabel = '',
    this.participationStatus = '',
    this.subScores = const [],
    this.subjects = const [],
    this.fileReferences = const [],
  });

  bool get isWebResult => importedWebScore || id.startsWith('mesh-web:');

  bool matchesWebResult(PortfolioOlympiadEvent other) {
    if (id == other.id) return true;
    if (contestId.isNotEmpty && contestId == other.contestId) return true;
    String title(String value) => value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    return effectiveDateIso.isNotEmpty &&
        effectiveDateIso == other.effectiveDateIso &&
        title(name) == title(other.name);
  }

  String get effectiveDateRaw {
    if (participatedFrom.isNotEmpty) return participatedFrom;
    if (startDate.isNotEmpty) return startDate;
    if (participatedTo.isNotEmpty) return participatedTo;
    return endDate;
  }

  String get effectiveDateIso =>
      MeshDateUtils.normalizeIsoDate(effectiveDateRaw);

  String get academicYear =>
      MeshDateUtils.academicYearForIso(effectiveDateRaw);

  String get primarySubject {
    if (subjects.isNotEmpty) return subjects.first;
    return OlympiadParsing.inferSubjectFromTitle(name);
  }

  double? get effectiveScore {
    if (score != null) return score;
    for (final sub in subScores) {
      if (sub.isTotal && sub.contestScore != null) return sub.contestScore;
    }
    if (subScores.length == 1) return subScores.first.contestScore;
    return null;
  }

  double? get effectiveMaxScore {
    if (maxScore != null && maxScore! > 0) return maxScore;
    for (final sub in subScores) {
      if (sub.isTotal &&
          sub.maxContestScore != null &&
          sub.maxContestScore! > 0) {
        return sub.maxContestScore;
      }
    }
    if (subScores.length == 1) return subScores.first.maxContestScore;
    return null;
  }

  String get scoreLabel {
    final pair =
        OlympiadParsing.formatScorePair(effectiveScore, effectiveMaxScore);
    if (pair.isNotEmpty) return pair;
    return resultText;
  }

  /// Non-total sub-tour scores (e.g. theoretical + practical rounds).
  List<OlympiadSubScore> get tourBreakdown => subScores
      .where((s) => !s.isTotal && s.contestScore != null)
      .toList();

  static String _readCodedValue(dynamic raw) {
    if (raw is Map) {
      return OlympiadParsing.cleanStr(
        raw['value'] ?? raw['name'] ?? raw['title'] ?? raw['fullName'],
      );
    }
    return OlympiadParsing.cleanStr(raw);
  }

  factory PortfolioOlympiadEvent.fromJson(Map<String, dynamic> json) {
    final sourceMap = json['source'] is Map
        ? Map<String, dynamic>.from(json['source'] as Map)
        : null;
    final rawResult = json['result'];
    final numScore =
        OlympiadParsing.tryDouble(json['score']) ?? OlympiadParsing.tryDouble(rawResult);
    final resText = numScore == null ? _readCodedValue(rawResult) : '';

    final subs = <String>[];
    void collectSubjects(dynamic raw) {
      if (raw is! List) return;
      for (final item in raw) {
        final v = _readCodedValue(item);
        if (v.isNotEmpty && !subs.contains(v)) subs.add(v);
      }
    }

    collectSubjects(json['subjects']);
    collectSubjects(json['disciplines']);

    final rawSubScores =
        (json['olympiadResult'] ?? json['subScores']) as List? ?? const [];
    final subScores = rawSubScores
        .whereType<Map>()
        .map((m) => OlympiadSubScore.fromJson(Map<String, dynamic>.from(m)))
        .toList();

    final rawParallel = _readCodedValue(
      json['parallelLabel'] ?? json['parallelsCode'] ?? json['parallelId'],
    );
    final numPar = int.tryParse(rawParallel);
    final parLabel = (numPar != null && numPar >= 1 && numPar <= 11)
        ? '$numPar класс'
        : rawParallel;

    return PortfolioOlympiadEvent(
      id: OlympiadParsing.cleanStr(json['id']),
      name: OlympiadParsing.cleanStr(json['name'] ?? json['title']),
      description: OlympiadParsing.cleanStr(json['description']),
      sourceId: OlympiadParsing.tryInt(json['sourceId'] ?? sourceMap?['id']),
      sourceName: _readCodedValue(json['sourceName'] ?? sourceMap),
      typeCode: OlympiadParsing.tryInt(json['typeCode']),
      categoryName: _readCodedValue(json['categoryName'] ?? json['category']),
      levelEvent: _readCodedValue(json['levelEvent']),
      levelOlympiad: _readCodedValue(json['levelOlympiad']),
      stageEvent: _readCodedValue(json['stageEvent']),
      format: _readCodedValue(json['format']),
      organizators: _readCodedValue(json['organizators']),
      startDate: OlympiadParsing.cleanStr(json['startDate']),
      endDate: OlympiadParsing.cleanStr(json['endDate']),
      participatedFrom: OlympiadParsing.cleanStr(json['participatedFrom']),
      participatedTo: OlympiadParsing.cleanStr(json['participatedTo']),
      score: numScore,
      maxScore: OlympiadParsing.tryDouble(json['maxScore']),
      importedWebScore: json['importedWebScore'] == true,
      resultText: resText,
      contestId: OlympiadParsing.cleanStr(json['contestId']),
      resultId: OlympiadParsing.cleanStr(json['resultId']),
      resultUrl: OlympiadParsing.sanitizeHttpUrl(
        OlympiadParsing.cleanStr(json['resultUrl']),
        allowBareDomain: true,
      ),
      parallelLabel: parLabel,
      participationStatus: _readCodedValue(json['participationStatus']),
      subScores: subScores,
      subjects: subs,
      fileReferences: OlympiadFileRef.parseList(json['fileReferences']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        if (sourceId != null) 'sourceId': sourceId,
        'sourceName': sourceName,
        if (typeCode != null) 'typeCode': typeCode,
        'categoryName': categoryName,
        'levelEvent': levelEvent,
        'levelOlympiad': levelOlympiad,
        'stageEvent': stageEvent,
        'format': format,
        'organizators': organizators,
        'startDate': startDate,
        'endDate': endDate,
        'participatedFrom': participatedFrom,
        'participatedTo': participatedTo,
        if (score != null) 'score': score,
        if (maxScore != null) 'maxScore': maxScore,
        if (importedWebScore) 'importedWebScore': true,
        'resultText': resultText,
        'contestId': contestId,
        'resultId': resultId,
        'resultUrl': resultUrl,
        'parallelLabel': parallelLabel,
        'participationStatus': participationStatus,
        'subScores': subScores.map((e) => e.toJson()).toList(),
        'subjects': subjects,
        'fileReferences': fileReferences.map((e) => e.toJson()).toList(),
      };

  bool get isOlympiadRelevant {
    if (typeCode == 8) return true;
    if (sourceId == 18) return true;
    if (contestId.isNotEmpty || subScores.isNotEmpty) return true;
    if (levelOlympiad.isNotEmpty) return true;
    final blob =
        '${name.toLowerCase()} ${sourceName.toLowerCase()} ${categoryName.toLowerCase()}'
            .replaceAll('ё', 'е');
    return blob.contains('олимпиад') ||
        blob.contains('всош') ||
        blob.contains('мош') ||
        blob.contains('турнир') ||
        blob.contains('интеллектуальн') ||
        blob.contains('конкурс');
  }

  static List<PortfolioOlympiadEvent> parsePortfolioResponse(dynamic decoded) {
    final list = decoded is Map && decoded['data'] is List
        ? decoded['data'] as List
        : (decoded is List ? decoded : const []);
    final out = <PortfolioOlympiadEvent>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      if (map['isDelete'] == true) continue;
      final ev = PortfolioOlympiadEvent.fromJson(map);
      if (ev.id.isNotEmpty && ev.name.isNotEmpty && ev.isOlympiadRelevant) {
        out.add(ev);
      }
    }
    out.sort((a, b) => b.effectiveDateIso.compareTo(a.effectiveDateIso));
    return out;
  }
}

enum RewardRankKind {
  winner,
  awardee,
  commendation,
  participant,
  other,
}

class PortfolioOlympiadReward {
  final String id;
  final String name;
  final String date;
  final String statusReward;
  final String rewardTypeName;
  final String rewardNumber;
  final String description;
  final String levelReward;
  final String subjectName;
  final int? sourceId;
  final String sourceName;
  final String entityType;
  final List<String> entityIds;
  final List<OlympiadFileRef> fileReferences;

  const PortfolioOlympiadReward({
    required this.id,
    required this.name,
    this.date = '',
    this.statusReward = '',
    this.rewardTypeName = '',
    this.rewardNumber = '',
    this.description = '',
    this.levelReward = '',
    this.subjectName = '',
    this.sourceId,
    this.sourceName = '',
    this.entityType = '',
    this.entityIds = const [],
    this.fileReferences = const [],
  });

  String get dateIso => MeshDateUtils.normalizeIsoDate(date);
  String get academicYear => MeshDateUtils.academicYearForIso(date);

  RewardRankKind get rankKind {
    final blob = '$name $statusReward $rewardTypeName'
        .toLowerCase()
        .replaceAll('ё', 'е');
    if (blob.contains('победител') || blob.contains('winner')) {
      return RewardRankKind.winner;
    }
    if (blob.contains('призер') ||
        blob.contains('лауреат') ||
        blob.contains('дипломант') ||
        blob.contains('i степен') ||
        blob.contains('ii степен') ||
        blob.contains('iii степен') ||
        blob.contains('1 степен') ||
        blob.contains('2 степен') ||
        blob.contains('3 степен') ||
        blob.contains('awardee')) {
      return RewardRankKind.awardee;
    }
    if (blob.contains('похвальн') || blob.contains('грамот')) {
      return RewardRankKind.commendation;
    }
    if (blob.contains('участник') || blob.contains('participant')) {
      return RewardRankKind.participant;
    }
    return RewardRankKind.other;
  }

  /// True for diplomas (Победитель / Призёр / Похвальная грамота);
  /// false for generic mass participant certificates.
  bool get isHighAward {
    final k = rankKind;
    return k == RewardRankKind.winner ||
        k == RewardRankKind.awardee ||
        k == RewardRankKind.commendation;
  }

  String get badgeLabel {
    switch (rankKind) {
      case RewardRankKind.winner:
        return 'Победитель';
      case RewardRankKind.awardee:
        return 'Призёр';
      case RewardRankKind.commendation:
        return 'Похвальная грамота';
      case RewardRankKind.participant:
        return 'Участник';
      case RewardRankKind.other:
        return name.isNotEmpty ? name : rewardTypeName;
    }
  }

  bool linksToEvent(String eventId) =>
      eventId.isNotEmpty && entityIds.contains(eventId);

  factory PortfolioOlympiadReward.fromJson(Map<String, dynamic> json) {
    final sourceMap = json['source'] is Map
        ? Map<String, dynamic>.from(json['source'] as Map)
        : null;
    final ids = <String>[];
    final single = OlympiadParsing.cleanStr(json['entityId']);
    if (single.isNotEmpty) ids.add(single);
    final many = json['entityIds'];
    if (many is List) {
      for (final raw in many) {
        final s = OlympiadParsing.cleanStr(raw);
        if (s.isNotEmpty && !ids.contains(s)) ids.add(s);
      }
    }

    return PortfolioOlympiadReward(
      id: OlympiadParsing.cleanStr(json['id']),
      name: OlympiadParsing.cleanStr(json['name'] ?? json['title']),
      date: OlympiadParsing.cleanStr(json['date'] ?? json['createdAt']),
      statusReward: PortfolioOlympiadEvent._readCodedValue(json['statusReward']),
      rewardTypeName: PortfolioOlympiadEvent._readCodedValue(
        json['rewardTypeName'] ?? json['rewardType'],
      ),
      rewardNumber: OlympiadParsing.cleanStr(json['rewardNumber']),
      description: OlympiadParsing.cleanStr(json['description']),
      levelReward: PortfolioOlympiadEvent._readCodedValue(json['levelReward']),
      subjectName: PortfolioOlympiadEvent._readCodedValue(
        json['subjectName'] ?? json['subject'] ?? json['subjectCode'],
      ),
      sourceId: OlympiadParsing.tryInt(json['sourceId'] ?? sourceMap?['id']),
      sourceName: PortfolioOlympiadEvent._readCodedValue(
        json['sourceName'] ?? sourceMap,
      ),
      entityType: OlympiadParsing.cleanStr(json['entityType']),
      entityIds: ids,
      fileReferences: OlympiadFileRef.parseList(json['fileReferences']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'date': date,
        'statusReward': statusReward,
        'rewardTypeName': rewardTypeName,
        'rewardNumber': rewardNumber,
        'description': description,
        'levelReward': levelReward,
        'subjectName': subjectName,
        if (sourceId != null) 'sourceId': sourceId,
        'sourceName': sourceName,
        'entityType': entityType,
        'entityIds': entityIds,
        'fileReferences': fileReferences.map((e) => e.toJson()).toList(),
      };

  static List<PortfolioOlympiadReward> parsePortfolioResponse(dynamic decoded) {
    final list = decoded is Map && decoded['data'] is List
        ? decoded['data'] as List
        : (decoded is List ? decoded : const []);
    final out = <PortfolioOlympiadReward>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      if (map['isDelete'] == true) continue;
      final r = PortfolioOlympiadReward.fromJson(map);
      if (r.id.isNotEmpty && (r.name.isNotEmpty || r.rewardTypeName.isNotEmpty)) {
        out.add(r);
      }
    }
    out.sort((a, b) => b.dateIso.compareTo(a.dateIso));
    return out;
  }
}

/// Joined reward + its parent portfolio olympiad (via `entityId`/`entityIds[] -> event.id`).
class LinkedOlympiadReward {
  final PortfolioOlympiadReward reward;
  final PortfolioOlympiadEvent? event;

  const LinkedOlympiadReward({
    required this.reward,
    this.event,
  });

  String get olympiadTitle {
    if (event != null && event!.name.isNotEmpty) return event!.name;
    if (reward.description.isNotEmpty) return reward.description;
    if (reward.sourceName.isNotEmpty) return reward.sourceName;
    return reward.rewardTypeName.isNotEmpty
        ? reward.rewardTypeName
        : reward.name;
  }

  String get subject {
    if (event != null && event!.primarySubject.isNotEmpty) {
      return event!.primarySubject;
    }
    if (reward.subjectName.isNotEmpty &&
        int.tryParse(reward.subjectName) == null) {
      return reward.subjectName;
    }
    return OlympiadParsing.inferSubjectFromTitle(olympiadTitle);
  }

  String get stageLabel => event?.stageEvent ?? '';
  String get dateIso =>
      reward.dateIso.isNotEmpty ? reward.dateIso : (event?.effectiveDateIso ?? '');
  String get academicYear => reward.academicYear.isNotEmpty
      ? reward.academicYear
      : (event?.academicYear ?? '');
  String get scoreLabel => event?.scoreLabel ?? '';
  String get contestId => event?.contestId ?? '';
}

/// Merged student participation/result row combining `constuweb` + `studentportfolioweb`.
class UnifiedOlympiadResult {
  final String key;
  final String title;
  final String subject;
  final String stage;
  final String level;
  final String parallelLabel;
  final String dateIso;
  final String academicYear;
  final String scoreLabel;
  final double? score;
  final double? maxScore;
  final String statusCode;
  final String statusLabel;
  final bool isPendingReview;
  final String rewardBadge;
  final RewardRankKind? rewardKind;
  final String contestId;
  final OlympiadContestItem? contest;
  final OlympiadResultModel? meshResult;
  final PortfolioOlympiadEvent? portfolioEvent;
  final PortfolioOlympiadReward? linkedReward;

  const UnifiedOlympiadResult({
    required this.key,
    required this.title,
    this.subject = '',
    this.stage = '',
    this.level = '',
    this.parallelLabel = '',
    this.dateIso = '',
    this.academicYear = '',
    this.scoreLabel = '',
    this.score,
    this.maxScore,
    this.statusCode = '',
    this.statusLabel = '',
    this.isPendingReview = false,
    this.rewardBadge = '',
    this.rewardKind,
    this.contestId = '',
    this.contest,
    this.meshResult,
    this.portfolioEvent,
    this.linkedReward,
  });

  List<OlympiadSubScore> get tourBreakdown =>
      portfolioEvent?.tourBreakdown ?? const [];

  bool get isHighAward =>
      rewardKind == RewardRankKind.winner ||
      rewardKind == RewardRankKind.awardee ||
      rewardKind == RewardRankKind.commendation;

  double? get scorePercent {
    if (meshResult?.score?.scorePercent != null) {
      return meshResult!.score!.scorePercent;
    }
    if (score != null && maxScore != null && maxScore! > 0) {
      return (score! / maxScore!).clamp(0.0, 1.0);
    }
    return null;
  }
}

part of '../olympiad_models.dart';

class OlympiadContestItem {
  final String contestId;
  final String contestName;
  final String startAt;
  final String finishAt;
  final List<String> subjectIds;
  final String stageCode;
  final List<String> parallelIds;
  final String statusCode;
  final bool recommendationExists;
  final bool isMyContest;
  final String source; // 'constuweb' | 'calendar'
  final String place;
  final String organizer;

  String get organizerLabel {
    if (organizer.isNotEmpty) return organizer;
    final name = contestName.toLowerCase();
    if (name.contains('всош') ||
        name.contains('всероссийская олимпиада школьников')) {
      return 'ВсОШ';
    }
    if (RegExp(r'(?:^|\s)мош(?:\s|$)').hasMatch(name) ||
        name.contains('московская олимпиада школьников')) {
      return 'МОШ';
    }
    return '';
  }

  const OlympiadContestItem({
    required this.contestId,
    required this.contestName,
    this.startAt = '',
    this.finishAt = '',
    this.subjectIds = const [],
    this.stageCode = '',
    this.parallelIds = const [],
    this.statusCode = '',
    this.recommendationExists = false,
    this.isMyContest = false,
    this.source = 'constuweb',
    this.place = '',
    this.organizer = '',
  });

  bool get isMeshContest =>
      source == 'constuweb' &&
      OlympiadParsing.isSafePathSegmentId(contestId) &&
      !contestId.startsWith('cal_');

  String get aboutWebUrl =>
      isMeshContest ? 'https://school.mos.ru/contests/$contestId/about' : '';

  String get resultWebUrl =>
      isMeshContest ? 'https://school.mos.ru/contests/$contestId/result' : '';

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

  bool get isPendingResults => OlympiadParsing.isPendingResultsCode(statusCode);

  String get dateRangeLabel =>
      MeshDateUtils.formatDateRangeRu(startAt, finishAt);

  String get academicYear =>
      MeshDateUtils.academicYearForIso(startAt.isNotEmpty ? startAt : finishAt);

  List<String> subjectNames(OlympiadDictionaries dict) {
    final names = <String>[];
    for (final id in subjectIds) {
      final label = dict.subjectLabel(id);
      if (label.isNotEmpty && !names.contains(label)) {
        names.add(label);
      }
    }
    if (names.isEmpty) {
      final inferred = OlympiadParsing.inferSubjectFromTitle(contestName);
      if (inferred.isNotEmpty) names.add(inferred);
    }
    return names;
  }

  String primarySubject(OlympiadDictionaries dict) {
    final all = subjectNames(dict);
    return all.isNotEmpty ? all.first : '';
  }

  String stageLabel(OlympiadDictionaries dict) => dict.stageLabel(stageCode);

  String parallelsLabel(OlympiadDictionaries dict) =>
      dict.formatParallels(parallelIds);

  OlympiadContestItem copyWith({
    bool? isMyContest,
    String? statusCode,
  }) {
    return OlympiadContestItem(
      contestId: contestId,
      contestName: contestName,
      startAt: startAt,
      finishAt: finishAt,
      subjectIds: subjectIds,
      stageCode: stageCode,
      parallelIds: parallelIds,
      statusCode: statusCode ?? this.statusCode,
      recommendationExists: recommendationExists,
      isMyContest: isMyContest ?? this.isMyContest,
      source: source,
      place: place,
      organizer: organizer,
    );
  }

  factory OlympiadContestItem.fromJson(
    Map<String, dynamic> json, {
    bool isMyContest = false,
  }) {
    List<String> readIds(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .map(OlympiadParsing.cleanStr)
          .where((s) => s.isNotEmpty)
          .toList();
    }

    return OlympiadContestItem(
      contestId: OlympiadParsing.cleanStr(json['contestId'] ?? json['id']),
      contestName:
          OlympiadParsing.cleanStr(json['contestName'] ?? json['title'] ?? json['name']),
      startAt: OlympiadParsing.cleanStr(json['startAt'] ?? json['start_at']),
      finishAt: OlympiadParsing.cleanStr(json['finishAt'] ?? json['finish_at']),
      subjectIds: readIds(json['subjectIds']),
      stageCode: OlympiadParsing.cleanStr(json['stageCode'] ?? json['stage']),
      parallelIds: readIds(json['parallelIds']),
      statusCode: OlympiadParsing.cleanStr(json['statusCode'] ?? json['status']),
      recommendationExists: json['recommendationExists'] == true,
      isMyContest: isMyContest || json['isMyContest'] == true,
      source: OlympiadParsing.cleanStr(json['source']).isNotEmpty
          ? OlympiadParsing.cleanStr(json['source'])
          : 'constuweb',
      place: OlympiadParsing.cleanStr(json['place']),
      organizer:
          OlympiadParsing.cleanStr(json['organizerName'] ?? json['organizer']),
    );
  }

  Map<String, dynamic> toJson() => {
        'contestId': contestId,
        'contestName': contestName,
        'startAt': startAt,
        'finishAt': finishAt,
        'subjectIds': subjectIds,
        'stageCode': stageCode,
        'parallelIds': parallelIds,
        'statusCode': statusCode,
        'recommendationExists': recommendationExists,
        'isMyContest': isMyContest,
        'source': source,
        if (place.isNotEmpty) 'place': place,
        'organizer': organizer,
      };

  /// Parses `POST /api/contests/exec/v1/contests/overview` response:
  /// `{ hiddenTotal, page: { content: [...] } }`.
  static ({List<OlympiadContestItem> items, int total}) parseOverviewPayload(
    dynamic decoded, {
    bool isMyContest = false,
  }) {
    if (decoded is! Map) return (items: const [], total: 0);
    final page = decoded['page'];
    final rawList = page is Map && page['content'] is List
        ? page['content'] as List
        : (decoded['content'] is List
            ? decoded['content'] as List
            : (decoded['items'] is List ? decoded['items'] as List : const []));

    final items = rawList
        .whereType<Map>()
        .map(
          (m) => OlympiadContestItem.fromJson(
            Map<String, dynamic>.from(m),
            isMyContest: isMyContest,
          ),
        )
        .where((c) => c.contestId.isNotEmpty && c.contestName.isNotEmpty)
        .toList();

    final hiddenTotal = OlympiadParsing.tryInt(decoded['hiddenTotal']) ??
        (page is Map ? OlympiadParsing.tryInt(page['totalElements']) : null) ??
        items.length;

    return (
      items: items,
      total: hiddenTotal < items.length ? items.length : hiddenTotal,
    );
  }
}

class ChildAccount {
  final int id;
  final int personId;
  final String contingentGuid;
  final String firstName;
  final String lastName;
  final String middleName;
  final String className;
  final int classUnitId;
  final String schoolName;

  const ChildAccount({
    required this.id,
    this.personId = 0,
    this.contingentGuid = '',
    this.firstName = '',
    this.lastName = '',
    this.middleName = '',
    this.className = '',
    this.classUnitId = 0,
    this.schoolName = '',
  });

  String get fullName =>
      [lastName, firstName, middleName].where((s) => s.trim().isNotEmpty).join(' ');

  String get shortName {
    final f = firstName.isNotEmpty ? '${firstName[0]}.' : '';
    final m = middleName.isNotEmpty ? '${middleName[0]}.' : '';
    return '$lastName $f$m'.trim();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personId,
        'contingentGuid': contingentGuid,
        'firstName': firstName,
        'lastName': lastName,
        'middleName': middleName,
        'className': className,
        'classUnitId': classUnitId,
        'schoolName': schoolName,
      };

  factory ChildAccount.fromJson(Map<String, dynamic> json) {
    final school = json['school'];
    final schoolNameFromObj = school is Map
        ? (school['short_name'] ?? school['name'] ?? '').toString()
        : (json['schoolName'] ?? '').toString();

    return ChildAccount(
      id: (json['id'] as num?)?.toInt() ?? 0,
      personId: (json['person_id'] as num?)?.toInt() ??
          (json['personId'] as num?)?.toInt() ??
          (json['id'] as num?)?.toInt() ??
          0,
      contingentGuid: (json['contingent_guid'] ?? json['contingentGuid'] ?? '').toString(),
      firstName: (json['first_name'] ?? json['firstName'] ?? '').toString(),
      lastName: (json['last_name'] ?? json['lastName'] ?? '').toString(),
      middleName: (json['middle_name'] ?? json['middleName'] ?? '').toString(),
      className: (json['class_name'] ?? json['className'] ?? '').toString(),
      classUnitId: (json['class_unit_id'] as num?)?.toInt() ??
          (json['classUnitId'] as num?)?.toInt() ??
          0,
      schoolName: schoolNameFromObj,
    );
  }
}

class StudentProfile {
  final int profileId;
  final String role;
  final String firstName;
  final String lastName;
  final String middleName;
  final List<ChildAccount> children;
  final int selectedChildIndex;

  const StudentProfile({
    this.profileId = 0,
    this.role = 'student',
    this.firstName = '',
    this.lastName = '',
    this.middleName = '',
    this.children = const [],
    this.selectedChildIndex = 0,
  });

  ChildAccount? get activeChild {
    if (children.isEmpty) return null;
    final idx = selectedChildIndex.clamp(0, children.length - 1);
    return children[idx];
  }

  String get displayName {
    final child = activeChild;
    if (child != null && child.fullName.isNotEmpty) return child.fullName;
    return [lastName, firstName, middleName].where((s) => s.trim().isNotEmpty).join(' ');
  }

  StudentProfile copyWith({int? selectedChildIndex}) {
    return StudentProfile(
      profileId: profileId,
      role: role,
      firstName: firstName,
      lastName: lastName,
      middleName: middleName,
      children: children,
      selectedChildIndex: selectedChildIndex ?? this.selectedChildIndex,
    );
  }

  Map<String, dynamic> toJson() => {
        'profileId': profileId,
        'role': role,
        'firstName': firstName,
        'lastName': lastName,
        'middleName': middleName,
        'children': children.map((c) => c.toJson()).toList(),
        'selectedChildIndex': selectedChildIndex,
      };

  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    final profileMap = json['profile'] is Map<String, dynamic>
        ? json['profile'] as Map<String, dynamic>
        : json;
    final rawChildren = json['children'] as List? ?? [];
    final children = rawChildren
        .whereType<Map>()
        .map((c) => ChildAccount.fromJson(Map<String, dynamic>.from(c)))
        .toList();

    return StudentProfile(
      profileId: (profileMap['id'] as num?)?.toInt() ??
          (json['profileId'] as num?)?.toInt() ??
          0,
      role: (profileMap['type'] ?? json['role'] ?? 'student').toString(),
      firstName: (profileMap['first_name'] ?? json['firstName'] ?? '').toString(),
      lastName: (profileMap['last_name'] ?? json['lastName'] ?? '').toString(),
      middleName: (profileMap['middle_name'] ?? json['middleName'] ?? '').toString(),
      children: children,
      selectedChildIndex: (json['selectedChildIndex'] as num?)?.toInt() ?? 0,
    );
  }
}

class MarkItem {
  final String id;
  final int subjectId;
  final String subjectName;
  final int? numericValue;
  final String rawValue;
  final double weight;
  final String date;
  final String createdAt;
  final bool isPoint;
  final String? pointDate;
  final bool hasCorrection;
  final bool isExam;
  final String controlFormName;
  final String comment;
  final bool isVirtual;

  const MarkItem({
    this.id = '',
    this.subjectId = 0,
    this.subjectName = '',
    this.numericValue,
    required this.rawValue,
    this.weight = 1.0,
    this.date = '',
    this.createdAt = '',
    this.isPoint = false,
    this.pointDate,
    this.hasCorrection = false,
    this.isExam = false,
    this.controlFormName = '',
    this.comment = '',
    this.isVirtual = false,
  });

  bool get isPointExpired {
    if (!isPoint) return false;
    if (pointDate == null || pointDate!.trim().isEmpty) return true;
    final parsed = DateTime.tryParse(pointDate!.trim());
    if (parsed == null) return false;
    final today = DateTime.now();
    final endOfPointDay = DateTime(parsed.year, parsed.month, parsed.day, 23, 59, 59);
    return today.isAfter(endOfPointDay);
  }

  /// Numeric 2..5 value counted in average (points count as 2 only once expired).
  int? get countableValue {
    final v = numericValue;
    if (v != null && v >= 2 && v <= 5 && !isPoint) return v;
    if (isPoint && isPointExpired) return v ?? 2;
    return null;
  }

  bool get countsInAverage => countableValue != null;

  String get displayText {
    if (isPoint && (numericValue == null || numericValue == 0)) return '•';
    if (rawValue.trim().isNotEmpty) return rawValue.trim();
    return numericValue?.toString() ?? '?';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'subjectId': subjectId,
        'subjectName': subjectName,
        'numericValue': numericValue,
        'rawValue': rawValue,
        'weight': weight,
        'date': date,
        'createdAt': createdAt,
        'isPoint': isPoint,
        'pointDate': pointDate,
        'hasCorrection': hasCorrection,
        'isExam': isExam,
        'controlFormName': controlFormName,
        'comment': comment,
        'isVirtual': isVirtual,
      };

  factory MarkItem.fromJson(
    Map<String, dynamic> json, {
    String fallbackSubject = '',
    int fallbackSubjectId = 0,
  }) {
    final raw = (json['value'] ?? json['rawValue'] ?? json['name'] ?? '').toString().trim();
    final ptDate = json['point_date']?.toString() ?? json['pointDate']?.toString();
    final isPt = json['is_point'] == true ||
        json['isPoint'] == true ||
        (ptDate != null && ptDate.isNotEmpty) ||
        raw == '.' ||
        raw == '•' ||
        raw.endsWith('.');
    final corrected = json['has_correction'] == true ||
        json['hasCorrection'] == true ||
        raw.contains('*') ||
        (json['comment']?.toString().contains('исправ') ?? false);

    final cleaned = raw.replaceAll('.', '').replaceAll('*', '').trim();
    final numVal = (json['numericValue'] as num?)?.toInt() ?? int.tryParse(cleaned);
    final rawWeight = json['weight'];
    final w = rawWeight is num
        ? rawWeight.toDouble()
        : double.tryParse(rawWeight?.toString() ?? '') ?? 1.0;

    return MarkItem(
      id: (json['id'] ?? '').toString(),
      subjectId: (json['subject_id'] as num?)?.toInt() ??
          (json['subjectId'] as num?)?.toInt() ??
          fallbackSubjectId,
      subjectName: (json['subject_name'] ?? json['subjectName'] ?? fallbackSubject).toString(),
      numericValue: numVal,
      rawValue: raw.isNotEmpty ? raw : (isPt ? '•' : (numVal?.toString() ?? '')),
      weight: w > 0 ? w : 1.0,
      date: (json['date'] ?? json['date_assigned'] ?? '').toString(),
      createdAt: (json['created_at'] ?? json['createdAt'] ?? '').toString(),
      isPoint: isPt,
      pointDate: ptDate,
      hasCorrection: corrected,
      isExam: json['is_exam'] == true || json['isExam'] == true,
      controlFormName: (json['control_form_name'] ?? json['controlFormName'] ?? '').toString(),
      comment: (json['comment'] ?? '').toString(),
      isVirtual: json['isVirtual'] == true,
    );
  }
}

class SubjectPeriodInfo {
  final String title;
  final double average;
  final String? fixedValue;
  final String startIso;
  final String endIso;
  final List<MarkItem> marks;

  const SubjectPeriodInfo({
    required this.title,
    this.average = 0.0,
    this.fixedValue,
    this.startIso = '',
    this.endIso = '',
    this.marks = const [],
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'average': average,
        'fixedValue': fixedValue,
        'startIso': startIso,
        'endIso': endIso,
        'marks': marks.map((m) => m.toJson()).toList(),
      };

  factory SubjectPeriodInfo.fromJson(
    Map<String, dynamic> json, {
    String subjectName = '',
    int subjectId = 0,
  }) {
    final rawAvg = json['value'] ?? json['average'];
    final avg = rawAvg is num
        ? rawAvg.toDouble()
        : double.tryParse((rawAvg?.toString() ?? '').replaceAll(',', '.')) ?? 0.0;
    final fixed = (json['fixed_value'] ?? json['fixedValue'])?.toString().trim();
    final rawMarks = json['marks'] as List? ?? [];

    return SubjectPeriodInfo(
      title: (json['title'] ?? '').toString(),
      average: avg,
      fixedValue: (fixed != null && fixed.isNotEmpty) ? fixed : null,
      startIso: (json['start_iso'] ?? json['start'] ?? json['startIso'] ?? '').toString(),
      endIso: (json['end_iso'] ?? json['end'] ?? json['endIso'] ?? '').toString(),
      marks: rawMarks
          .whereType<Map>()
          .map((m) => MarkItem.fromJson(
                Map<String, dynamic>.from(m),
                fallbackSubject: subjectName,
                fallbackSubjectId: subjectId,
              ))
          .toList(),
    );
  }
}

class SubjectMarksSummary {
  final int subjectId;
  final String subjectName;
  final double serverAverage;
  final String? finalMark;
  final List<MarkItem> marks;
  final List<SubjectPeriodInfo> periods;

  const SubjectMarksSummary({
    required this.subjectId,
    required this.subjectName,
    this.serverAverage = 0.0,
    this.finalMark,
    this.marks = const [],
    this.periods = const [],
  });

  Map<String, dynamic> toJson() => {
        'subjectId': subjectId,
        'subjectName': subjectName,
        'serverAverage': serverAverage,
        'finalMark': finalMark,
        'marks': marks.map((m) => m.toJson()).toList(),
        'periods': periods.map((p) => p.toJson()).toList(),
      };

  factory SubjectMarksSummary.fromJson(Map<String, dynamic> json) {
    final sId = (json['subject_id'] as num?)?.toInt() ??
        (json['subjectId'] as num?)?.toInt() ??
        0;
    final sName = (json['subject_name'] ?? json['subjectName'] ?? 'Предмет').toString();
    final rawAvg = json['average'] ?? json['serverAverage'];
    final avg = rawAvg is num
        ? rawAvg.toDouble()
        : double.tryParse((rawAvg?.toString() ?? '').replaceAll(',', '.')) ?? 0.0;
    final fixed = (json['fixed_value'] ?? json['finalMark'])?.toString().trim();
    final rawMarks = json['marks'] as List? ?? [];
    final rawPeriods = json['periods'] as List? ?? [];

    return SubjectMarksSummary(
      subjectId: sId,
      subjectName: sName,
      serverAverage: avg,
      finalMark: (fixed != null && fixed.isNotEmpty) ? fixed : null,
      marks: rawMarks
          .whereType<Map>()
          .map((m) => MarkItem.fromJson(
                Map<String, dynamic>.from(m),
                fallbackSubject: sName,
                fallbackSubjectId: sId,
              ))
          .toList(),
      periods: rawPeriods
          .whereType<Map>()
          .map((p) => SubjectPeriodInfo.fromJson(
                Map<String, dynamic>.from(p),
                subjectName: sName,
                subjectId: sId,
              ))
          .toList(),
    );
  }
}

class ClassMarkDistribution {
  final int markValue;
  final int count;

  const ClassMarkDistribution({required this.markValue, required this.count});
}

class MarkDetails {
  final String id;
  final String controlFormName;
  final String comment;
  final String createdAt;
  final String? updatedAt;
  final String? previousValue;
  final bool isPoint;
  final String? pointDate;
  final List<ClassMarkDistribution> classDistribution;

  const MarkDetails({
    required this.id,
    this.controlFormName = '',
    this.comment = '',
    this.createdAt = '',
    this.updatedAt,
    this.previousValue,
    this.isPoint = false,
    this.pointDate,
    this.classDistribution = const [],
  });

  factory MarkDetails.fromJson(Map<String, dynamic> json) {
    final dist = <ClassMarkDistribution>[];
    final cr = json['class_results'] as Map?;
    final totals = cr?['total'] as List?;
    if (totals != null) {
      for (final item in totals) {
        if (item is Map) {
          final v = int.tryParse((item['mark_value'] ?? '').toString()) ?? 0;
          final n = (item['number_of_students'] as num?)?.toInt() ?? 0;
          if (v >= 2 && v <= 5) {
            dist.add(ClassMarkDistribution(markValue: v, count: n));
          }
        }
      }
    }
    dist.sort((a, b) => b.markValue.compareTo(a.markValue));

    final history = json['history'] as List?;
    String? prev;
    if (history != null && history.isNotEmpty && history.first is Map) {
      prev = (history.first as Map)['value']?.toString();
    }

    return MarkDetails(
      id: (json['id'] ?? '').toString(),
      controlFormName: (json['control_form_name'] ?? '').toString(),
      comment: (json['comment'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      updatedAt: json['updated_at']?.toString(),
      previousValue: prev,
      isPoint: json['is_point'] == true,
      pointDate: json['point_date']?.toString(),
      classDistribution: dist,
    );
  }
}

class CdzMaterial {
  final String id;
  final String uuid;
  final String title;
  final String type;
  final int actionId;
  final String selectedMode;
  final String launchUrl;
  final int? homeworkEntryId;

  const CdzMaterial({
    required this.id,
    this.uuid = '',
    required this.title,
    this.type = '',
    this.actionId = 0,
    this.selectedMode = '',
    this.launchUrl = '',
    this.homeworkEntryId,
  });

  /// Matches the verified MEShUp distinction between tests (ЦДЗ) and secondary materials (video/scenario/learn).
  bool get isSecondaryMaterial {
    final t = type.toLowerCase();
    final m = selectedMode.toLowerCase();
    if (actionId == 1 || m == 'learn') return true;
    return t == 'atomic_object' || t == 'lesson_template' || t == 'video';
  }

  bool get isTest {
    if (isSecondaryMaterial) return false;
    final t = type.toLowerCase();
    final m = selectedMode.toLowerCase();
    return actionId == 2 ||
        t == 'test_spec_binding' ||
        t == 'exam' ||
        t == 'challenge' ||
        m == 'execute' ||
        uuid.isNotEmpty;
  }

  String get lookupKey => uuid.isNotEmpty ? uuid : id;

  Map<String, dynamic> toJson() => {
        'id': id,
        'uuid': uuid,
        'title': title,
        'type': type,
        'actionId': actionId,
        'selectedMode': selectedMode,
        'launchUrl': launchUrl,
        'homeworkEntryId': homeworkEntryId,
      };

  factory CdzMaterial.fromJson(Map<String, dynamic> json, {int? homeworkEntryId}) {
    final urls = json['urls'] as List? ?? [];
    var directUrl = (json['launch_url'] ?? json['launchUrl'] ?? json['url'] ?? '').toString();
    if (directUrl.isEmpty && urls.isNotEmpty && urls.first is Map) {
      directUrl = (urls.first as Map)['url']?.toString() ?? '';
    }
    final rawId = (json['id'] ?? '').toString();
    final rawUuid = (json['uuid'] ?? '').toString();

    return CdzMaterial(
      id: rawId,
      uuid: rawUuid.isNotEmpty ? rawUuid : rawId,
      title: (json['title'] ?? json['name'] ?? 'Материал ЦДЗ').toString(),
      type: (json['type'] ?? '').toString(),
      actionId: (json['action_id'] as num?)?.toInt() ?? (json['actionId'] as num?)?.toInt() ?? 0,
      selectedMode: (json['selected_mode'] ?? json['selectedMode'] ?? '').toString(),
      launchUrl: directUrl,
      homeworkEntryId: homeworkEntryId ?? (json['homeworkEntryId'] as num?)?.toInt(),
    );
  }
}

class LrsResult {
  final String materialId;
  final String status; // 'passed', 'in_progress', 'completed', 'ready'
  final bool passed;
  final double? correct;
  final double? total;
  final int? percent;
  final String urlDetails;
  final int attempts;
  final int durationSeconds;

  const LrsResult({
    required this.materialId,
    required this.status,
    this.passed = false,
    this.correct,
    this.total,
    this.percent,
    this.urlDetails = '',
    this.attempts = 0,
    this.durationSeconds = 0,
  });

  bool get isCompleted =>
      passed || status == 'passed' || status == 'completed' || percent != null;

  String get badgeText {
    if (!isCompleted) return 'На проверке / не завершено';
    if (correct != null && total != null && total! > 0) {
      final cStr = correct! % 1 == 0 ? correct!.toInt().toString() : correct!.toStringAsFixed(1);
      final tStr = total! % 1 == 0 ? total!.toInt().toString() : total!.toStringAsFixed(1);
      final pStr = percent != null ? ' ($percent%)' : '';
      return '$cStr/$tStr$pStr';
    }
    if (percent != null) return '$percent%';
    return 'Выполнено';
  }

  Map<String, dynamic> toJson() => {
        'materialId': materialId,
        'status': status,
        'passed': passed,
        'correct': correct,
        'total': total,
        'percent': percent,
        'urlDetails': urlDetails,
        'attempts': attempts,
        'durationSeconds': durationSeconds,
      };

  factory LrsResult.fromJson(Map<String, dynamic> json) {
    final score = json['score'] as Map?;
    final raw = (score?['raw'] as num?)?.toDouble() ?? (json['correct'] as num?)?.toDouble();
    final max = (score?['max'] as num?)?.toDouble() ?? (json['total'] as num?)?.toDouble();
    int? pct = (json['percent'] as num?)?.toInt();
    if (pct == null && score?['scaled'] is num) {
      pct = ((score!['scaled'] as num).toDouble() * 100).round();
    } else if (pct == null && raw != null && max != null && max > 0) {
      pct = ((raw / max) * 100).round();
    }

    final status = (json['status'] ?? '').toString().toLowerCase();
    final isPassed = json['passed'] == true ||
        status == 'passed' ||
        status == 'completed' ||
        (pct != null && pct >= 50);

    return LrsResult(
      materialId: (json['material_id'] ??
              json['materialId'] ??
              json['object_id'] ??
              json['id'] ??
              '')
          .toString(),
      status: status.isEmpty ? (isPassed ? 'passed' : 'unknown') : status,
      passed: isPassed,
      correct: raw,
      total: max,
      percent: pct,
      urlDetails: (json['url_details'] ?? json['urlDetails'] ?? '').toString(),
      attempts: (json['attempts'] as num?)?.toInt() ?? 1,
      durationSeconds: (json['duration'] as num?)?.toInt() ?? (json['durationSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

class LessonAttachment {
  final String id;
  final String name;
  final String url;

  const LessonAttachment({
    required this.id,
    required this.name,
    required this.url,
  });

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'url': url};

  factory LessonAttachment.fromJson(Map<String, dynamic> json, {int? homeworkEntryStudentId}) {
    final id = (json['file_id'] ?? json['fileId'] ?? json['id'] ?? '').toString();
    var url = (json['url'] ?? json['link'] ?? json['download_url'] ?? '').toString();
    if (url.isEmpty && id.isNotEmpty && homeworkEntryStudentId != null) {
      url = 'https://school.mos.ru/api/family/mobile/v1/homeworks/$homeworkEntryStudentId/attachment/$id';
    }
    return LessonAttachment(
      id: id,
      name: (json['name'] ?? json['file_name'] ?? json['fileName'] ?? 'Файл').toString(),
      url: url,
    );
  }
}

class LessonItem {
  final String id;
  final int subjectId;
  final String subjectName;
  final String date; // YYYY-MM-DD
  final String startTime; // HH:mm
  final String endTime; // HH:mm
  final String room;
  final String address;
  final String teacherName;
  final bool isReplacement;
  final bool isCanceled;
  final String source; // 'PLAN' | 'EC' | 'AE'
  final String lessonTopic;
  final String homeworkText;
  final int? homeworkEntryId;
  final int? homeworkEntryStudentId;
  final bool homeworkDone;
  final List<LessonAttachment> attachments;
  final List<CdzMaterial> materials;
  final Map<String, LrsResult> lrsResults;
  final List<MarkItem> marks;
  final bool detailsLoaded;

  const LessonItem({
    required this.id,
    this.subjectId = 0,
    required this.subjectName,
    required this.date,
    required this.startTime,
    required this.endTime,
    this.room = '',
    this.address = '',
    this.teacherName = '',
    this.isReplacement = false,
    this.isCanceled = false,
    this.source = 'PLAN',
    this.lessonTopic = '',
    this.homeworkText = '',
    this.homeworkEntryId,
    this.homeworkEntryStudentId,
    this.homeworkDone = false,
    this.attachments = const [],
    this.materials = const [],
    this.lrsResults = const {},
    this.marks = const [],
    this.detailsLoaded = false,
  });

  List<CdzMaterial> get testMaterials => materials.where((m) => m.isTest).toList();
  List<CdzMaterial> get secondaryMaterials => materials.where((m) => !m.isTest).toList();

  LessonItem copyWith({
    String? teacherName,
    bool? isReplacement,
    String? room,
    String? address,
    String? lessonTopic,
    String? homeworkText,
    int? homeworkEntryId,
    int? homeworkEntryStudentId,
    bool? homeworkDone,
    List<LessonAttachment>? attachments,
    List<CdzMaterial>? materials,
    Map<String, LrsResult>? lrsResults,
    List<MarkItem>? marks,
    bool? detailsLoaded,
  }) {
    return LessonItem(
      id: id,
      subjectId: subjectId,
      subjectName: subjectName,
      date: date,
      startTime: startTime,
      endTime: endTime,
      room: room ?? this.room,
      address: address ?? this.address,
      teacherName: teacherName ?? this.teacherName,
      isReplacement: isReplacement ?? this.isReplacement,
      isCanceled: isCanceled,
      source: source,
      lessonTopic: lessonTopic ?? this.lessonTopic,
      homeworkText: homeworkText ?? this.homeworkText,
      homeworkEntryId: homeworkEntryId ?? this.homeworkEntryId,
      homeworkEntryStudentId: homeworkEntryStudentId ?? this.homeworkEntryStudentId,
      homeworkDone: homeworkDone ?? this.homeworkDone,
      attachments: attachments ?? this.attachments,
      materials: materials ?? this.materials,
      lrsResults: lrsResults ?? this.lrsResults,
      marks: marks ?? this.marks,
      detailsLoaded: detailsLoaded ?? this.detailsLoaded,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'subjectId': subjectId,
        'subjectName': subjectName,
        'date': date,
        'startTime': startTime,
        'endTime': endTime,
        'room': room,
        'address': address,
        'teacherName': teacherName,
        'isReplacement': isReplacement,
        'isCanceled': isCanceled,
        'source': source,
        'lessonTopic': lessonTopic,
        'homeworkText': homeworkText,
        'homeworkEntryId': homeworkEntryId,
        'homeworkEntryStudentId': homeworkEntryStudentId,
        'homeworkDone': homeworkDone,
        'attachments': attachments.map((a) => a.toJson()).toList(),
        'materials': materials.map((m) => m.toJson()).toList(),
        'lrsResults': lrsResults.map((k, v) => MapEntry(k, v.toJson())),
        'marks': marks.map((m) => m.toJson()).toList(),
        'detailsLoaded': detailsLoaded,
      };

  factory LessonItem.fromJson(Map<String, dynamic> json) {
    final rawLrs = json['lrsResults'] as Map? ?? {};
    final parsedLrs = <String, LrsResult>{};
    rawLrs.forEach((k, v) {
      if (v is Map) {
        parsedLrs[k.toString()] = LrsResult.fromJson(Map<String, dynamic>.from(v));
      }
    });

    return LessonItem(
      id: (json['id'] ?? '').toString(),
      subjectId: (json['subjectId'] as num?)?.toInt() ?? 0,
      subjectName: (json['subjectName'] ?? 'Урок').toString(),
      date: (json['date'] ?? '').toString(),
      startTime: (json['startTime'] ?? '').toString(),
      endTime: (json['endTime'] ?? '').toString(),
      room: (json['room'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      teacherName: (json['teacherName'] ?? '').toString(),
      isReplacement: json['isReplacement'] == true,
      isCanceled: json['isCanceled'] == true,
      source: (json['source'] ?? 'PLAN').toString(),
      lessonTopic: (json['lessonTopic'] ?? '').toString(),
      homeworkText: (json['homeworkText'] ?? '').toString(),
      homeworkEntryId: (json['homeworkEntryId'] as num?)?.toInt(),
      homeworkEntryStudentId: (json['homeworkEntryStudentId'] as num?)?.toInt(),
      homeworkDone: json['homeworkDone'] == true,
      attachments: (json['attachments'] as List? ?? [])
          .whereType<Map>()
          .map((a) => LessonAttachment.fromJson(Map<String, dynamic>.from(a)))
          .toList(),
      materials: (json['materials'] as List? ?? [])
          .whereType<Map>()
          .map((m) => CdzMaterial.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      lrsResults: parsedLrs,
      marks: (json['marks'] as List? ?? [])
          .whereType<Map>()
          .map((m) => MarkItem.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      detailsLoaded: json['detailsLoaded'] == true,
    );
  }
}

class HomeworkItem {
  final String id;
  final int? homeworkEntryStudentId;
  final int? homeworkEntryId;
  final int? lessonId;
  final int subjectId;
  final String subjectName;
  final String description;
  final String assignedDate;
  final String dueDate; // YYYY-MM-DD
  final bool isDone;
  final String teacherName;
  final List<LessonAttachment> attachments;
  final List<CdzMaterial> materials;

  const HomeworkItem({
    required this.id,
    this.homeworkEntryStudentId,
    this.homeworkEntryId,
    this.lessonId,
    this.subjectId = 0,
    required this.subjectName,
    required this.description,
    this.assignedDate = '',
    required this.dueDate,
    this.isDone = false,
    this.teacherName = '',
    this.attachments = const [],
    this.materials = const [],
  });

  bool get hasDigitalTest => materials.any((m) => m.isTest);

  HomeworkItem copyWith({
    bool? isDone,
    List<CdzMaterial>? materials,
    List<LessonAttachment>? attachments,
    String? teacherName,
  }) {
    return HomeworkItem(
      id: id,
      homeworkEntryStudentId: homeworkEntryStudentId,
      homeworkEntryId: homeworkEntryId,
      lessonId: lessonId,
      subjectId: subjectId,
      subjectName: subjectName,
      description: description,
      assignedDate: assignedDate,
      dueDate: dueDate,
      isDone: isDone ?? this.isDone,
      teacherName: teacherName ?? this.teacherName,
      attachments: attachments ?? this.attachments,
      materials: materials ?? this.materials,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'homeworkEntryStudentId': homeworkEntryStudentId,
        'homeworkEntryId': homeworkEntryId,
        'lessonId': lessonId,
        'subjectId': subjectId,
        'subjectName': subjectName,
        'description': description,
        'assignedDate': assignedDate,
        'dueDate': dueDate,
        'isDone': isDone,
        'teacherName': teacherName,
        'attachments': attachments.map((a) => a.toJson()).toList(),
        'materials': materials.map((m) => m.toJson()).toList(),
      };

  factory HomeworkItem.fromJson(Map<String, dynamic> json) {
    final entryStudId = (json['homework_entry_student_id'] as num?)?.toInt() ??
        (json['homeworkEntryStudentId'] as num?)?.toInt();
    final entryId = (json['homework_entry_id'] as num?)?.toInt() ??
        (json['homeworkEntryId'] as num?)?.toInt();
    final rawDue = (json['date'] ?? json['dueDate'] ?? '').toString();
    final lessonDt = (json['lesson_date_time'] ?? '').toString();
    final normalizedDue = rawDue.length >= 10
        ? rawDue.substring(0, 10)
        : (lessonDt.length >= 10 ? lessonDt.substring(0, 10) : rawDue);

    return HomeworkItem(
      id: (json['id'] ?? entryStudId ?? entryId ?? '').toString(),
      homeworkEntryStudentId: entryStudId,
      homeworkEntryId: entryId,
      lessonId: (json['lesson_id'] as num?)?.toInt() ?? (json['lessonId'] as num?)?.toInt(),
      subjectId: (json['subject_id'] as num?)?.toInt() ?? (json['subjectId'] as num?)?.toInt() ?? 0,
      subjectName: (json['subject_name'] ?? json['subjectName'] ?? 'Предмет').toString(),
      description: (json['description'] ?? json['homework'] ?? '').toString().trim(),
      assignedDate: (json['date_assigned_on'] ?? json['assignedDate'] ?? '').toString(),
      dueDate: normalizedDue,
      isDone: json['is_done'] == true || json['isDone'] == true,
      teacherName: (json['teacherName'] ?? '').toString(),
      attachments: (json['attachments'] as List? ?? [])
          .whereType<Map>()
          .map((a) => LessonAttachment.fromJson(
                Map<String, dynamic>.from(a),
                homeworkEntryStudentId: entryStudId,
              ))
          .toList(),
      materials: (json['materials'] as List? ?? json['additional_materials'] as List? ?? [])
          .whereType<Map>()
          .map((m) => CdzMaterial.fromJson(Map<String, dynamic>.from(m), homeworkEntryId: entryId))
          .toList(),
    );
  }
}

class MealDish {
  final String name;
  final int weightGram;
  final int calories;

  const MealDish({
    required this.name,
    this.weightGram = 0,
    this.calories = 0,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'weightGram': weightGram,
        'calories': calories,
      };

  factory MealDish.fromJson(Map<String, dynamic> json) {
    return MealDish(
      name: (json['title'] ?? json['name'] ?? '').toString().trim(),
      weightGram: (json['weight'] as num?)?.toInt() ?? (json['weightGram'] as num?)?.toInt() ?? 0,
      calories: (json['calories'] as num?)?.toInt() ?? 0,
    );
  }
}

class MealComplex {
  final String id;
  final String name;
  final String kind; // 'breakfast' | 'lunch' | 'snack' | 'other'
  final double priceRub;
  final int calories;
  final List<MealDish> dishes;

  const MealComplex({
    required this.id,
    required this.name,
    this.kind = 'other',
    this.priceRub = 0.0,
    this.calories = 0,
    this.dishes = const [],
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'priceRub': priceRub,
        'calories': calories,
        'dishes': dishes.map((d) => d.toJson()).toList(),
      };

  factory MealComplex.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? json['title'] ?? 'Комплекс').toString().trim();
    final lower = name.toLowerCase();
    var kind = (json['kind'] ?? '').toString();
    if (kind.isEmpty) {
      if (lower.contains('завтрак')) {
        kind = 'breakfast';
      } else if (lower.contains('обед')) {
        kind = 'lunch';
      } else if (lower.contains('полдник') || lower.contains('перекус') || lower.contains('ужин')) {
        kind = 'snack';
      } else {
        kind = 'other';
      }
    }

    final rawPrice = json['price'];
    double price = 0.0;
    if (json['priceRub'] is num) {
      price = (json['priceRub'] as num).toDouble();
    } else if (rawPrice is num) {
      // MESH food API stores price in kopecks if >= 1000 or integer > 500
      price = rawPrice >= 1000 ? rawPrice / 100.0 : rawPrice.toDouble();
    }

    final rawItems = json['items'] as List? ?? json['dishes'] as List? ?? [];
    final dishes = rawItems
        .whereType<Map>()
        .map((d) => MealDish.fromJson(Map<String, dynamic>.from(d)))
        .where((d) => d.name.isNotEmpty)
        .toList();

    final cals = (json['calories'] as num?)?.toInt() ??
        dishes.fold<int>(0, (acc, d) => acc + d.calories);

    return MealComplex(
      id: (json['id'] ?? '').toString(),
      name: name,
      kind: kind,
      priceRub: price,
      calories: cals,
      dishes: dishes,
    );
  }
}

class MealBalance {
  final double balanceRub;
  final double? dailyLimitRub;
  final String cardId;

  const MealBalance({
    this.balanceRub = 0.0,
    this.dailyLimitRub,
    this.cardId = '',
  });

  Map<String, dynamic> toJson() => {
        'balanceRub': balanceRub,
        'dailyLimitRub': dailyLimitRub,
        'cardId': cardId,
      };

  factory MealBalance.fromJson(Map<String, dynamic> json) {
    final rawBal = (json['balance'] as num?)?.toDouble();
    final balRub = json['balanceRub'] is num
        ? (json['balanceRub'] as num).toDouble()
        : ((rawBal ?? 0.0) / 100.0);

    final constraints = json['expenseConstraints'] as Map?;
    final rawLim = (constraints?['expenseDayLimit'] as num?)?.toDouble() ??
        (json['dailyLimitRub'] as num?)?.toDouble();

    return MealBalance(
      balanceRub: balRub,
      dailyLimitRub: rawLim != null && rawLim > 1000 ? rawLim / 100.0 : rawLim,
      cardId: (json['contractId'] ?? json['cardId'] ?? '').toString(),
    );
  }
}

import '../utils/date_utils.dart';

class StudentSectionInfo {
  final int id;
  final String name;
  final int subjectId;
  final bool isFake;

  const StudentSectionInfo({
    required this.id,
    required this.name,
    this.subjectId = 0,
    this.isFake = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'subjectId': subjectId,
        'isFake': isFake,
      };

  factory StudentSectionInfo.fromJson(Map<String, dynamic> json) {
    return StudentSectionInfo(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString().trim(),
      subjectId: (json['subject_id'] ?? json['subjectId']) as int? ?? 0,
      isFake: json['is_fake'] == true || json['isFake'] == true,
    );
  }
}

class ChildAccount {
  final int id;
  final String contingentGuid;
  final String firstName;
  final String lastName;
  final String middleName;
  final String birthDate;
  final String className;
  final String classUid;
  final int classUnitId;
  final int schoolId;
  final String schoolName;
  final String schoolShortName;
  final String schoolPrincipal;
  final String schoolCounty;
  final String schoolPhone;
  final int? contractId;
  final List<StudentSectionInfo> groups;
  final List<StudentSectionInfo> sections;

  const ChildAccount({
    required this.id,
    required this.contingentGuid,
    required this.firstName,
    required this.lastName,
    this.middleName = '',
    this.birthDate = '',
    this.className = '',
    this.classUid = '',
    this.classUnitId = 0,
    this.schoolId = 0,
    this.schoolName = '',
    this.schoolShortName = '',
    this.schoolPrincipal = '',
    this.schoolCounty = '',
    this.schoolPhone = '',
    this.contractId,
    this.groups = const [],
    this.sections = const [],
  });

  String get fullName => [lastName, firstName, middleName]
      .where((p) => p.trim().isNotEmpty)
      .join(' ');

  String get shortName {
    if (lastName.isEmpty && firstName.isEmpty) return 'Ученик';
    if (firstName.isEmpty) return lastName;
    if (lastName.isEmpty) return firstName;
    return '$firstName $lastName';
  }

  String get initials {
    final a = lastName.trim().isNotEmpty ? lastName.trim()[0].toUpperCase() : '';
    final b = firstName.trim().isNotEmpty ? firstName.trim()[0].toUpperCase() : '';
    final joined = '$a$b';
    return joined.isNotEmpty ? joined : 'М';
  }

  ChildAccount copyWith({
    String? contingentGuid,
    int? contractId,
  }) {
    return ChildAccount(
      id: id,
      contingentGuid: contingentGuid ?? this.contingentGuid,
      firstName: firstName,
      lastName: lastName,
      middleName: middleName,
      birthDate: birthDate,
      className: className,
      classUid: classUid,
      classUnitId: classUnitId,
      schoolId: schoolId,
      schoolName: schoolName,
      schoolShortName: schoolShortName,
      schoolPrincipal: schoolPrincipal,
      schoolCounty: schoolCounty,
      schoolPhone: schoolPhone,
      contractId: contractId ?? this.contractId,
      groups: groups,
      sections: sections,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'contingentGuid': contingentGuid,
        'firstName': firstName,
        'lastName': lastName,
        'middleName': middleName,
        'birthDate': birthDate,
        'className': className,
        'classUid': classUid,
        'classUnitId': classUnitId,
        'schoolId': schoolId,
        'schoolName': schoolName,
        'schoolShortName': schoolShortName,
        'schoolPrincipal': schoolPrincipal,
        'schoolCounty': schoolCounty,
        'schoolPhone': schoolPhone,
        'contractId': contractId,
        'groups': groups.map((g) => g.toJson()).toList(),
        'sections': sections.map((s) => s.toJson()).toList(),
      };

  static String _pickGuid(Map<String, dynamic> json) {
    for (final key in const [
      'contingent_guid',
      'contingentGuid',
      'person_id',
      'personId',
      'mesh_id',
    ]) {
      final v = json[key];
      if (v is String) {
        final s = v.trim();
        if (s.length > 8 && s.contains('-')) return s;
      }
    }
    return '';
  }

  factory ChildAccount.fromJson(Map<String, dynamic> json) {
    final school = json['school'] is Map
        ? Map<String, dynamic>.from(json['school'] as Map)
        : null;

    List<StudentSectionInfo> parseSections(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => StudentSectionInfo.fromJson(Map<String, dynamic>.from(m)))
          .where((s) => s.name.isNotEmpty && !s.isFake)
          .toList();
    }

    final rawContract = json['contract_id'] ?? json['contractId'];
    final contractId = rawContract is num
        ? rawContract.toInt()
        : int.tryParse('${rawContract ?? ''}');

    final fallbackGuid =
        (json['contingent_guid'] ?? json['contingentGuid'] ?? '').toString().trim();
    final guid = _pickGuid(json);

    return ChildAccount(
      id: (json['id'] as num?)?.toInt() ??
          (json['student_id'] as num?)?.toInt() ??
          (json['profile_id'] as num?)?.toInt() ??
          0,
      contingentGuid: guid.isNotEmpty ? guid : fallbackGuid,
      firstName: (json['first_name'] ?? json['firstName'] ?? '').toString().trim(),
      lastName: (json['last_name'] ?? json['lastName'] ?? '').toString().trim(),
      middleName:
          (json['middle_name'] ?? json['middleName'] ?? '').toString().trim(),
      birthDate:
          (json['birth_date'] ?? json['birthDate'] ?? '').toString().trim(),
      className:
          (json['class_name'] ?? json['className'] ?? '').toString().trim(),
      classUid: (json['class_uid'] ?? json['classUid'] ?? '').toString(),
      classUnitId: (json['class_unit_id'] as num?)?.toInt() ??
          (json['classUnitId'] as num?)?.toInt() ??
          0,
      schoolId: (school?['id'] as num?)?.toInt() ??
          (json['schoolId'] as num?)?.toInt() ??
          0,
      schoolName: (school?['name'] ??
              school?['short_name'] ??
              json['schoolName'] ??
              '')
          .toString()
          .trim(),
      schoolShortName:
          (school?['short_name'] ?? json['schoolShortName'] ?? '').toString().trim(),
      schoolPrincipal:
          (school?['principal'] ?? json['schoolPrincipal'] ?? '').toString().trim(),
      schoolCounty:
          (school?['county'] ?? json['schoolCounty'] ?? '').toString().trim(),
      schoolPhone:
          (school?['phone'] ?? json['schoolPhone'] ?? '').toString().trim(),
      contractId: contractId,
      groups: parseSections(json['groups']),
      sections: parseSections(json['sections']),
    );
  }
}

class StudentProfile {
  final int profileId;
  final int userId;
  final String role;
  final String firstName;
  final String lastName;
  final String middleName;
  final String birthDate;
  final String phone;
  final String email;
  final int? contractId;
  final String profileGuid;
  final List<ChildAccount> children;
  final int selectedChildIndex;

  const StudentProfile({
    required this.profileId,
    this.userId = 0,
    this.role = 'student',
    this.firstName = '',
    this.lastName = '',
    this.middleName = '',
    this.birthDate = '',
    this.phone = '',
    this.email = '',
    this.contractId,
    this.profileGuid = '',
    this.children = const [],
    this.selectedChildIndex = 0,
  });

  ChildAccount? get activeChild {
    if (children.isEmpty) return null;
    final idx = selectedChildIndex.clamp(0, children.length - 1);
    return children[idx];
  }

  int get effectiveStudentId =>
      activeChild?.id ?? (role == 'student' ? profileId : 0);

  String get effectiveGuid {
    final cg = activeChild?.contingentGuid ?? '';
    if (cg.isNotEmpty) return cg;
    return role == 'student' ? profileGuid : '';
  }

  String get displayName {
    final child = activeChild;
    if (child != null && child.fullName.isNotEmpty) return child.fullName;
    final joined = [lastName, firstName, middleName]
        .where((s) => s.trim().isNotEmpty)
        .join(' ');
    return joined.isNotEmpty ? joined : 'Ученик МЭШ';
  }

  String get initials {
    final child = activeChild;
    if (child != null) return child.initials;
    final a = lastName.trim().isNotEmpty ? lastName.trim()[0].toUpperCase() : '';
    final b = firstName.trim().isNotEmpty ? firstName.trim()[0].toUpperCase() : '';
    final res = '$a$b';
    return res.isNotEmpty ? res : 'М';
  }

  StudentProfile copyWith({
    int? selectedChildIndex,
    String? profileGuid,
    List<ChildAccount>? children,
  }) {
    return StudentProfile(
      profileId: profileId,
      userId: userId,
      role: role,
      firstName: firstName,
      lastName: lastName,
      middleName: middleName,
      birthDate: birthDate,
      phone: phone,
      email: email,
      contractId: contractId,
      profileGuid: profileGuid ?? this.profileGuid,
      children: children ?? this.children,
      selectedChildIndex: selectedChildIndex ?? this.selectedChildIndex,
    );
  }

  Map<String, dynamic> toJson() => {
        'profileId': profileId,
        'userId': userId,
        'role': role,
        'firstName': firstName,
        'lastName': lastName,
        'middleName': middleName,
        'birthDate': birthDate,
        'phone': phone,
        'email': email,
        'contractId': contractId,
        'profileGuid': profileGuid,
        'children': children.map((c) => c.toJson()).toList(),
        'selectedChildIndex': selectedChildIndex,
      };

  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    final p = json['profile'] is Map
        ? Map<String, dynamic>.from(json['profile'] as Map)
        : json;

    final profileId = (p['id'] as num?)?.toInt() ??
        (json['profileId'] as num?)?.toInt() ??
        (json['student_id'] as num?)?.toInt() ??
        0;
    final userId =
        (p['user_id'] as num?)?.toInt() ?? (json['userId'] as num?)?.toInt() ?? 0;

    final rawRole =
        (p['type'] ?? json['role'] ?? json['profile_type'] ?? 'student')
            .toString()
            .trim()
            .toLowerCase();
    final role = rawRole == 'parent' ? 'parent' : 'student';

    final firstName = (p['first_name'] ?? p['firstName'] ?? '').toString().trim();
    final lastName = (p['last_name'] ?? p['lastName'] ?? '').toString().trim();
    final middleName =
        (p['middle_name'] ?? p['middleName'] ?? '').toString().trim();
    final birthDate = (p['birth_date'] ?? p['birthDate'] ?? '').toString().trim();
    final phone = (p['phone'] ?? '').toString().trim();
    final email = (p['email'] ?? '').toString().trim();

    final rawContract = p['contract_id'] ?? json['contractId'];
    final contractId = rawContract is num
        ? rawContract.toInt()
        : int.tryParse('${rawContract ?? ''}');

    final profGuid = ChildAccount._pickGuid(p).isNotEmpty
        ? ChildAccount._pickGuid(p)
        : (ChildAccount._pickGuid(json).isNotEmpty
            ? ChildAccount._pickGuid(json)
            : (json['profileGuid'] ?? '').toString().trim());

    final rawChildren =
        (json['children'] as List?) ?? (p['children'] as List?) ?? const [];
    final children = rawChildren.whereType<Map>().map((c) {
      final parsed = ChildAccount.fromJson(Map<String, dynamic>.from(c));
      return parsed.copyWith(
        contingentGuid: parsed.contingentGuid.isNotEmpty
            ? parsed.contingentGuid
            : role == 'student'
                ? profGuid
                : '',
        contractId:
            parsed.contractId ?? (role == 'student' ? contractId : null),
      );
    }).toList();

    // If a student account response omits children[], synthesize the student entry from profile.
    if (children.isEmpty && profileId > 0 && role == 'student') {
      children.add(
        ChildAccount(
          id: profileId,
          contingentGuid: profGuid,
          firstName: firstName,
          lastName: lastName,
          middleName: middleName,
          birthDate: birthDate,
          className: (p['class_name'] ?? json['class_name'] ?? '').toString().trim(),
          classUnitId: (p['class_unit_id'] as num?)?.toInt() ?? 0,
          contractId: contractId,
        ),
      );
    }

    final resolvedGuid = profGuid.isNotEmpty
        ? profGuid
        : (children.isNotEmpty ? children.first.contingentGuid : '');

    return StudentProfile(
      profileId: profileId,
      userId: userId,
      role: role,
      firstName: firstName,
      lastName: lastName,
      middleName: middleName,
      birthDate: birthDate,
      phone: phone == 'null' ? '' : phone,
      email: email == 'null' ? '' : email,
      contractId: contractId,
      profileGuid: resolvedGuid,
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
  final int weight; // Strictly integer 1..5 in MESH (never 1.5)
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
    this.weight = 1,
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
    if (pointDate == null || pointDate!.trim().isEmpty) return false;
    final norm = MeshDateUtils.normalizeIsoDate(pointDate!);
    final parsed = DateTime.tryParse(norm);
    if (parsed == null) return false;
    final today = DateTime.now();
    final endOfPointDay =
        DateTime(parsed.year, parsed.month, parsed.day, 23, 59, 59);
    return today.isAfter(endOfPointDay);
  }

  bool get isControlWork {
    if (isExam || weight >= 3) return true;
    final cf = controlFormName.toLowerCase();
    return cf.contains('контрольн') ||
        cf.contains('диагностич') ||
        cf.contains('итогов') ||
        cf.contains('аттестац') ||
        cf.contains('экзамен') ||
        cf.contains('зачёт') ||
        cf.contains('зачет');
  }

  /// Numeric 2..5 value counted in average (points count as 2 only once expired).
  int? get countableValue {
    final v = numericValue;
    if (v != null && v >= 2 && v <= 5 && !isPoint) return v;
    if (isPoint && isPointExpired) return (v != null && v >= 2 && v <= 5) ? v : 2;
    return null;
  }

  bool get countsInAverage => countableValue != null;

  String get displayText {
    if (isPoint && (numericValue == null || numericValue == 0)) return '•';
    final r = rawValue.trim().replaceAll('*', '');
    if (r.isNotEmpty) return r;
    return numericValue?.toString() ?? '?';
  }

  /// Strict chronological ordering matching original MESH (oldest -> newest).
  static int compareChronological(MarkItem a, MarkItem b) {
    final da = MeshDateUtils.normalizeIsoDate(a.date);
    final db = MeshDateUtils.normalizeIsoDate(b.date);
    if (da.isNotEmpty && db.isNotEmpty) {
      final cmp = da.compareTo(db);
      if (cmp != 0) return cmp;
    } else if (da.isNotEmpty != db.isNotEmpty) {
      return da.isNotEmpty ? -1 : 1;
    }

    final ca = a.createdAt.trim();
    final cb = b.createdAt.trim();
    if (ca.isNotEmpty && cb.isNotEmpty) {
      final cmp = ca.compareTo(cb);
      if (cmp != 0) return cmp;
    }

    final ia = int.tryParse(a.id);
    final ib = int.tryParse(b.id);
    if (ia != null && ib != null) {
      return ia.compareTo(ib);
    }
    return a.id.compareTo(b.id);
  }

  /// Normalizes any raw weight into a valid positive MESH integer weight (1..5).
  static int normalizeWeight(dynamic rawWeight) {
    final d = rawWeight is num
        ? rawWeight.toDouble()
        : double.tryParse('${rawWeight ?? ''}') ?? 1.0;
    if (!d.isFinite || d <= 1.0) return 1;
    // Never produce fractional weights (e.g. 1.5 -> 2)
    return d.round().clamp(1, 5);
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
    String raw =
        (json['value'] ?? json['rawValue'] ?? json['name'] ?? '').toString().trim();
    if (raw.isEmpty && json['values'] is List && (json['values'] as List).isNotEmpty) {
      final firstVal = (json['values'] as List).first;
      if (firstVal is Map) {
        final grade = firstVal['grade'] is Map ? firstVal['grade'] as Map : null;
        raw = (firstVal['five'] ??
                grade?['five'] ??
                grade?['origin'] ??
                firstVal['name'] ??
                '')
            .toString()
            .trim();
      }
    }

    final rawPt = json['point_date'] ?? json['pointDate'];
    final ptDate = (rawPt != null && rawPt.toString().trim().isNotEmpty && rawPt.toString() != 'null')
        ? rawPt.toString().trim()
        : null;

    final isPt = json['is_point'] == true ||
        json['isPoint'] == true ||
        ptDate != null ||
        raw == '.' ||
        raw == '•' ||
        raw.endsWith('.');

    final historyList = json['history'] as List?;
    final corrected = json['has_correction'] == true ||
        json['hasCorrection'] == true ||
        (historyList != null && historyList.isNotEmpty) ||
        raw.contains('*') ||
        (json['comment']?.toString().toLowerCase().contains('исправ') ?? false);

    final cleaned = raw.replaceAll('.', '').replaceAll('*', '').trim();
    final parsedFloat = double.tryParse(cleaned.replaceAll(',', '.'));
    final numVal = (json['numericValue'] as num?)?.toInt() ??
        int.tryParse(cleaned) ??
        (parsedFloat != null && parsedFloat % 1 == 0 ? parsedFloat.toInt() : null);

    final w = normalizeWeight(json['weight']);

    final rawDate = (json['date'] ?? json['date_assigned'] ?? '').toString().trim();
    final rawCreated = (json['created_at'] ?? json['createdAt'] ?? '').toString().trim();
    final effectiveDate = rawDate.isNotEmpty
        ? MeshDateUtils.normalizeIsoDate(rawDate)
        : (rawCreated.isNotEmpty ? MeshDateUtils.normalizeIsoDate(rawCreated) : '');

    final rawComment = json['comment'];
    final comment = (rawComment != null && rawComment.toString() != 'null')
        ? rawComment.toString().trim()
        : '';

    return MarkItem(
      id: (json['id'] ?? '').toString(),
      subjectId: (json['subject_id'] as num?)?.toInt() ??
          (json['subjectId'] as num?)?.toInt() ??
          fallbackSubjectId,
      subjectName:
          (json['subject_name'] ?? json['subjectName'] ?? fallbackSubject).toString(),
      numericValue: numVal,
      rawValue: raw.isNotEmpty ? raw : (isPt ? '•' : (numVal?.toString() ?? '')),
      weight: w,
      date: effectiveDate,
      createdAt: rawCreated == 'null' ? '' : rawCreated,
      isPoint: isPt,
      pointDate: ptDate,
      hasCorrection: corrected,
      isExam: json['is_exam'] == true || json['isExam'] == true,
      controlFormName:
          (json['control_form_name'] ?? json['controlFormName'] ?? '').toString().trim(),
      comment: comment,
      isVirtual: json['isVirtual'] == true,
    );
  }
}

class SubjectPeriodInfo {
  final String title;
  final double average;
  final String dynamicTrend; // 'UP' | 'DOWN' | ''
  final String? fixedValue;
  final String startIso;
  final String endIso;
  final int? targetValue;
  final int? targetRemain;
  final List<MarkItem> marks; // Always sorted oldest -> newest

  const SubjectPeriodInfo({
    required this.title,
    this.average = 0.0,
    this.dynamicTrend = '',
    this.fixedValue,
    this.startIso = '',
    this.endIso = '',
    this.targetValue,
    this.targetRemain,
    this.marks = const [],
  });

  bool containsDate(DateTime date) {
    final s = DateTime.tryParse(MeshDateUtils.normalizeIsoDate(startIso));
    final e = DateTime.tryParse(MeshDateUtils.normalizeIsoDate(endIso));
    if (s == null || e == null) return false;
    final d = MeshDateUtils.dateOnly(date);
    return !d.isBefore(MeshDateUtils.dateOnly(s)) &&
        !d.isAfter(MeshDateUtils.dateOnly(e));
  }

  String get dateRangeLabel {
    final s = MeshDateUtils.formatDayMonthShort(startIso);
    final e = MeshDateUtils.formatDayMonthShort(endIso);
    if (s.isEmpty || e.isEmpty) return '';
    return '$s — $e';
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'average': average,
        'dynamicTrend': dynamicTrend,
        'fixedValue': fixedValue,
        'startIso': startIso,
        'endIso': endIso,
        'targetValue': targetValue,
        'targetRemain': targetRemain,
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
    final rawFixed = json['fixed_value'] ??
        json['fixedValue'] ??
        json['final_mark'] ??
        json['finalMark'];
    final fixed = (rawFixed != null && rawFixed.toString() != 'null')
        ? rawFixed.toString().trim()
        : '';
    final target = json['target'] is Map
        ? Map<String, dynamic>.from(json['target'] as Map)
        : null;

    final rawMarks = json['marks'] as List? ?? const [];
    final sortedMarks = rawMarks
        .whereType<Map>()
        .map((m) => MarkItem.fromJson(
              Map<String, dynamic>.from(m),
              fallbackSubject: subjectName,
              fallbackSubjectId: subjectId,
            ))
        .toList()
      ..sort(MarkItem.compareChronological);

    return SubjectPeriodInfo(
      title: (json['title'] ?? '').toString().trim(),
      average: avg,
      dynamicTrend: (json['dynamic'] ?? json['dynamicTrend'] ?? '').toString().trim(),
      fixedValue: fixed.isNotEmpty ? fixed : null,
      startIso: MeshDateUtils.normalizeIsoDate(
        (json['start_iso'] ?? json['startIso'] ?? json['start'] ?? '').toString(),
      ),
      endIso: MeshDateUtils.normalizeIsoDate(
        (json['end_iso'] ?? json['endIso'] ?? json['end'] ?? '').toString(),
      ),
      targetValue: (target?['value'] as num?)?.toInt() ??
          (json['targetValue'] as num?)?.toInt(),
      targetRemain: (target?['remain'] as num?)?.toInt() ??
          (json['targetRemain'] as num?)?.toInt(),
      marks: sortedMarks,
    );
  }
}

class SubjectMarksSummary {
  final int subjectId;
  final String subjectName;
  final double serverAverage;
  final String dynamicTrend;
  final String? finalMark;
  final String? yearMark;
  final List<MarkItem> marks; // Current/default chronological marks (oldest -> newest)
  final List<SubjectPeriodInfo> periods; // Sorted chronologically by startIso

  const SubjectMarksSummary({
    required this.subjectId,
    required this.subjectName,
    this.serverAverage = 0.0,
    this.dynamicTrend = '',
    this.finalMark,
    this.yearMark,
    this.marks = const [],
    this.periods = const [],
  });

  /// Resolves the active study period for [reference] (defaults to today):
  /// 1. Exact date match (`startIso <= ref <= endIso`) — even if a new trimester
  ///    just started and has 0 marks yet, returns that new period so UI cleanly
  ///    shows «нет оценок» until the first mark arrives.
  /// 2. Between-trimester break (`ref > prev.endIso` and `ref < next.startIso`):
  ///    returns the most recently started period (e.g. finished Trimester 1 with
  ///    its posted final mark) until `next.startIso` begins.
  /// 3. Fallback: latest period with marks or final mark, else first period.
  SubjectPeriodInfo? activePeriod([DateTime? reference]) {
    if (periods.isEmpty) return null;
    final ref = MeshDateUtils.dateOnly(reference ?? DateTime.now());
    for (final p in periods) {
      if (p.containsDate(ref)) return p;
    }
    SubjectPeriodInfo? latestStarted;
    for (final p in periods) {
      final s = DateTime.tryParse(MeshDateUtils.normalizeIsoDate(p.startIso));
      if (s != null && !MeshDateUtils.dateOnly(s).isAfter(ref)) {
        latestStarted = p;
      }
    }
    if (latestStarted != null) return latestStarted;
    for (var i = periods.length - 1; i >= 0; i--) {
      if (periods[i].marks.isNotEmpty ||
          (periods[i].fixedValue != null && periods[i].fixedValue!.isNotEmpty)) {
        return periods[i];
      }
    }
    return periods.first;
  }

  /// True when at least one period or the academic year has a posted final mark.
  bool get hasAnyFinalMark {
    if (yearMark != null && yearMark!.trim().isNotEmpty) return true;
    if (finalMark != null && finalMark!.trim().isNotEmpty) return true;
    return periods.any(
      (p) => p.fixedValue != null && p.fixedValue!.trim().isNotEmpty,
    );
  }

  /// Collects all unique marks across all periods (or direct marks), strictly chronological.
  List<MarkItem> get allChronologicalMarks {
    if (periods.isEmpty) {
      final copy = List<MarkItem>.from(marks)..sort(MarkItem.compareChronological);
      return copy;
    }
    final seen = <String>{};
    final out = <MarkItem>[];
    for (final p in periods) {
      for (final m in p.marks) {
        final key = m.id.isNotEmpty ? m.id : '${m.date}_${m.rawValue}_${out.length}';
        if (seen.add(key)) out.add(m);
      }
    }
    if (out.isEmpty && marks.isNotEmpty) {
      out.addAll(marks);
    }
    out.sort(MarkItem.compareChronological);
    return out;
  }

  Map<String, dynamic> toJson() => {
        'subjectId': subjectId,
        'subjectName': subjectName,
        'serverAverage': serverAverage,
        'dynamicTrend': dynamicTrend,
        'finalMark': finalMark,
        'yearMark': yearMark,
        'marks': marks.map((m) => m.toJson()).toList(),
        'periods': periods.map((p) => p.toJson()).toList(),
      };

  factory SubjectMarksSummary.fromJson(Map<String, dynamic> json) {
    final sId = (json['subject_id'] as num?)?.toInt() ??
        (json['subjectId'] as num?)?.toInt() ??
        0;
    final sName =
        (json['subject_name'] ?? json['subjectName'] ?? 'Предмет').toString().trim();

    final rawPeriods = json['periods'] as List? ?? const [];
    final periods = rawPeriods
        .whereType<Map>()
        .map((p) => SubjectPeriodInfo.fromJson(
              Map<String, dynamic>.from(p),
              subjectName: sName,
              subjectId: sId,
            ))
        .toList()
      ..sort((a, b) => a.startIso.compareTo(b.startIso));

    SubjectPeriodInfo? current;
    if (periods.isNotEmpty) {
      final now = MeshDateUtils.dateOnly(DateTime.now());
      for (final p in periods) {
        if (p.containsDate(now)) {
          current = p;
          break;
        }
      }
      if (current == null) {
        for (final p in periods) {
          final s =
              DateTime.tryParse(MeshDateUtils.normalizeIsoDate(p.startIso));
          if (s != null && !MeshDateUtils.dateOnly(s).isAfter(now)) {
            current = p;
          }
        }
      }
      if (current == null) {
        for (var i = periods.length - 1; i >= 0; i--) {
          if (periods[i].marks.isNotEmpty ||
              (periods[i].fixedValue?.isNotEmpty ?? false)) {
            current = periods[i];
            break;
          }
        }
        current ??= periods.first;
      }
    }

    final rawDirectMarks = json['marks'] as List? ?? const [];
    final directMarks = rawDirectMarks
        .whereType<Map>()
        .map((m) => MarkItem.fromJson(
              Map<String, dynamic>.from(m),
              fallbackSubject: sName,
              fallbackSubjectId: sId,
            ))
        .toList()
      ..sort(MarkItem.compareChronological);

    // When periods are present, prefer the active period's own marks & final mark
    // so cached data never bleeds a closed trimester's marks into a new trimester.
    final resolvedMarks = current != null
        ? List<MarkItem>.from(current.marks)
        : directMarks;

    final rawAvg = current != null
        ? current.average
        : (json['average'] ?? json['serverAverage'] ?? json['average_by_all']);
    final avg = rawAvg is num
        ? rawAvg.toDouble()
        : double.tryParse((rawAvg?.toString() ?? '').replaceAll(',', '.')) ??
            (current?.average ?? 0.0);

    final rawFixed = current != null
        ? current.fixedValue
        : (json['fixed_value'] ?? json['final_mark'] ?? json['finalMark']);
    final fixed = (rawFixed != null && rawFixed.toString() != 'null')
        ? rawFixed.toString().trim()
        : '';

    final rawYear =
        json['year_mark'] ?? json['yearMark'] ?? json['annual_mark'];
    final year = (rawYear != null && rawYear.toString() != 'null')
        ? rawYear.toString().trim()
        : '';

    final trend =
        (json['dynamic'] ?? json['dynamicTrend'] ?? current?.dynamicTrend ?? '')
            .toString()
            .trim();

    return SubjectMarksSummary(
      subjectId: sId,
      subjectName: sName,
      serverAverage: avg,
      dynamicTrend: trend,
      finalMark: fixed.isNotEmpty ? fixed : null,
      yearMark: year.isNotEmpty ? year : null,
      marks: resolvedMarks,
      periods: periods,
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
  final String lessonTopic;
  final String teacherName;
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
    this.lessonTopic = '',
    this.teacherName = '',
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
    final totals = (cr?['marks_distributions'] ?? cr?['total']) as List?;
    if (totals != null) {
      for (final item in totals) {
        if (item is Map) {
          final mv = item['mark_value'];
          final v = mv is Map
              ? int.tryParse((mv['five'] ?? mv['origin'] ?? '').toString()) ?? 0
              : int.tryParse((mv ?? '').toString()) ?? 0;
          final n = (item['number_of_students'] as num?)?.toInt() ??
              (item['count'] as num?)?.toInt() ??
              0;
          if (v >= 2 && v <= 5 && n > 0) {
            dist.add(ClassMarkDistribution(markValue: v, count: n));
          }
        }
      }
    }
    dist.sort((a, b) => b.markValue.compareTo(a.markValue));

    final history = json['history'] as List?;
    String? prev;
    if (history != null && history.isNotEmpty && history.first is Map) {
      final h = history.first as Map;
      prev = (h['value'] ?? h['old_value'])?.toString();
    }

    final teacher = json['teacher'] as Map?;
    final teacherName = teacher != null
        ? [
            teacher['last_name'],
            teacher['first_name'],
            teacher['middle_name'],
          ]
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .map((e) => e.toString().trim())
            .join(' ')
        : '';

    final activity = json['activity'] as Map?;
    final topic = (activity?['lesson_topic'] ?? activity?['schedule_item_topic'] ?? '')
        .toString()
        .trim();

    final rawComment = json['comment'];
    final comment = (rawComment != null && rawComment.toString() != 'null')
        ? rawComment.toString().trim()
        : '';

    final rawPt = json['point_date'];
    final ptDate = (rawPt != null && rawPt.toString() != 'null' && rawPt.toString().trim().isNotEmpty)
        ? rawPt.toString().trim()
        : null;

    return MarkDetails(
      id: (json['id'] ?? '').toString(),
      controlFormName: (json['control_form_name'] ?? '').toString().trim(),
      lessonTopic: topic,
      teacherName: teacherName,
      comment: comment,
      createdAt: (json['created_at'] ?? '').toString(),
      updatedAt: json['updated_at']?.toString(),
      previousValue: prev,
      isPoint: json['is_point'] == true,
      pointDate: ptDate,
      classDistribution: dist,
    );
  }
}

class CdzMaterial {
  final String id;
  final String uuid;
  final String title;
  final String type;
  final String typeName;
  final int actionId; // In real MESH: 1 = Выполнить (test), 2 = Изучить (learn)
  final String actionName;
  final String selectedMode; // 'execute' | 'learn'
  final String purpose; // 'for_home' | 'for_lesson'
  final String launchUrl;
  final String viewUrl;
  final int? homeworkEntryId;
  final int? homeworkEntryStudentId;

  const CdzMaterial({
    required this.id,
    this.uuid = '',
    required this.title,
    this.type = '',
    this.typeName = '',
    this.actionId = 0,
    this.actionName = '',
    this.selectedMode = '',
    this.purpose = 'for_home',
    this.launchUrl = '',
    this.viewUrl = '',
    this.homeworkEntryId,
    this.homeworkEntryStudentId,
  });

  /// Returns true when a material object in `additional_materials` is actually a teacher file attachment.
  static bool isAttachmentEntry(Map<String, dynamic> json) {
    final t = (json['type'] ?? '').toString().trim().toLowerCase();
    if (t == 'attachments' || t == 'attachment' || t == 'file') return true;
    final urls = json['urls'] as List? ?? const [];
    for (final u in urls) {
      if (u is Map) {
        final ut = (u['type'] ?? '').toString().toLowerCase();
        final uv = (u['url'] ?? '').toString().toLowerCase();
        if (ut == 'file_link' || uv.contains('/ej/attachments/files/')) {
          return true;
        }
      }
    }
    return false;
  }

  /// Returns false for bare unsigned `/exam/challenge/` URLs that require `/homeworks/launch`.
  static bool isSafeDirectUrl(String url) {
    final u = url.trim();
    if (u.isEmpty) return false;
    final lower = u.toLowerCase();
    if (lower.contains('/api/launcher/v1/launch')) return true;
    if (lower.contains('/exam/challenge/') &&
        !lower.contains('context=') &&
        !lower.contains('registration=')) {
      return false;
    }
    return lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('/');
  }

  /// Exact MESH + extension v2.2.0 distinction between ЦДЗ tests and study materials:
  /// action_id == 1 ("Выполнить") / test_spec_binding / game_app = test;
  /// action_id == 2 ("Изучить") / atomic_object / lesson_template / learn = secondary material.
  bool get isSecondaryMaterial {
    final t = type.toLowerCase();
    final m = selectedMode.toLowerCase();
    final an = actionName.toLowerCase();

    // Explicit test types always stay tests
    if (t.contains('test') || t == 'game_app' || t == 'exam' || t == 'challenge') {
      return false;
    }
    if (actionId == 1 || m == 'execute' || an.contains('выполн')) {
      if (t == 'atomic_object' || t == 'lesson_template' || t == 'video') {
        return true;
      }
      return false;
    }
    if (actionId == 2 ||
        m == 'learn' ||
        purpose == 'for_lesson' ||
        an.contains('изуч')) {
      return true;
    }
    return t == 'atomic_object' ||
        t == 'lesson_template' ||
        t == 'video' ||
        t == 'electronic_book';
  }

  bool get isTest {
    if (isSecondaryMaterial) return false;
    final t = type.toLowerCase();
    final m = selectedMode.toLowerCase();
    return actionId == 1 ||
        t.contains('test') ||
        t == 'game_app' ||
        t == 'exam' ||
        t == 'challenge' ||
        m == 'execute' ||
        uuid.isNotEmpty;
  }

  String get lookupKey => uuid.isNotEmpty ? uuid : id;

  String get bestDirectUrl {
    if (isSafeDirectUrl(launchUrl)) return launchUrl;
    if (isSafeDirectUrl(viewUrl)) return viewUrl;
    return '';
  }

  CdzMaterial copyWith({
    String? title,
    String? type,
    String? typeName,
    int? actionId,
    String? actionName,
    String? selectedMode,
    String? launchUrl,
    String? viewUrl,
    int? homeworkEntryId,
    int? homeworkEntryStudentId,
  }) {
    return CdzMaterial(
      id: id,
      uuid: uuid,
      title: title ?? this.title,
      type: type ?? this.type,
      typeName: typeName ?? this.typeName,
      actionId: actionId ?? this.actionId,
      actionName: actionName ?? this.actionName,
      selectedMode: selectedMode ?? this.selectedMode,
      purpose: purpose,
      launchUrl: launchUrl ?? this.launchUrl,
      viewUrl: viewUrl ?? this.viewUrl,
      homeworkEntryId: homeworkEntryId ?? this.homeworkEntryId,
      homeworkEntryStudentId:
          homeworkEntryStudentId ?? this.homeworkEntryStudentId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'uuid': uuid,
        'title': title,
        'type': type,
        'typeName': typeName,
        'actionId': actionId,
        'actionName': actionName,
        'selectedMode': selectedMode,
        'purpose': purpose,
        'launchUrl': launchUrl,
        'viewUrl': viewUrl,
        'homeworkEntryId': homeworkEntryId,
        'homeworkEntryStudentId': homeworkEntryStudentId,
      };

  factory CdzMaterial.fromJson(
    Map<String, dynamic> json, {
    int? homeworkEntryId,
    int? homeworkEntryStudentId,
    String? fallbackMode,
    String fallbackPurpose = 'for_home',
  }) {
    final urls = json['urls'] as List? ?? const [];
    var launch = (json['launch_url'] ?? json['launchUrl'] ?? json['url'] ?? '')
        .toString()
        .trim();
    var view = (json['view_url'] ?? json['viewUrl'] ?? '').toString().trim();

    for (final rawU in urls) {
      if (rawU is! Map) continue;
      final uStr = (rawU['url'] ?? '').toString().trim();
      if (uStr.isEmpty || uStr == 'null') continue;
      final uType = (rawU['type'] ?? '').toString().toLowerCase();
      if (uType == 'launch' && launch.isEmpty) {
        launch = uStr;
      } else if (uType == 'view' && view.isEmpty) {
        view = uStr;
      } else if (launch.isEmpty && view.isEmpty) {
        launch = uStr;
      }
    }

    final rawId = (json['id'] ?? '').toString().trim();
    final rawUuid = (json['uuid'] ?? '').toString().trim();
    final cleanId = rawId == 'null' ? '' : rawId;
    final cleanUuid = rawUuid == 'null' ? '' : rawUuid;

    final rawMode =
        (json['selected_mode'] ?? json['selectedMode'] ?? fallbackMode ?? '')
            .toString()
            .trim();

    return CdzMaterial(
      id: cleanId,
      uuid: cleanUuid,
      title: (json['title'] ?? json['name'] ?? json['type_name'] ?? 'Материал ЦДЗ')
          .toString()
          .trim(),
      type: (json['type'] ?? '').toString().trim(),
      typeName: (json['type_name'] ?? json['typeName'] ?? '').toString().trim(),
      actionId: (json['action_id'] as num?)?.toInt() ??
          (json['actionId'] as num?)?.toInt() ??
          0,
      actionName:
          (json['action_name'] ?? json['actionName'] ?? '').toString().trim(),
      selectedMode: rawMode == 'null' ? '' : rawMode,
      purpose: (json['purpose'] ?? fallbackPurpose).toString().trim(),
      launchUrl: launch == 'null' ? '' : launch,
      viewUrl: view == 'null' ? '' : view,
      homeworkEntryId:
          homeworkEntryId ?? (json['homeworkEntryId'] as num?)?.toInt(),
      homeworkEntryStudentId: homeworkEntryStudentId ??
          (json['homework_entry_student_id'] as num?)?.toInt() ??
          (json['homeworkEntryStudentId'] as num?)?.toInt(),
    );
  }
}

class LrsResult {
  final String materialId;
  final String status; // 'passed' | 'completed' | 'in_progress' | 'unknown'
  final bool passed;
  final double? correct;
  final double? total;
  final int? percent;
  final String urlDetails;
  final String improveUrl;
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
    this.improveUrl = '',
    this.attempts = 0,
    this.durationSeconds = 0,
  });

  bool get isCompleted =>
      passed ||
      status == 'passed' ||
      status == 'completed' ||
      status == '2' ||
      percent != null;

  String get badgeText {
    if (!isCompleted) return 'В процессе';
    if (correct != null && total != null && total! > 0) {
      final cStr = correct! % 1 == 0
          ? correct!.toInt().toString()
          : correct!.toStringAsFixed(1);
      final tStr = total! % 1 == 0
          ? total!.toInt().toString()
          : total!.toStringAsFixed(1);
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
        'improveUrl': improveUrl,
        'attempts': attempts,
        'durationSeconds': durationSeconds,
      };

  static double? _roundScore(dynamic v) {
    if (v == null) return null;
    final n = v is num ? v.toDouble() : double.tryParse(v.toString());
    if (n == null || !n.isFinite) return null;
    return (n * 100.0).round() / 100.0;
  }

  static double? _sumItems(dynamic items, String field) {
    if (items is! List || items.isEmpty) return null;
    var sum = 0.0;
    var any = false;
    for (final it in items) {
      if (it is Map && it[field] != null) {
        final v = _roundScore(it[field]);
        if (v != null) {
          sum += v;
          any = true;
        }
      }
    }
    return any ? (sum * 100.0).round() / 100.0 : null;
  }

  /// Exact 1:1 port of extension v2.2.0 `parseLrsResultsResponse` for `/api/lrs/v2/results`.
  static LrsResult? fromApiResponse(
    dynamic data, {
    required String materialId,
  }) {
    final List rawList;
    if (data is Map && data['content'] is List) {
      rawList = data['content'] as List;
    } else if (data is List) {
      rawList = data;
    } else {
      return null;
    }

    final rows = rawList
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    if (rows.isEmpty) return null;

    final valid = rows.where((r) => r['status'] != null).toList();
    final pool = List<Map<String, dynamic>>.from(valid.isNotEmpty ? valid : rows);
    pool.sort((a, b) {
      final sa = ((a['status'] as num?)?.toInt() == 2) ? 1 : 0;
      final sb = ((b['status'] as num?)?.toInt() == 2) ? 1 : 0;
      if (sb != sa) return sb - sa;
      final pa = _roundScore(a['score'] ?? a['recommended_mark']) ?? -1.0;
      final pb = _roundScore(b['score'] ?? b['recommended_mark']) ?? -1.0;
      return pb.compareTo(pa);
    });

    final best = pool.first;
    var points = _roundScore(best['score'] ?? best['recommended_mark']);
    var totalPoints =
        _roundScore(best['max_score'] ?? best['recommended_mark_scale']);
    points ??= _sumItems(best['items'], 'score');
    totalPoints ??= _sumItems(best['items'], 'max_score');

    final percent = (points != null && totalPoints != null && totalPoints > 0)
        ? ((points / totalPoints) * 100.0).round()
        : null;

    final byDate = List<Map<String, dynamic>>.from(rows)
      ..sort(
        (a, b) => (b['started_at'] ?? '')
            .toString()
            .compareTo((a['started_at'] ?? '').toString()),
      );
    final latest = byDate.first;

    final statusCode = (best['status'] as num?)?.toInt();
    final completed = statusCode == 2 || best['success'] == true || percent != null;

    return LrsResult(
      materialId: materialId,
      status: completed ? 'completed' : 'in_progress',
      passed: best['success'] == true || (percent != null && percent >= 50),
      correct: points,
      total: totalPoints,
      percent: percent,
      urlDetails: (best['url_details'] ?? '').toString().trim(),
      improveUrl: (latest['url_improve'] ?? '').toString().trim(),
      attempts: rows.length,
      durationSeconds: (best['duration'] as num?)?.toInt() ?? 0,
    );
  }

  factory LrsResult.fromJson(Map<String, dynamic> json) {
    final scoreMap = json['score'] is Map ? json['score'] as Map : null;
    final raw = _roundScore(
      scoreMap != null
          ? scoreMap['raw']
          : (json['score'] ?? json['correct'] ?? json['recommended_mark']),
    );
    final max = _roundScore(
      scoreMap != null
          ? scoreMap['max']
          : (json['max_score'] ?? json['total'] ?? json['recommended_mark_scale']),
    );
    int? pct = (json['percent'] as num?)?.toInt();
    if (pct == null && scoreMap?['scaled'] is num) {
      pct = ((scoreMap!['scaled'] as num).toDouble() * 100).round();
    } else if (pct == null && raw != null && max != null && max > 0) {
      pct = ((raw / max) * 100).round();
    }

    final statusRaw = (json['status'] ?? '').toString().toLowerCase();
    final isPassed = json['passed'] == true ||
        json['success'] == true ||
        statusRaw == 'passed' ||
        statusRaw == 'completed' ||
        statusRaw == '2' ||
        (pct != null && pct >= 50);

    return LrsResult(
      materialId: (json['material_id'] ??
              json['materialId'] ??
              json['object_id'] ??
              json['id'] ??
              '')
          .toString(),
      status: statusRaw.isEmpty ? (isPassed ? 'passed' : 'unknown') : statusRaw,
      passed: isPassed,
      correct: raw,
      total: max,
      percent: pct,
      urlDetails: (json['url_details'] ?? json['urlDetails'] ?? '').toString(),
      improveUrl: (json['url_improve'] ?? json['improveUrl'] ?? '').toString(),
      attempts: (json['attempts'] as num?)?.toInt() ?? 1,
      durationSeconds: (json['duration'] as num?)?.toInt() ??
          (json['durationSeconds'] as num?)?.toInt() ??
          0,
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

  factory LessonAttachment.fromJson(
    Map<String, dynamic> json, {
    int? homeworkEntryStudentId,
  }) {
    final id = (json['file_id'] ?? json['fileId'] ?? json['id'] ?? '').toString();
    var url = (json['url'] ??
            json['link'] ??
            json['download_url'] ??
            json['path'] ??
            '')
        .toString()
        .trim();

    if (url.isEmpty && json['urls'] is List) {
      for (final u in (json['urls'] as List)) {
        if (u is Map) {
          final candidate = (u['url'] ?? '').toString().trim();
          if (candidate.isNotEmpty && candidate != 'null') {
            url = candidate;
            break;
          }
        }
      }
    }

    if (url.isEmpty && id.isNotEmpty && homeworkEntryStudentId != null) {
      url =
          'https://school.mos.ru/api/family/mobile/v1/homeworks/$homeworkEntryStudentId/attachment/$id';
    }

    var name = (json['name'] ??
            json['title'] ??
            json['file_name'] ??
            json['fileName'] ??
            '')
        .toString()
        .trim();
    if (name.isEmpty && url.isNotEmpty) {
      final uri = Uri.tryParse(url);
      if (uri != null && uri.pathSegments.isNotEmpty) {
        try {
          name = Uri.decodeComponent(uri.pathSegments.last);
        } catch (_) {
          name = uri.pathSegments.last;
        }
      }
    }

    return LessonAttachment(
      id: id,
      name: name.isNotEmpty ? name : 'Файл',
      url: url,
    );
  }
}

class LessonItem {
  final String id;
  final String sourceId;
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
  final bool isMissed;
  final String source; // 'PLAN' | 'EC' | 'AE' | 'EVENTS'
  final String courseLessonType; // e.g. 'THEMATIC_TEST', 'CONTROL'
  final String linkToJoin;
  final String lessonTopic;
  final List<String> egeTasks;
  final String homeworkText;
  final int? homeworkEntryId;
  final int? homeworkEntryStudentId;
  final bool homeworkDone;
  final int hwCountExecute;
  final int hwCountLearn;
  final List<LessonAttachment> attachments;
  final List<CdzMaterial> materials;
  final Map<String, LrsResult> lrsResults;
  final List<MarkItem> marks;
  final bool detailsLoaded;
  /// Ephemeral wire provenance. Deliberately absent from toJson/fromJson, so
  /// offline cache or merged detail cards cannot masquerade as fresh evidence.
  final bool officialTimetableEvidence;

  const LessonItem({
    required this.id,
    this.sourceId = '',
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
    this.isMissed = false,
    this.source = 'PLAN',
    this.courseLessonType = '',
    this.linkToJoin = '',
    this.lessonTopic = '',
    this.egeTasks = const [],
    this.homeworkText = '',
    this.homeworkEntryId,
    this.homeworkEntryStudentId,
    this.homeworkDone = false,
    this.hwCountExecute = 0,
    this.hwCountLearn = 0,
    this.attachments = const [],
    this.materials = const [],
    this.lrsResults = const {},
    this.marks = const [],
    this.detailsLoaded = false,
    this.officialTimetableEvidence = false,
  });

  String get scheduleItemId {
    final candidate = sourceId.isNotEmpty ? sourceId : id;
    return candidate.replaceAll(RegExp(r'[^0-9]'), '');
  }

  bool get isClassHour =>
      RegExp(r'разговоры\s+о\s+важном', caseSensitive: false)
          .hasMatch(subjectName);

  bool get isExtracurricular =>
      !isClassHour &&
      (source == 'AE' ||
          source == 'EC' ||
          source == 'EVENTS' ||
          source == 'OLYMPIAD');

  String? get controlBadgeLabel {
    final t = courseLessonType.trim().toUpperCase();
    if (t.isEmpty || t == 'NORMAL' || t == 'NULL') return null;
    if (t.contains('CONTROL') || t.contains('THEMATIC_TEST') || t.contains('TEST')) {
      return 'Контрольная работа';
    }
    if (t.contains('DIAGNOSTIC')) return 'Диагностическая работа';
    if (t.contains('INDEPENDENT')) return 'Самостоятельная работа';
    if (t.contains('LAB')) return 'Лабораторная работа';
    if (t.contains('PRACTIC')) return 'Практическая работа';
    if (t.contains('EXAM') || t.contains('ATTEST')) return 'Аттестация';
    if (t.contains('DICTATION')) return 'Диктант';
    if (t.contains('ESSAY') || t.contains('COMPOSITION')) return 'Сочинение';
    return null;
  }

  String? get sourceBadgeLabel {
    if (isClassHour) return null;
    switch (source) {
      case 'AE':
        return 'Доп. образование';
      case 'EC':
        return 'Внеурочная деятельность';
      case 'EVENTS':
      case 'AFISHA':
      case 'ORGANIZER':
        return 'Событие';
      case 'OLYMPIAD':
        return 'Олимпиада';
      case 'PROF':
        return 'Профориентация';
      default:
        return null;
    }
  }

  /// True for after-school / non-curriculum MESH items (`AE`, `EC`, `EVENTS`, etc.).
  bool get isExtraEvent =>
      !isClassHour && source.isNotEmpty && source != 'PLAN';

  /// Stable signature for hiding an unwanted recurring after-school MESH event.
  String get hideSignature =>
      '$source|${subjectName.trim().toLowerCase()}|$startTime';

  List<CdzMaterial> get testMaterials =>
      materials.where((m) => m.isTest).toList();
  List<CdzMaterial> get secondaryMaterials =>
      materials.where((m) => !m.isTest).toList();

  LessonItem copyWith({
    String? teacherName,
    bool? isReplacement,
    String? room,
    String? address,
    String? courseLessonType,
    String? linkToJoin,
    String? lessonTopic,
    List<String>? egeTasks,
    String? homeworkText,
    int? homeworkEntryId,
    int? homeworkEntryStudentId,
    bool? homeworkDone,
    int? hwCountExecute,
    int? hwCountLearn,
    List<LessonAttachment>? attachments,
    List<CdzMaterial>? materials,
    Map<String, LrsResult>? lrsResults,
    List<MarkItem>? marks,
    bool? detailsLoaded,
  }) {
    return LessonItem(
      id: id,
      sourceId: sourceId,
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
      isMissed: isMissed,
      source: source,
      courseLessonType: courseLessonType ?? this.courseLessonType,
      linkToJoin: linkToJoin ?? this.linkToJoin,
      lessonTopic: lessonTopic ?? this.lessonTopic,
      egeTasks: egeTasks ?? this.egeTasks,
      homeworkText: homeworkText ?? this.homeworkText,
      homeworkEntryId: homeworkEntryId ?? this.homeworkEntryId,
      homeworkEntryStudentId:
          homeworkEntryStudentId ?? this.homeworkEntryStudentId,
      homeworkDone: homeworkDone ?? this.homeworkDone,
      hwCountExecute: hwCountExecute ?? this.hwCountExecute,
      hwCountLearn: hwCountLearn ?? this.hwCountLearn,
      attachments: attachments ?? this.attachments,
      materials: materials ?? this.materials,
      lrsResults: lrsResults ?? this.lrsResults,
      marks: marks ?? this.marks,
      detailsLoaded: detailsLoaded ?? this.detailsLoaded,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sourceId': sourceId,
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
        'isMissed': isMissed,
        'source': source,
        'courseLessonType': courseLessonType,
        'linkToJoin': linkToJoin,
        'lessonTopic': lessonTopic,
        'egeTasks': egeTasks,
        'homeworkText': homeworkText,
        'homeworkEntryId': homeworkEntryId,
        'homeworkEntryStudentId': homeworkEntryStudentId,
        'homeworkDone': homeworkDone,
        'hwCountExecute': hwCountExecute,
        'hwCountLearn': hwCountLearn,
        'attachments': attachments.map((a) => a.toJson()).toList(),
        'materials': materials.map((m) => m.toJson()).toList(),
        'lrsResults': lrsResults.map((k, v) => MapEntry(k, v.toJson())),
        'marks': marks.map((m) => m.toJson()).toList(),
        'detailsLoaded': detailsLoaded,
      };

  factory LessonItem.fromJson(Map<String, dynamic> json) {
    final rawLrs = json['lrsResults'] as Map? ?? const {};
    final parsedLrs = <String, LrsResult>{};
    rawLrs.forEach((k, v) {
      if (v is Map) {
        parsedLrs[k.toString()] =
            LrsResult.fromJson(Map<String, dynamic>.from(v));
      }
    });

    return LessonItem(
      id: (json['id'] ?? '').toString(),
      sourceId: (json['sourceId'] ?? '').toString(),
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
      isMissed: json['isMissed'] == true,
      source: (json['source'] ?? 'PLAN').toString(),
      courseLessonType: (json['courseLessonType'] ?? '').toString(),
      linkToJoin: (json['linkToJoin'] ?? '').toString(),
      lessonTopic: (json['lessonTopic'] ?? '').toString(),
      egeTasks: (json['egeTasks'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      homeworkText: (json['homeworkText'] ?? '').toString(),
      homeworkEntryId: (json['homeworkEntryId'] as num?)?.toInt(),
      homeworkEntryStudentId: (json['homeworkEntryStudentId'] as num?)?.toInt(),
      homeworkDone: json['homeworkDone'] == true,
      hwCountExecute: (json['hwCountExecute'] as num?)?.toInt() ?? 0,
      hwCountLearn: (json['hwCountLearn'] as num?)?.toInt() ?? 0,
      attachments: (json['attachments'] as List? ?? const [])
          .whereType<Map>()
          .map((a) => LessonAttachment.fromJson(Map<String, dynamic>.from(a)))
          .toList(),
      materials: (json['materials'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => CdzMaterial.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      lrsResults: parsedLrs,
      marks: (json['marks'] as List? ?? const [])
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

    final rawDue = (json['date_prepared_for'] ??
            json['date'] ??
            json['dueDate'] ??
            json['lesson_date_time'] ??
            '')
        .toString();
    final normalizedDue = MeshDateUtils.normalizeIsoDate(rawDue);

    final attachments = <LessonAttachment>[];
    for (final rawAtt in (json['attachments'] as List? ?? const [])) {
      if (rawAtt is Map) {
        attachments.add(
          LessonAttachment.fromJson(
            Map<String, dynamic>.from(rawAtt),
            homeworkEntryStudentId: entryStudId,
          ),
        );
      }
    }

    final materials = <CdzMaterial>[];
    final rawMats = (json['materials'] as List?) ??
        (json['additional_materials'] as List?) ??
        const [];
    for (final rawMat in rawMats) {
      if (rawMat is! Map) continue;
      final m = Map<String, dynamic>.from(rawMat);
      if (CdzMaterial.isAttachmentEntry(m)) {
        attachments.add(
          LessonAttachment.fromJson(m, homeworkEntryStudentId: entryStudId),
        );
      } else {
        final parsed = CdzMaterial.fromJson(
          m,
          homeworkEntryId: entryId,
          homeworkEntryStudentId: entryStudId,
        );
        if (parsed.uuid.isNotEmpty || parsed.title.isNotEmpty) {
          materials.add(parsed);
        }
      }
    }

    final desc = (json['homework'] ?? json['description'] ?? '').toString().trim();

    return HomeworkItem(
      id: (json['id'] ?? entryStudId ?? entryId ?? '').toString(),
      homeworkEntryStudentId: entryStudId,
      homeworkEntryId: entryId,
      lessonId:
          (json['lesson_id'] as num?)?.toInt() ?? (json['lessonId'] as num?)?.toInt(),
      subjectId: (json['subject_id'] as num?)?.toInt() ??
          (json['subjectId'] as num?)?.toInt() ??
          0,
      subjectName:
          (json['subject_name'] ?? json['subjectName'] ?? 'Предмет').toString().trim(),
      description: desc == 'null' ? '' : desc,
      assignedDate: MeshDateUtils.normalizeIsoDate(
        (json['date_assigned_on'] ?? json['assignedDate'] ?? '').toString(),
      ),
      dueDate: normalizedDue,
      isDone: json['is_done'] == true || json['isDone'] == true,
      teacherName: (json['teacherName'] ?? '').toString(),
      attachments: attachments,
      materials: materials,
    );
  }
}

class MealDish {
  final String name;
  final int weightGram;
  final String weightText;
  final int calories;
  final String category;

  const MealDish({
    required this.name,
    this.weightGram = 0,
    this.weightText = '',
    this.calories = 0,
    this.category = '',
  });

  String get displayWeight {
    if (weightGram > 0) return '$weightGram г';
    if (weightText.isEmpty) return '';
    return RegExp(r'[а-яa-z]', caseSensitive: false).hasMatch(weightText)
        ? weightText
        : '$weightText г';
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'weightGram': weightGram,
        'weightText': weightText,
        'calories': calories,
        'category': category,
      };

  factory MealDish.fromJson(Map<String, dynamic> json) {
    // Unwrap `complexItems[]` entry `{ dish: { name, weight, calories, categoryName } }`
    final inner = json['dish'] is Map
        ? Map<String, dynamic>.from(json['dish'] as Map)
        : json;

    final rawW = inner['weight'] ?? inner['weightGram'];
    final wInt = rawW is num
        ? rawW.toInt()
        : int.tryParse(
                (rawW?.toString() ?? '').replaceAll(RegExp(r'[^0-9]'), '')) ??
            0;
    final wTxt = (inner['weightText'] ??
            (rawW != null && rawW is! num ? rawW.toString().trim() : ''))
        .toString()
        .trim();

    return MealDish(
      name: (inner['name'] ?? inner['title'] ?? '').toString().trim(),
      weightGram: wInt,
      weightText: wTxt,
      calories: (inner['calories'] as num?)?.toInt() ?? 0,
      category:
          (inner['categoryName'] ?? inner['category'] ?? '').toString().trim(),
    );
  }
}

class MealComplex {
  final String id;
  final String name;
  final String kind; // 'breakfast' | 'lunch' | 'snack' | 'other'
  final double priceRub;
  final int calories;
  final bool allowSelectItems;
  final List<MealDish> dishes;

  const MealComplex({
    required this.id,
    required this.name,
    this.kind = 'other',
    this.priceRub = 0.0,
    this.calories = 0,
    this.allowSelectItems = false,
    this.dishes = const [],
  });

  String get kindTitle {
    switch (kind) {
      case 'breakfast':
        return 'Завтрак';
      case 'lunch':
        return 'Обед';
      case 'snack':
        return 'Полдник';
      default:
        return name;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'priceRub': priceRub,
        'calories': calories,
        'allowSelectItems': allowSelectItems,
        'dishes': dishes.map((d) => d.toJson()).toList(),
      };

  factory MealComplex.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? json['title'] ?? 'Комплекс').toString().trim();
    final lower = name.toLowerCase();

    final rawKind = json['kind'];
    String kind = 'other';
    if (rawKind is String &&
        (rawKind == 'breakfast' ||
            rawKind == 'lunch' ||
            rawKind == 'snack' ||
            rawKind == 'other')) {
      kind = rawKind;
    } else {
      final kindInt =
          rawKind is num ? rawKind.toInt() : int.tryParse('${rawKind ?? ''}');
      if (kindInt == 0 || lower.contains('завтрак')) {
        kind = 'breakfast';
      } else if (kindInt == 2 || lower.contains('обед')) {
        kind = 'lunch';
      } else if ((kindInt == 3 && lower.contains('полдник')) ||
          lower.contains('полдник') ||
          lower.contains('перекус')) {
        kind = 'snack';
      }
    }

    double price = 0.0;
    if (json['priceRub'] is num) {
      price = (json['priceRub'] as num).toDouble();
    } else if (json['price'] is num) {
      // MESH `/api/food/meals/v3/menu/complexes` always returns price in kopecks
      final rawP = (json['price'] as num).toDouble();
      price = rawP > 0 ? rawP / 100.0 : 0.0;
    }

    final rawItems = (json['complexItems'] as List?) ??
        (json['items'] as List?) ??
        (json['dishes'] as List?) ??
        const [];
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
      allowSelectItems: json['allowSelectItems'] == true,
      dishes: dishes,
    );
  }
}

class MealBalance {
  final double balanceRub;
  final double? dailyLimitRub;
  final String cardId;
  final String organizationName;

  const MealBalance({
    this.balanceRub = 0.0,
    this.dailyLimitRub,
    this.cardId = '',
    this.organizationName = '',
  });

  Map<String, dynamic> toJson() => {
        'balanceRub': balanceRub,
        'dailyLimitRub': dailyLimitRub,
        'cardId': cardId,
        'organizationName': organizationName,
      };

  factory MealBalance.fromJson(Map<String, dynamic> json) {
    final rawBal = (json['balance'] as num?)?.toDouble();
    final balRub = json['balanceRub'] is num
        ? (json['balanceRub'] as num).toDouble()
        : ((rawBal ?? 0.0) / 100.0);

    final constraints = json['expenseConstraints'] as Map?;
    final rawLim = (constraints?['expenseDayLimit'] as num?)?.toDouble() ??
        (json['limit'] as num?)?.toDouble() ??
        (json['day_limit'] as num?)?.toDouble() ??
        (json['dailyLimitRub'] as num?)?.toDouble();

    double? limRub;
    if (json['dailyLimitRub'] is num) {
      limRub = (json['dailyLimitRub'] as num).toDouble();
    } else if (rawLim != null && rawLim > 0) {
      limRub = rawLim >= 1000 ? rawLim / 100.0 : rawLim;
    }

    final clientId = json['clientId'] is Map ? json['clientId'] as Map : null;
    final org = json['organization'] is Map ? json['organization'] as Map : null;

    return MealBalance(
      balanceRub: balRub,
      dailyLimitRub: limRub,
      cardId: (clientId?['contractId'] ??
              json['contractId'] ??
              json['contract_id'] ??
              json['cardId'] ??
              '')
          .toString(),
      organizationName:
          (org?['name'] ?? json['organizationName'] ?? '').toString().trim(),
    );
  }
}

part of '../olympiad_models.dart';

/// User-managed olympiad reminder/tracker entry (supports both external olympiads
/// like «Физтех», «Ломоносов», «Высшая проба» and 1-tap pinned MESH olympiads).
class TrackedOlympiad {
  final String id;
  final String title;
  final String subject;
  final String stage;
  final String dateIso; // YYYY-MM-DD
  final String startTime; // HH:mm
  final String endTime; // HH:mm (optional)
  final String? registrationDeadlineIso; // YYYY-MM-DD (optional)
  final String place;
  final String url; // Strictly sanitized http/https or ''
  final String note;
  final String? meshContestId;
  final bool reminderEnabled;
  final int reminderMinutesBefore; // [0, 30, 60, 120, 720, 1440]
  final bool completed;

  const TrackedOlympiad({
    required this.id,
    required this.title,
    this.subject = '',
    this.stage = '',
    required this.dateIso,
    this.startTime = '10:00',
    this.endTime = '',
    this.registrationDeadlineIso,
    this.place = '',
    this.url = '',
    this.note = '',
    this.meshContestId,
    this.reminderEnabled = true,
    this.reminderMinutesBefore = 1440,
    this.completed = false,
  });

  static const List<int> reminderPresets = [0, 30, 60, 120, 720, 1440];

  static const List<String> stagePresets = [
    'Отборочный этап',
    'Школьный этап',
    'Муниципальный этап',
    'Региональный этап',
    'Заключительный этап',
    'Пригласительный этап',
  ];

  static String formatReminderLabel(int minutes) {
    if (minutes <= 0) return 'В момент начала';
    if (minutes == 30) return 'За 30 мин';
    if (minutes == 60) return 'За 1 час';
    if (minutes == 120) return 'За 2 часа';
    if (minutes == 720) return 'За 12 часов';
    if (minutes == 1440) return 'За 1 день';
    if (minutes % 60 == 0) {
      final h = minutes ~/ 60;
      return 'За ${MeshDateUtils.pluralRu(h, 'час', 'часа', 'часов')}';
    }
    return 'За $minutes мин';
  }

  String get safeUrl =>
      OlympiadParsing.sanitizeHttpUrl(url, allowBareDomain: true);

  String get timeRangeLabel {
    if (startTime.isEmpty) return '';
    if (endTime.isEmpty) return startTime;
    return '$startTime–$endTime';
  }

  bool isActive({DateTime? now}) {
    if (completed) return false;
    final todayIso = MeshDateUtils.toIsoDate(now ?? DateTime.now());
    return dateIso.compareTo(todayIso) >= 0;
  }

  String countdownLabel({DateTime? now}) {
    if (completed) return 'Выполнено';
    final target = MeshDateUtils.tryParseIso(dateIso);
    if (target == null) return '';
    final today = MeshDateUtils.dateOnly(now ?? DateTime.now());
    final diff = target.difference(today).inDays;
    if (diff < 0) return 'Прошла';
    if (diff == 0) return 'Сегодня';
    if (diff == 1) return 'Завтра';
    if (diff <= 14) return 'Через ${MeshDateUtils.pluralDays(diff)}';
    return MeshDateUtils.formatDayMonthShort(dateIso);
  }

  DateTime? get startDateTime {
    final day = MeshDateUtils.tryParseIso(dateIso);
    if (day == null) return null;
    final mins = MeshDateUtils.minutesFromHhMm(
          startTime.isNotEmpty ? startTime : '10:00',
        ) ??
        600;
    return DateTime(day.year, day.month, day.day, mins ~/ 60, mins % 60);
  }

  /// Computes local Android alarm notifications for tracked olympiads (both tour start
  /// and optional day-before registration deadline) with domain-isolated IDs that
  /// never collide with [CustomEvent] notifications.
  static List<ScheduledNotifPayload> buildUpcomingReminders(
    List<TrackedOlympiad> items, {
    DateTime? now,
    int daysAhead = 90,
    int maxTotal = 40,
  }) {
    final current = now ?? DateTime.now();
    final horizon = current.add(Duration(days: daysAhead));
    final payloads = <ScheduledNotifPayload>[];

    for (final item in items) {
      if (item.completed || !item.reminderEnabled) continue;

      final startDt = item.startDateTime;
      if (startDt != null && !startDt.isAfter(horizon)) {
        final minsBefore = item.reminderMinutesBefore.clamp(0, 10080);
        final trigger = startDt.subtract(Duration(minutes: minsBefore));
        if (trigger.isAfter(current.add(const Duration(seconds: 2)))) {
          final id = _stableOlympiadNotifId(
            'meshup.olympiad.v1|${item.id}|${item.dateIso}|${item.startTime}|$minsBefore',
          );
          final bodyParts = <String>[
            if (minsBefore >= 1440)
              'Завтра в ${item.startTime}'
            else if (minsBefore > 0)
              'Начало в ${item.startTime} (${formatReminderLabel(minsBefore).toLowerCase()})'
            else
              'Олимпиада начинается сейчас',
            if (item.stage.trim().isNotEmpty) item.stage.trim(),
            if (item.place.trim().isNotEmpty) item.place.trim(),
          ];
          payloads.add(
            ScheduledNotifPayload(
              id: id,
              triggerAtMs: trigger.millisecondsSinceEpoch,
              title: 'Олимпиада: ${item.title}',
              body: bodyParts.join(' · '),
            ),
          );
        }
      }

      // Optional registration deadline reminder at 18:00 the day before deadline (or 10:00 on deadline day).
      final regIso = item.registrationDeadlineIso?.trim() ?? '';
      if (regIso.isNotEmpty) {
        final regDay = MeshDateUtils.tryParseIso(regIso);
        if (regDay != null && !regDay.isAfter(horizon)) {
          final eve = DateTime(regDay.year, regDay.month, regDay.day, 18, 0)
              .subtract(const Duration(days: 1));
          final morning =
              DateTime(regDay.year, regDay.month, regDay.day, 10, 0);
          final regTrigger =
              eve.isAfter(current.add(const Duration(seconds: 2)))
                  ? eve
                  : (morning.isAfter(current.add(const Duration(seconds: 2)))
                      ? morning
                      : null);
          if (regTrigger != null) {
            final regId = _stableOlympiadNotifId(
              'meshup.olympiad.reg.v1|${item.id}|$regIso',
            );
            payloads.add(
              ScheduledNotifPayload(
                id: regId,
                triggerAtMs: regTrigger.millisecondsSinceEpoch,
                title: 'Регистрация: ${item.title}',
                body:
                    'Дедлайн регистрации — ${MeshDateUtils.dayMonthGenitive(regDay)}',
              ),
            );
          }
        }
      }
    }

    payloads.sort((a, b) => a.triggerAtMs.compareTo(b.triggerAtMs));
    if (payloads.length <= maxTotal) return payloads;
    return payloads.sublist(0, maxTotal);
  }

  /// Domain-isolated FNV-1a IDs mapped into `[0x40000000 .. 0x7FFFFFFE]`
  /// (high positive 31-bit half) to avoid collisions with [CustomEvent].
  static int _stableOlympiadNotifId(String key) {
    var hash = 0x811c9dc5;
    for (final code in key.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x3fffffff;
    }
    final shifted = 0x40000000 | hash;
    return shifted == 0x7fffffff ? 0x7ffffffe : shifted;
  }

  factory TrackedOlympiad.fromMeshContest(
    OlympiadContestItem contest,
    OlympiadDictionaries dict,
  ) {
    final startDt = OlympiadParsing.tryParseTimestamp(contest.startAt);
    final finishDt = OlympiadParsing.tryParseTimestamp(contest.finishAt);
    final dateIso = startDt != null
        ? MeshDateUtils.toIsoDate(startDt)
        : MeshDateUtils.normalizeIsoDate(contest.startAt);
    String fmtTime(DateTime? dt, String fallback) {
      if (dt == null) return fallback;
      if (dt.hour == 0 && dt.minute == 0) return fallback;
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }

    final sameDay = startDt != null &&
        finishDt != null &&
        startDt.year == finishDt.year &&
        startDt.month == finishDt.month &&
        startDt.day == finishDt.day;

    return TrackedOlympiad(
      id: 'trk_${DateTime.now().millisecondsSinceEpoch}_${contest.contestId.hashCode.abs() % 9999}',
      title: contest.contestName,
      subject: contest.primarySubject(dict),
      stage: contest.stageLabel(dict),
      dateIso: dateIso.isNotEmpty
          ? dateIso
          : MeshDateUtils.toIsoDate(DateTime.now()),
      startTime: fmtTime(startDt, '10:00'),
      endTime: sameDay ? fmtTime(finishDt, '') : '',
      place: contest.place,
      url: contest.aboutWebUrl,
      meshContestId: contest.isMeshContest ? contest.contestId : null,
      reminderEnabled: true,
      reminderMinutesBefore: 1440,
    );
  }

  TrackedOlympiad copyWith({
    String? title,
    String? subject,
    String? stage,
    String? dateIso,
    String? startTime,
    String? endTime,
    String? registrationDeadlineIso,
    bool clearRegistrationDeadline = false,
    String? place,
    String? url,
    String? note,
    String? meshContestId,
    bool? reminderEnabled,
    int? reminderMinutesBefore,
    bool? completed,
  }) {
    return TrackedOlympiad(
      id: id,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      stage: stage ?? this.stage,
      dateIso: dateIso ?? this.dateIso,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      registrationDeadlineIso: clearRegistrationDeadline
          ? null
          : (registrationDeadlineIso ?? this.registrationDeadlineIso),
      place: place ?? this.place,
      url: url != null
          ? OlympiadParsing.sanitizeHttpUrl(url, allowBareDomain: true)
          : this.url,
      note: note ?? this.note,
      meshContestId: meshContestId ?? this.meshContestId,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
      completed: completed ?? this.completed,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subject': subject,
        'stage': stage,
        'dateIso': dateIso,
        'startTime': startTime,
        'endTime': endTime,
        if (registrationDeadlineIso != null &&
            registrationDeadlineIso!.isNotEmpty)
          'registrationDeadlineIso': registrationDeadlineIso,
        'place': place,
        'url': safeUrl,
        'note': note,
        if (meshContestId != null && meshContestId!.isNotEmpty)
          'meshContestId': meshContestId,
        'reminderEnabled': reminderEnabled,
        'reminderMinutesBefore': reminderMinutesBefore,
        'completed': completed,
      };

  factory TrackedOlympiad.fromJson(Map<String, dynamic> json) {
    final reg = OlympiadParsing.cleanStr(json['registrationDeadlineIso']);
    final meshId = OlympiadParsing.cleanStr(json['meshContestId']);
    final rawUrl = OlympiadParsing.cleanStr(json['url']);
    return TrackedOlympiad(
      id: OlympiadParsing.cleanStr(json['id']),
      title: OlympiadParsing.cleanStr(json['title']),
      subject: OlympiadParsing.cleanStr(json['subject']),
      stage: OlympiadParsing.cleanStr(json['stage']),
      dateIso: MeshDateUtils.normalizeIsoDate(
        OlympiadParsing.cleanStr(json['dateIso']),
      ),
      startTime: OlympiadParsing.cleanStr(json['startTime']).isNotEmpty
          ? OlympiadParsing.cleanStr(json['startTime'])
          : '10:00',
      endTime: OlympiadParsing.cleanStr(json['endTime']),
      registrationDeadlineIso:
          reg.isNotEmpty ? MeshDateUtils.normalizeIsoDate(reg) : null,
      place: OlympiadParsing.cleanStr(json['place']),
      url: OlympiadParsing.sanitizeHttpUrl(rawUrl, allowBareDomain: true),
      note: OlympiadParsing.cleanStr(json['note']),
      meshContestId: meshId.isNotEmpty ? meshId : null,
      reminderEnabled: json['reminderEnabled'] != false,
      reminderMinutesBefore:
          OlympiadParsing.tryInt(json['reminderMinutesBefore']) ?? 1440,
      completed: json['completed'] == true,
    );
  }
}

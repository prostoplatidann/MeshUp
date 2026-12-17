import '../services/native_bridge.dart';
import '../utils/date_utils.dart';

enum EventRepeatMode {
  once, // Specific single date
  weekly, // Selected weekdays (1 = Пн .. 7 = Вс)
  daily, // Every day
}

class CustomEvent {
  final String id;
  final String title;
  final String place;
  final String note;
  final String startTime; // HH:mm
  final String endTime; // HH:mm (optional)
  final EventRepeatMode repeatMode;
  final String dateIso; // Anchor / single-occurrence date (YYYY-MM-DD)
  final String? endDateIso; // Optional end date for recurring schedule
  final List<int> weekdays; // 1..7 (Monday..Sunday) for EventRepeatMode.weekly
  final List<String> excludedDates; // Skipped single occurrences (YYYY-MM-DD)
  final bool isExam;
  final bool placeAfterLessons;
  final bool reminderEnabled;
  final int reminderMinutesBefore; // 0, 5, 10, 15, 30, 60, 120
  final int colorValue;
  final bool enabled;

  const CustomEvent({
    required this.id,
    required this.title,
    this.place = '',
    this.note = '',
    required this.startTime,
    this.endTime = '',
    this.repeatMode = EventRepeatMode.once,
    required this.dateIso,
    this.endDateIso,
    this.weekdays = const [],
    this.excludedDates = const [],
    this.isExam = false,
    this.placeAfterLessons = true,
    this.reminderEnabled = true,
    this.reminderMinutesBefore = 15,
    this.colorValue = 0xFF8FB9E8,
    this.enabled = true,
  });

  /// Warm event accents shared with the app palette; new events blend into
  /// the diary cards instead of introducing saturated Material hues.
  static const List<int> colorPalette = [
    0xFF8FB9E8, // Небо
    0xFF9CC5A1, // Шалфей
    0xFFB9A6E8, // Сирень
    0xFFE7B874, // Мёд
    0xFF8FD1C0, // Мята
    0xFFE9A2B4, // Роза
    0xFFE9A48F, // Персик
  ];

  static const List<int> reminderPresets = [0, 5, 10, 15, 30, 60, 120];

  static String formatReminderLabel(int minutes) {
    if (minutes <= 0) return 'В момент начала';
    if (minutes == 60) return 'За 1 час';
    if (minutes == 120) return 'За 2 часа';
    return 'За $minutes мин';
  }

  bool get isRecurring => repeatMode != EventRepeatMode.once;

  String get timeRangeLabel {
    if (startTime.isEmpty) return '';
    if (endTime.isEmpty) return startTime;
    return '$startTime–$endTime';
  }

  String get scheduleSummary {
    const shortDays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    switch (repeatMode) {
      case EventRepeatMode.once:
        return MeshDateUtils.formatIsoDayHeader(dateIso);
      case EventRepeatMode.daily:
        return 'Каждый день';
      case EventRepeatMode.weekly:
        final sorted = weekdays.where((d) => d >= 1 && d <= 7).toSet().toList()
          ..sort();
        if (sorted.isEmpty) return 'По расписанию';
        if (sorted.length == 7) return 'Каждый день';
        if (sorted.length == 5 &&
            sorted[0] == 1 &&
            sorted[4] == 5) {
          return 'По будням (Пн–Пт)';
        }
        return 'Каждый: ${sorted.map((d) => shortDays[d - 1]).join(', ')}';
    }
  }

  bool occursOn(DateTime date) {
    if (!enabled) return false;
    final iso = MeshDateUtils.toIsoDate(date);
    if (excludedDates.contains(iso)) return false;

    switch (repeatMode) {
      case EventRepeatMode.once:
        return iso == dateIso;
      case EventRepeatMode.daily:
        if (dateIso.isNotEmpty && iso.compareTo(dateIso) < 0) return false;
        if (endDateIso != null &&
            endDateIso!.isNotEmpty &&
            iso.compareTo(endDateIso!) > 0) {
          return false;
        }
        return true;
      case EventRepeatMode.weekly:
        if (dateIso.isNotEmpty && iso.compareTo(dateIso) < 0) return false;
        if (endDateIso != null &&
            endDateIso!.isNotEmpty &&
            iso.compareTo(endDateIso!) > 0) {
          return false;
        }
        return weekdays.contains(date.weekday);
    }
  }

  DateTime? startDateTimeOn(DateTime date) {
    final mins = MeshDateUtils.minutesFromHhMm(startTime);
    if (mins == null) return null;
    return DateTime(date.year, date.month, date.day, mins ~/ 60, mins % 60);
  }

  /// Computes concrete notification alarms across `[now .. now + daysAhead]`.
  static List<ScheduledNotifPayload> buildUpcomingReminders(
    List<CustomEvent> events, {
    DateTime? now,
    int daysAhead = 14,
    int maxTotal = 60,
  }) {
    final current = now ?? DateTime.now();
    final startDay = MeshDateUtils.dateOnly(current);
    final candidates = <ScheduledNotifPayload>[];

    for (var offset = 0; offset <= daysAhead; offset++) {
      final day = startDay.add(Duration(days: offset));
      final dayIso = MeshDateUtils.toIsoDate(day);
      for (final ev in events) {
        if (!ev.enabled || !ev.reminderEnabled) continue;
        if (!ev.occursOn(day)) continue;
        final eventStart = ev.startDateTimeOn(day);
        if (eventStart == null) continue;

        final trigger = eventStart.subtract(
          Duration(minutes: ev.reminderMinutesBefore.clamp(0, 1440)),
        );
        if (!trigger.isAfter(current.add(const Duration(seconds: 2)))) continue;

        final stableId = _stableNotifId('${ev.id}|$dayIso|${ev.startTime}');
        final parts = <String>[
          if (ev.reminderMinutesBefore > 0)
            'Начало в ${ev.startTime} (${formatReminderLabel(ev.reminderMinutesBefore).toLowerCase()})'
          else
            'Начинается сейчас (${ev.timeRangeLabel})',
          if (ev.place.trim().isNotEmpty) ev.place.trim(),
          if (ev.note.trim().isNotEmpty) ev.note.trim(),
        ];

        candidates.add(
          ScheduledNotifPayload(
            id: stableId,
            triggerAtMs: trigger.millisecondsSinceEpoch,
            title: ev.title,
            body: parts.join(' · '),
          ),
        );
      }
    }

    candidates.sort((a, b) => a.triggerAtMs.compareTo(b.triggerAtMs));
    if (candidates.length <= maxTotal) return candidates;
    return candidates.sublist(0, maxTotal);
  }

  static int _stableNotifId(String key) {
    // FNV-1a 31-bit positive integer in [10000 .. 0x7FFFFFFE]
    var hash = 0x811c9dc5;
    for (final code in key.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash < 10000 ? hash + 10000 : hash;
  }

  CustomEvent copyWith({
    String? title,
    String? place,
    String? note,
    String? startTime,
    String? endTime,
    EventRepeatMode? repeatMode,
    String? dateIso,
    String? endDateIso,
    bool clearEndDate = false,
    List<int>? weekdays,
    List<String>? excludedDates,
    bool? isExam,
    bool? placeAfterLessons,
    bool? reminderEnabled,
    int? reminderMinutesBefore,
    int? colorValue,
    bool? enabled,
  }) {
    return CustomEvent(
      id: id,
      title: title ?? this.title,
      place: place ?? this.place,
      note: note ?? this.note,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      repeatMode: repeatMode ?? this.repeatMode,
      dateIso: dateIso ?? this.dateIso,
      endDateIso: clearEndDate ? null : (endDateIso ?? this.endDateIso),
      weekdays: weekdays ?? this.weekdays,
      excludedDates: excludedDates ?? this.excludedDates,
      isExam: isExam ?? this.isExam,
      placeAfterLessons: placeAfterLessons ?? this.placeAfterLessons,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
      colorValue: colorValue ?? this.colorValue,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'place': place,
        'note': note,
        'startTime': startTime,
        'endTime': endTime,
        'repeatMode': repeatMode.name,
        'dateIso': dateIso,
        'endDateIso': endDateIso,
        'weekdays': weekdays,
        'excludedDates': excludedDates,
        'isExam': isExam,
        'placeAfterLessons': placeAfterLessons,
        'reminderEnabled': reminderEnabled,
        'reminderMinutesBefore': reminderMinutesBefore,
        'colorValue': colorValue,
        'enabled': enabled,
      };

  factory CustomEvent.fromJson(Map<String, dynamic> json) {
    final modeName = json['repeatMode']?.toString() ?? 'once';
    final mode = EventRepeatMode.values.firstWhere(
      (e) => e.name == modeName,
      orElse: () => EventRepeatMode.once,
    );
    final rawDays = (json['weekdays'] as List? ?? const [])
        .map((e) => e is num ? e.toInt() : int.tryParse('$e') ?? 0)
        .where((d) => d >= 1 && d <= 7)
        .toSet()
        .toList()
      ..sort();
    final rawExcl = (json['excludedDates'] as List? ?? const [])
        .map((e) => MeshDateUtils.normalizeIsoDate(e.toString()))
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    return CustomEvent(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Событие').toString().trim(),
      place: (json['place'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
      startTime: (json['startTime'] ?? '16:00').toString(),
      endTime: (json['endTime'] ?? '').toString(),
      repeatMode: mode,
      dateIso: MeshDateUtils.normalizeIsoDate(
        (json['dateIso'] ?? '').toString(),
      ),
      endDateIso: json['endDateIso']?.toString().trim().isNotEmpty == true
          ? MeshDateUtils.normalizeIsoDate(json['endDateIso'].toString())
          : null,
      weekdays: rawDays,
      excludedDates: rawExcl,
      isExam: json['isExam'] == true,
      placeAfterLessons: json['placeAfterLessons'] is bool
          ? json['placeAfterLessons'] as bool
          : true,
      reminderEnabled: json['reminderEnabled'] is bool
          ? json['reminderEnabled'] as bool
          : true,
      reminderMinutesBefore:
          ((json['reminderMinutesBefore'] as num?)?.toInt() ?? 15)
              .clamp(0, 1440),
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF8FB9E8,
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
    );
  }
}

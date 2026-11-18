class MeshDateUtils {
  static const List<String> _shortWeekdays = [
    'Пн',
    'Вт',
    'Ср',
    'Чт',
    'Пт',
    'Сб',
    'Вс',
  ];
  static const List<String> _fullWeekdays = [
    'Понедельник',
    'Вторник',
    'Среда',
    'Четверг',
    'Пятница',
    'Суббота',
    'Воскресенье',
  ];
  static const List<String> _monthsNominative = [
    'Январь',
    'Февраль',
    'Март',
    'Апрель',
    'Май',
    'Июнь',
    'Июль',
    'Август',
    'Сентябрь',
    'Октябрь',
    'Ноябрь',
    'Декабрь',
  ];
  static const List<String> _monthsGenitive = [
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];
  static const List<String> _monthsShort = [
    'янв',
    'фев',
    'мар',
    'апр',
    'май',
    'июн',
    'июл',
    'авг',
    'сен',
    'окт',
    'ноя',
    'дек',
  ];

  static String toIsoDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  /// An ISO calendar day, rejecting DateTime's silent overflow (e.g. Feb 31).
  static DateTime? strictIsoDay(String iso) {
    if (iso.length != 10) return null;
    final day = DateTime.tryParse(iso);
    return day != null && toIsoDate(day) == iso ? day : null;
  }

  /// Normalizes `YYYY-MM-DD`, `YYYY-MM-DDTHH:mm...`, or `DD.MM.YYYY` into `YYYY-MM-DD`.
  static String normalizeIsoDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    if (s.length >= 10 &&
        s.codeUnitAt(4) == 45 &&
        s.codeUnitAt(7) == 45) {
      return s.substring(0, 10);
    }
    final ruMatch = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})').firstMatch(s);
    if (ruMatch != null) {
      final dd = ruMatch.group(1)!.padLeft(2, '0');
      final mm = ruMatch.group(2)!.padLeft(2, '0');
      final yyyy = ruMatch.group(3)!;
      return '$yyyy-$mm-$dd';
    }
    final parsed = DateTime.tryParse(s);
    if (parsed != null) return toIsoDate(parsed);
    return s;
  }

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime? tryParseIso(String raw) {
    final norm = normalizeIsoDate(raw);
    if (norm.isEmpty) return null;
    final parsed = DateTime.tryParse(norm);
    return parsed != null ? dateOnly(parsed) : null;
  }

  static DateTime mondayOf(DateTime d) {
    final base = dateOnly(d);
    return base.subtract(Duration(days: base.weekday - DateTime.monday));
  }

  static String shortWeekday(DateTime d) => _shortWeekdays[d.weekday - 1];

  static String fullWeekday(DateTime d) => _fullWeekdays[d.weekday - 1];

  static String monthName(DateTime d) => _monthsNominative[d.month - 1];

  static String dayMonthGenitive(DateTime d) =>
      '${d.day} ${_monthsGenitive[d.month - 1]}';

  static String formatDayHeader(DateTime d) {
    final today = dateOnly(DateTime.now());
    final target = dateOnly(d);
    final diff = target.difference(today).inDays;
    final datePart = dayMonthGenitive(d);
    if (diff == 0) return 'Сегодня, $datePart';
    if (diff == 1) return 'Завтра, $datePart';
    if (diff == -1) return 'Вчера, $datePart';
    return '${fullWeekday(d)}, $datePart';
  }

  static String formatIsoDayHeader(String iso) {
    final norm = normalizeIsoDate(iso);
    final parsed = DateTime.tryParse(norm);
    if (parsed == null) return iso;
    return formatDayHeader(parsed);
  }

  static String formatShortIso(String iso) {
    final norm = normalizeIsoDate(iso);
    if (norm.length < 10) return iso;
    final parsed = DateTime.tryParse(norm);
    if (parsed == null) return iso;
    final today = dateOnly(DateTime.now());
    final diff = dateOnly(parsed).difference(today).inDays;
    if (diff == 0) return 'Сегодня';
    if (diff == 1) return 'Завтра';
    if (diff == -1) return 'Вчера';
    return '${parsed.day} ${_monthsShort[parsed.month - 1]}';
  }

  static String formatDayMonthShort(String iso) {
    final norm = normalizeIsoDate(iso);
    final parsed = DateTime.tryParse(norm);
    if (parsed == null) return iso;
    return '${parsed.day} ${_monthsShort[parsed.month - 1]}';
  }

  static String formatRuDate(String iso) {
    final norm = normalizeIsoDate(iso);
    if (norm.length < 10) return iso;
    final parsed = DateTime.tryParse(norm);
    if (parsed == null) return iso;
    final dd = parsed.day.toString().padLeft(2, '0');
    final mm = parsed.month.toString().padLeft(2, '0');
    return '$dd.$mm.${parsed.year}';
  }

  /// Formats exact offline/sync timestamp in natural Russian:
  /// e.g. `17 ноября 2026 в 14:35`.
  static String formatActualAsOf(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.day} ${_monthsGenitive[local.month - 1]} ${local.year} в $hh:$mm';
  }

  /// Compact date-time formatter: `17 ноября, 14:35` (adds year if different).
  static String formatSyncCompact(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final sameDay = local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    if (sameDay) return 'сегодня в $hh:$mm';
    final yearPart = local.year == now.year ? '' : ' ${local.year}';
    return '${local.day} ${_monthsGenitive[local.month - 1]}$yearPart, $hh:$mm';
  }

  static String formatBytesRu(int bytes) {
    if (bytes <= 0) return '0 КБ';
    if (bytes < 1024) return '$bytes Б';
    final kb = bytes / 1024.0;
    if (kb < 1024) {
      return '${kb < 10 ? kb.toStringAsFixed(1).replaceAll('.', ',') : kb.round()} КБ';
    }
    final mb = kb / 1024.0;
    return '${mb.toStringAsFixed(1).replaceAll('.', ',')} МБ';
  }

  static int? minutesFromHhMm(String hhMm) {
    final parts = hhMm.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  static String pluralRu(int n, String one, String few, String many) {
    final abs = n.abs() % 100;
    final last = abs % 10;
    if (abs > 10 && abs < 20) return '$n $many';
    if (last > 1 && last < 5) return '$n $few';
    if (last == 1) return '$n $one';
    return '$n $many';
  }

  static String pluralLessons(int n) => pluralRu(n, 'урок', 'урока', 'уроков');
  static String pluralMarks(int n) => pluralRu(n, 'оценка', 'оценки', 'оценок');
  static String pluralFives(int n) => pluralRu(n, 'пятёрка', 'пятёрки', 'пятёрок');
  static String pluralMinutes(int n) => pluralRu(n, 'минута', 'минуты', 'минут');
  static String pluralDays(int n) => pluralRu(n, 'день', 'дня', 'дней');
  static String pluralTasks(int n) => pluralRu(n, 'задание', 'задания', 'заданий');
  static String pluralSubjects(int n) =>
      pluralRu(n, 'предмет', 'предмета', 'предметов');
  static String pluralEvents(int n) =>
      pluralRu(n, 'событие', 'события', 'событий');
  static String pluralOlympiads(int n) =>
      pluralRu(n, 'олимпиада', 'олимпиады', 'олимпиад');
  static String pluralAwards(int n) =>
      pluralRu(n, 'диплом', 'диплома', 'дипломов');
  static String pluralPoints(int n) =>
      pluralRu(n, 'балл', 'балла', 'баллов');

  /// Formats `[startRaw .. finishRaw]` compactly in Russian:
  /// e.g. `15 окт` or `15–20 окт 2026` or `28 окт – 2 ноя 2026`.
  static String formatDateRangeRu(String startRaw, [String finishRaw = '']) {
    final s = tryParseIso(startRaw);
    final f = tryParseIso(finishRaw);
    if (s == null && f == null) return '';
    if (s != null && (f == null || s == f)) {
      final nowYear = DateTime.now().year;
      final yr = s.year == nowYear ? '' : ' ${s.year}';
      return '${s.day} ${_monthsShort[s.month - 1]}$yr';
    }
    if (s == null && f != null) {
      return 'до ${f.day} ${_monthsShort[f.month - 1]}';
    }
    final st = s!;
    final fn = f!;
    final nowYear = DateTime.now().year;
    final yr = fn.year == nowYear ? '' : ' ${fn.year}';
    if (st.year == fn.year && st.month == fn.month) {
      return '${st.day}–${fn.day} ${_monthsShort[fn.month - 1]}$yr';
    }
    if (st.year == fn.year) {
      return '${st.day} ${_monthsShort[st.month - 1]} – ${fn.day} ${_monthsShort[fn.month - 1]}$yr';
    }
    return '${st.day} ${_monthsShort[st.month - 1]} ${st.year} – ${fn.day} ${_monthsShort[fn.month - 1]} ${fn.year}';
  }

  /// Computes Russian academic year label (`2026/2027`) for an ISO date/timestamp.
  static String academicYearForIso(String raw) {
    final d = tryParseIso(raw);
    if (d == null) return '';
    final startYear = d.month >= 8 ? d.year : d.year - 1;
    return '$startYear/${startYear + 1}';
  }
}

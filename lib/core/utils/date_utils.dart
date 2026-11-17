class MeshDateUtils {
  static const List<String> _shortWeekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
  static const List<String> _fullWeekdays = [
    'Понедельник',
    'Вторник',
    'Среда',
    'Четверг',
    'Пятница',
    'Суббота',
    'Воскресенье',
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

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime mondayOf(DateTime d) {
    final base = dateOnly(d);
    return base.subtract(Duration(days: base.weekday - DateTime.monday));
  }

  static String shortWeekday(DateTime d) => _shortWeekdays[d.weekday - 1];

  static String fullWeekday(DateTime d) => _fullWeekdays[d.weekday - 1];

  static String formatDayHeader(DateTime d) {
    final today = dateOnly(DateTime.now());
    final target = dateOnly(d);
    final diff = target.difference(today).inDays;
    final datePart = '${d.day} ${_monthsGenitive[d.month - 1]}';
    if (diff == 0) return 'Сегодня, $datePart';
    if (diff == 1) return 'Завтра, $datePart';
    if (diff == -1) return 'Вчера, $datePart';
    return '${fullWeekday(d)}, $datePart';
  }

  static String formatShortIso(String iso) {
    if (iso.length < 10) return iso;
    final parsed = DateTime.tryParse(iso.substring(0, 10));
    if (parsed == null) return iso;
    final today = dateOnly(DateTime.now());
    final diff = dateOnly(parsed).difference(today).inDays;
    if (diff == 0) return 'Сегодня';
    if (diff == 1) return 'Завтра';
    if (diff == -1) return 'Вчера';
    return '${parsed.day} ${_monthsShort[parsed.month - 1]}';
  }

  static String formatRuDate(String iso) {
    if (iso.length < 10) return iso;
    final parsed = DateTime.tryParse(iso.substring(0, 10));
    if (parsed == null) return iso;
    final dd = parsed.day.toString().padLeft(2, '0');
    final mm = parsed.month.toString().padLeft(2, '0');
    return '$dd.$mm.${parsed.year}';
  }

  static int? minutesFromHhMm(String hhMm) {
    final parts = hhMm.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return h * 60 + m;
  }
}

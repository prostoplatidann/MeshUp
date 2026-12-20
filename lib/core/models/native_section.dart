import '../utils/date_utils.dart';

/// Independent read models. A failed optional service must not erase another
/// service's data (e.g. a portfolio 403 must not hide this year's final marks).
enum MeshFeed {
  ranking,
  subjectRanks,
  rankHistory,
  finalMarks,
  markHistory,
  portfolioEvents,
  awards,
  activities,
  affiliations,
  culture,
  sports,
  careers,
  recommendations,
  tests,
  exams,
  diagnostics,
  debts,
  projects,
  portfolioProjects,
  programs,
  planResources,
  dayControls,
  books,
  calendar,
  holidays,
  news,
  channels,
  events,
  lessonMaterials,
  materials,
  courses,
  history,
  workbooks,
  compilations,
  gameProfile,
  challenges,
  prizes,
  gameRank,
  sentGifts,
  help,
}

String displayValue(dynamic value) {
  if (value is Map)
    return displayValue(
        value['name'] ?? value['value'] ?? value['title'] ?? value['fullName']);
  if (value is List)
    return value.map(displayValue).where((s) => s.isNotEmpty).join(', ');
  if (value is! num && value is! String) return '';
  return '$value'
      .trim()
      .replaceAll(RegExp(r'<br\s*/?>|</p>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();
}

List<Map<String, dynamic>> objects(dynamic v) => v is List
    ? v.whereType<Map>().map((a) => Map<String, dynamic>.from(a)).toList()
    : [];
String nativeDate(dynamic value) {
  final s = displayValue(value);
  final local = RegExp(r'^(\d\d)\.(\d\d)\.(\d{4})').firstMatch(s);
  if (local != null) return '${local[3]}-${local[2]}-${local[1]}';
  final match = RegExp(r'^\d{4}-\d\d-\d\d').firstMatch(s);
  return match?.group(0) ?? '';
}

/// Whitelisted presentation data only. Never persist raw API payloads, names
/// of classmates, request headers, or signed launch URLs with credentials.
class SectionRecord {
  final String title, group, year, day, until, kind, description, reference;
  final String imageUrl;
  final Map<String, String> facts, links;
  final double? value;
  const SectionRecord(
    this.title, {
    this.reference = '',
    this.group = '',
    this.year = '',
    this.day = '',
    this.until = '',
    this.kind = '',
    this.description = '',
    this.imageUrl = '',
    this.facts = const {},
    this.links = const {},
    this.value,
  });
  String get academicYear =>
      year.isNotEmpty ? year : MeshDateUtils.academicYearForIso(day);
  static bool validLink(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  static String giftImage(dynamic value) {
    if (value is! String ||
        !value.startsWith('/') && !value.startsWith('https://'))
      return '';
    final uri = Uri.tryParse(value);
    if (uri == null) return '';
    final resolved = Uri.https('school.mos.ru').resolveUri(uri);
    if (resolved.scheme != 'https' ||
        resolved.authority.contains('@') ||
        resolved.port != 443 ||
        !const {'school.mos.ru', 'uchebnik.mos.ru'}.contains(resolved.host) ||
        resolved.path.isEmpty ||
        resolved.hasFragment)
      return '';
    return resolved.toString();
  }

  static String _cacheableGiftImage(dynamic value) {
    final url = giftImage(value);
    return url.isNotEmpty && !Uri.parse(url).hasQuery ? url : '';
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    if (reference.isNotEmpty) 'reference': reference,
    if (_cacheableGiftImage(imageUrl) case final url when url.isNotEmpty)
      'imageUrl': url,
    'group': group,
    'year': year,
    'day': day,
    'until': until,
    'kind': kind,
    'description': description,
    'facts': facts,
    'value': value,
    'links': {
      for (final e in links.entries)
        if (validLink(e.value) &&
            !Uri.parse(e.value).hasQuery &&
            !Uri.parse(e.value).hasFragment)
          e.key: e.value,
    },
  };
  factory SectionRecord.fromJson(Map j) => SectionRecord(
    displayValue(j['title']),
    reference: displayValue(j['reference']),
    imageUrl: _cacheableGiftImage(j['imageUrl']),
    group: displayValue(j['group']),
    year: displayValue(j['year']),
    day: nativeDate(j['day']),
    until: nativeDate(j['until']),
    kind: displayValue(j['kind']),
    description: displayValue(j['description']),
    value: (j['value'] as num?)?.toDouble(),
    facts: Map<String, String>.from(j['facts'] ?? {}),
    links: Map<String, String>.from(j['links'] ?? {}),
  );
}

/// A reward type (e.g. «Призёр») is not an achievement description. Join
/// only explicit Event IDs from this student's portfolio, never names/dates.
SectionRecord? describeAward(SectionRecord award, Map<String, String> events) {
  final event = events[award.reference] ?? '';
  final name = award.title.toLowerCase().replaceAll('ё', 'е').trim();
  final generic = const {
    'призер',
    'победитель',
    'участник',
    'лауреат',
    'победа',
    'грамота',
    'диплом',
    'сертификат',
    'благодарность',
    'награда',
    'медаль',
    'финалист',
    'дипломант'
  };
  if (event.isEmpty &&
      generic.contains(name) &&
      award.description.trim().isEmpty) return null;
  return SectionRecord(event.isEmpty ? award.title : '$event — ${award.title}',
      day: award.day,
      kind: award.kind,
      group: award.group,
      description: award.description,
      links: award.links,
      facts: award.facts);
}

/// Shown only in the active gift picker. Never stored in diary/backup JSON.
class GiftRecipient {
  final int id;
  final String name;
  const GiftRecipient(this.id, this.name);
}

class SectionSnapshot {
  final List<SectionRecord> records;
  final int savedAt;
  const SectionSnapshot(this.records, this.savedAt);
  Map<String, dynamic> toJson() =>
      {'at': savedAt, 'rows': records.map((r) => r.toJson()).toList()};
  factory SectionSnapshot.fromJson(Map j) => SectionSnapshot(
      objects(j['rows']).map(SectionRecord.fromJson).toList(),
      j['at'] as int? ?? 0);
}

class SchoolVisit {
  final String day, entry, exit, duration, school;
  const SchoolVisit(
      this.day, this.entry, this.exit, this.duration, this.school);
  static String _clock(dynamic value) =>
      RegExp(r'(?:^|T|\s)([01]\d|2[0-3]):[0-5]\d')
          .firstMatch(displayValue(value))
          ?.group(0)
          ?.trim()
          .replaceFirst('T', '') ??
      '';
  static List<SchoolVisit> parse(dynamic raw) {
    final days =
        raw is Map ? raw['payload'] ?? raw['visits'] ?? raw['data'] : raw;
    if (days is! List)
      throw const FormatException('Неизвестный формат проходов');
    final out = <SchoolVisit>[];
    for (final d in objects(days)) {
      for (final v in d['visits'] is List ? objects(d['visits']) : [d]) {
        final date = nativeDate(
            d['date'] ?? v['in'] ?? v['in_time'] ?? v['out'] ?? v['out_time']);
        final entry = _clock(v['in'] ?? v['in_time']),
            exit = _clock(v['out'] ?? v['out_time']);
        if (date.isNotEmpty && (entry.isNotEmpty || exit.isNotEmpty))
          out.add(SchoolVisit(
              date,
              entry,
              exit,
              displayValue(v['duration']),
              displayValue(
                  v['organizationShortName'] ?? v['organizationName'])));
      }
    }
    out.sort((a, b) {
      final c = b.day.compareTo(a.day);
      return c != 0
          ? c
          : (a.entry.isEmpty ? a.exit : a.entry)
              .compareTo(b.entry.isEmpty ? b.exit : b.entry);
    });
    return out;
  }

  Map<String, String> toJson() => {
        'date': day,
        'in': entry,
        'out': exit,
        'duration': duration,
        'organizationShortName': school
      };
  static String summary(List<SchoolVisit> visits, String day) {
    final today = visits.where((v) => v.day == day).toList();
    if (today.isEmpty) return 'Сегодня проходов нет';
    final last = today.last;
    if (last.exit.isEmpty) return 'Зашёл в школу в ${last.entry}';
    final first =
        today.map((v) => v.entry).where((s) => s.isNotEmpty).firstOrNull;
    return first == null
        ? 'Вышел из школы в ${last.exit}'
        : 'Зашёл в $first · вышел в ${last.exit}';
  }
}

const meshHelpEntries = [
  SectionRecord('Как войти через mos.ru?',
      group: 'Аккаунт',
      description:
          'Нажмите «Войти через mos.ru», завершите вход на странице mos.ru и дождитесь открытия расписания. Для другого ребёнка нажмите имя в шапке расписания.'),
  SectionRecord('Почему изменился средний балл?',
      group: 'Оценки',
      description:
          'Откройте предмет и нажмите оценку: в карточке показан её вес. В калькуляторе можно примерить оценку, не меняя дневник.'),
  SectionRecord('Как выполнить ЦДЗ?',
      group: 'Учёба',
      description:
          'Откройте задание, выберите материал и нажмите «Выполнить». После закрытия интерактива результат появится в уроке, если работа уже проверена.'),
  SectionRecord('Где посмотреть проходы в школу?',
      group: 'Москвёнок',
      description:
          'В профиле нажмите плашку прохода. В истории показаны отдельные посещения, а не отметки о присутствии на уроках.'),
  SectionRecord('Как найти свой результат олимпиады?',
      group: 'Олимпиады',
      description:
          'Школа → Олимпиады → Портал олимпиад МЭШ → Результаты и архив. Выберите олимпиаду и откройте вкладку «Результаты».'),
  SectionRecord('Где найти видеоинструкции МЭШ?',
      group: 'Видеоинструкции',
      description:
          'Выберите свою роль в официальном каталоге и откройте нужный урок.',
      links: {'Каталог видеоинструкций': 'https://school.mos.ru/help/videos/'}),
  SectionRecord('Работа с тестами в библиотеке',
      group: 'Инструкции',
      description:
          'Официальные инструкции по работе с проверочными материалами.',
      links: {
        'О тестовых заданиях':
            'https://school.mos.ru/help/instructions/library/tests/createtesttask',
        'О тестах':
            'https://school.mos.ru/help/instructions/library/tests/newtest'
      }),
];

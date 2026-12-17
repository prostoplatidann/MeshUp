part of '../olympiad_models.dart';

class OlympiadDictEntry {
  final String id;
  final String name;
  final String fullName;

  const OlympiadDictEntry({
    required this.id,
    required this.name,
    this.fullName = '',
  });

  String get displayName => name.isNotEmpty ? name : fullName;

  factory OlympiadDictEntry.fromJson(Map<String, dynamic> json) {
    final id = OlympiadParsing.cleanStr(json['id'] ?? json['code']);
    final name = OlympiadParsing.cleanStr(
      json['name'] ?? json['shortName'] ?? json['value'] ?? json['title'],
    );
    final full = OlympiadParsing.cleanStr(json['fullName'] ?? json['description']);
    return OlympiadDictEntry(
      id: id,
      name: name.isNotEmpty ? name : full,
      fullName: full,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (fullName.isNotEmpty) 'fullName': fullName,
      };

  static List<OlympiadDictEntry> parseList(dynamic decoded) {
    final raw = decoded is List
        ? decoded
        : (decoded is Map && decoded['data'] is List
            ? decoded['data'] as List
            : (decoded is Map && decoded['content'] is List
                ? decoded['content'] as List
                : const []));
    final out = <OlympiadDictEntry>[];
    for (final item in raw) {
      // /years returns integer start years rather than dictionary objects.
      if (item is int) {
        out.add(OlympiadDictEntry(id: '$item', name: '$item/${item + 1}'));
        continue;
      }
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      if (map['deletedAt'] != null &&
          OlympiadParsing.cleanStr(map['deletedAt']).isNotEmpty) {
        continue;
      }
      final entry = OlympiadDictEntry.fromJson(map);
      if (entry.id.isNotEmpty && entry.displayName.isNotEmpty) {
        out.add(entry);
      }
    }
    return out;
  }
}

class OlympiadDictionaries {
  final Map<String, String> subjects;
  final Map<String, String> stages;
  final Map<String, String> levels;
  final Map<String, String> rewards;
  final Map<String, String> participationStatuses;
  final Map<String, String> parallels;
  final List<OlympiadDictEntry> years;
  final String studentParallelId;

  const OlympiadDictionaries({
    this.subjects = const {},
    this.stages = const {},
    this.levels = const {},
    this.rewards = const {},
    this.participationStatuses = const {},
    this.parallels = const {},
    this.years = const [],
    this.studentParallelId = '',
  });

  static const Map<String, String> defaultSubjects = {
    '33623635': 'Математика',
    '33623623': 'Информатика',
    '33623587': 'Технология',
    '33623574': 'Экология',
    '33623620': 'География',
    '33623577': 'Химия',
  };

  static const Map<String, String> defaultStages = {
    'School': 'Школьный этап',
    'Municipal': 'Муниципальный этап',
    'Regional': 'Региональный этап',
    'Final': 'Заключительный этап',
    'Additional qualifying': 'Отборочный этап',
    'Qualifying': 'Отборочный этап',
    'Invitational': 'Пригласительный этап',
    'All-Russian': 'Всероссийский этап',
    'International': 'Международный этап',
  };

  static const Map<String, String> defaultLevels = {
    'I': 'I уровень',
    'II': 'II уровень',
    'III': 'III уровень',
    'levelless': 'Вне перечня',
  };

  static const Map<String, String> defaultRewards = {
    'WINNER': 'Победитель',
    'AWARDEE': 'Призёр',
    'HONOURABLE_MENTION': 'Похвальная грамота',
    'PARTICIPANT': 'Участник',
    'NOT_ASSIGNED': 'Без статуса',
  };

  static const Map<String, String> defaultParticipationStatuses = {
    'IN_COMPETITION': 'В конкурсе',
    'OUT_OF_COMPETITION': 'Вне конкурса',
    'DISQUALIFICATION': 'Дисквалификация',
    'CANCELED': 'Аннулировано',
  };

  String subjectLabel(String id) =>
      subjects[id] ?? defaultSubjects[id] ?? '';

  String stageLabel(String code) {
    final clean = code.trim();
    if (clean.isEmpty) return '';
    return defaultStages[clean] ?? stages[clean] ?? clean;
  }

  String levelLabel(String code) {
    final clean = code.trim();
    if (clean.isEmpty) return '';
    return defaultLevels[clean] ?? levels[clean] ?? clean;
  }

  String rewardLabel(String code) {
    final clean = code.trim();
    if (clean.isEmpty) return '';
    return defaultRewards[clean] ?? rewards[clean] ?? clean;
  }

  String participationStatusLabel(String code) {
    final clean = code.trim();
    if (clean.isEmpty) return '';
    return defaultParticipationStatuses[clean] ??
        participationStatuses[clean] ??
        clean;
  }

  String parallelLabel(String id) {
    final clean = id.trim();
    if (clean.isEmpty) return '';
    final found = parallels[clean];
    if (found != null && found.isNotEmpty) return found;
    // Direct integer grade fallback (1..11)
    final numGrade = int.tryParse(clean);
    if (numGrade != null && numGrade >= 1 && numGrade <= 11) {
      return '$numGrade кл.';
    }
    return '';
  }

  String formatParallels(List<String> ids) {
    if (ids.isEmpty) return '';
    final nums = <int>[];
    final labels = <String>[];
    for (final id in ids) {
      final raw = parallelLabel(id);
      if (raw.isEmpty) continue;
      final m = RegExp(r'(\d{1,2})').firstMatch(raw);
      if (m != null) {
        final g = int.tryParse(m.group(1)!);
        if (g != null && g >= 1 && g <= 11) {
          nums.add(g);
          continue;
        }
      }
      labels.add(raw);
    }
    if (nums.isNotEmpty) {
      final sorted = nums.toSet().toList()..sort();
      if (sorted.length == 1) return '${sorted.first} класс';
      final isContiguous =
          sorted.last - sorted.first == sorted.length - 1;
      if (isContiguous) {
        return '${sorted.first}–${sorted.last} кл.';
      }
      return '${sorted.join(', ')} кл.';
    }
    return labels.toSet().join(', ');
  }

  Map<String, dynamic> toJson() => {
        'subjects': subjects,
        'stages': stages,
        'levels': levels,
        'rewards': rewards,
        'participationStatuses': participationStatuses,
        'parallels': parallels,
        'years': years.map((e) => e.toJson()).toList(),
        'studentParallelId': studentParallelId,
      };

  factory OlympiadDictionaries.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OlympiadDictionaries();
    Map<String, String> readStrMap(String key) {
      final v = json[key];
      if (v is! Map) return const {};
      final out = <String, String>{};
      v.forEach((k, val) {
        final ks = OlympiadParsing.cleanStr(k);
        final vs = OlympiadParsing.cleanStr(val);
        if (ks.isNotEmpty && vs.isNotEmpty) out[ks] = vs;
      });
      return out;
    }

    return OlympiadDictionaries(
      subjects: readStrMap('subjects'),
      stages: readStrMap('stages'),
      levels: readStrMap('levels'),
      rewards: readStrMap('rewards'),
      participationStatuses: readStrMap('participationStatuses'),
      parallels: readStrMap('parallels'),
      years: OlympiadDictEntry.parseList(json['years']),
      studentParallelId: OlympiadParsing.cleanStr(json['studentParallelId']),
    );
  }
}

class OlympiadRegulatoryDoc {
  final String id;
  final String name;
  final String link;
  final int order;

  const OlympiadRegulatoryDoc({
    required this.id,
    required this.name,
    required this.link,
    this.order = 0,
  });

  /// Official MESH `/document/regulatory` fallback links.
  static const List<OlympiadRegulatoryDoc> defaults = [
    OlympiadRegulatoryDoc(
      id: 'vos',
      name: 'Всероссийская олимпиада школьников в Москве (ВсОШ)',
      link: 'https://всош.цпм.рф',
      order: 1,
    ),
    OlympiadRegulatoryDoc(
      id: 'mosh',
      name: 'Московская олимпиада школьников — график проведения (МОШ)',
      link: 'https://мош.цпм.рф/schedule',
      order: 2,
    ),
    OlympiadRegulatoryDoc(
      id: 'cpm',
      name: 'Центр педагогического мастерства (ЦПМ)',
      link: 'https://цпм.рф',
      order: 3,
    ),
    OlympiadRegulatoryDoc(
      id: 'museum',
      name: 'Олимпиада «Музеи. Парки. Усадьбы»',
      link: 'https://museum.cpm.moscow/',
      order: 4,
    ),
    OlympiadRegulatoryDoc(
      id: 'order678',
      name: 'Порядок проведения ВсОШ (Приказ Минпросвещения № 678)',
      link: 'http://publication.pravo.gov.ru/Document/View/0001202103050027',
      order: 5,
    ),
  ];

  factory OlympiadRegulatoryDoc.fromJson(Map<String, dynamic> json) {
    final link = OlympiadParsing.sanitizeHttpUrl(
      OlympiadParsing.cleanStr(json['link'] ?? json['url']),
      allowBareDomain: true,
    );
    return OlympiadRegulatoryDoc(
      id: OlympiadParsing.cleanStr(json['id']),
      name: OlympiadParsing.cleanStr(json['name'] ?? json['title']),
      link: link,
      order: OlympiadParsing.tryInt(json['order']) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'link': link,
        'order': order,
      };

  static List<OlympiadRegulatoryDoc> parseList(dynamic decoded) {
    final list = decoded is List
        ? decoded
        : (decoded is Map && decoded['data'] is List
            ? decoded['data'] as List
            : const []);
    final docs = list
        .whereType<Map>()
        .map((m) => OlympiadRegulatoryDoc.fromJson(Map<String, dynamic>.from(m)))
        .where((d) => d.name.isNotEmpty && d.link.isNotEmpty)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return docs;
  }
}

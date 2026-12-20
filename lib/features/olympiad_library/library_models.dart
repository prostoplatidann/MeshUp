import '../../core/models/practice_grade.dart';
import '../../core/models/olympiad_models.dart';

/// Only public web links belong in this library. Never route these through a
/// school session, accept embedded credentials, or fetch a file:// resource.
Uri? publicLink(String raw, {Uri? base, bool httpsOnly = false}) {
  if (raw.trim().isEmpty || raw.length > 2048 || raw.trimLeft().startsWith('#'))
    return null;
  try {
    final url = base == null ? raw : base.resolve(raw.trim()).toString();
    final safe = OlympiadParsing.sanitizeHttpUrl(url);
    final u = Uri.tryParse(safe);
    if (u == null ||
        !{'http', 'https'}.contains(u.scheme) ||
        httpsOnly && u.scheme != 'https' ||
        u.userInfo.isNotEmpty ||
        u.hasPort && u.port != (u.scheme == 'https' ? 443 : 80)) return null;
    if (!RegExp(r'^(?:[a-z0-9-]+\.)+(?:[a-z]{2,63}|xn--[a-z0-9-]+)$')
            .hasMatch(u.host) ||
        RegExp(r'\.(local|localhost|internal|lan|home)$').hasMatch(u.host) ||
        u.queryParameters.keys.any((k) => RegExp(
                r'token|signature|password|^sig$|^api[_-]?key$|^x-amz-',
                caseSensitive: false)
            .hasMatch(k))) return null;
    return u.removeFragment();
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

enum PageKind { news, materials, discover }

class SourcePage {
  final PageKind kind;
  final Uri url;
  const SourcePage(this.kind, this.url);
  String get key => '${kind.name}:$url';
  Map<String, String> toJson() => {'kind': kind.name, 'url': url.toString()};
  static SourcePage? parse(Object? raw) {
    if (raw is! Map) return null;
    final kind =
        PageKind.values.where((e) => e.name == raw['kind']).firstOrNull;
    final uri = publicLink('${raw['url'] ?? ''}', httpsOnly: true);
    return kind == null || uri == null ? null : SourcePage(kind, uri);
  }
}

class Organizer {
  final String id, title, subjects;
  final List<Uri> sites;
  final List<SourcePage> pages;
  final List<Publication> references;
  final Map<String, String> profileLevels;
  const Organizer(this.id, this.title, this.subjects, this.sites, this.pages,
      {this.references = const [], this.profileLevels = const {}});
  bool get personal => id.startsWith('own-');
  Map<String, Object> toJson() => {
        'id': id,
        'title': title,
        'subjects': subjects,
        'sites': sites.map((u) => u.toString()).toList(),
        'pages': pages.map((p) => p.toJson()).toList(),
        if (profileLevels.isNotEmpty) 'profileLevels': profileLevels
      };
  static Organizer? parse(Object? raw) {
    if (raw is! Map || raw['sites'] is! List) return null;
    final sites = (raw['sites'] as List)
        .whereType<String>()
        .map((s) => publicLink(s))
        .nonNulls
        .take(6)
        .toList();
    final id = '${raw['id'] ?? ''}', title = '${raw['title'] ?? ''}'.trim();
    if (!RegExp(r'^[a-z0-9-]{1,64}$').hasMatch(id) ||
        title.isEmpty ||
        title.length > 160 ||
        sites.isEmpty) return null;
    return Organizer(
        id,
        title,
        '${raw['subjects'] ?? ''}',
        sites,
        (raw['pages'] is List ? raw['pages'] as List : const [])
            .map(SourcePage.parse)
            .nonNulls
            .take(6)
            .toList(),
        profileLevels: {
          if (raw['profileLevels'] is Map)
            for (final entry in (raw['profileLevels'] as Map).entries)
              if (entry.key is String &&
                  const {'I', 'II', 'III'}.contains(entry.value))
                entry.key as String: entry.value as String,
        },
        references:
            (raw['references'] is List ? raw['references'] as List : const [])
                .map(Publication.parse)
                .nonNulls
                .take(10)
                .toList());
  }
}

enum PublicationKind { news, material }

class Publication {
  final String title;
  final Uri url;
  final PublicationKind kind;
  final String date;
  final List<int> grades;
  final bool practice;
  const Publication(this.title, this.url, this.kind,
      {this.date = '', this.grades = const [], this.practice = false});
  Map<String, Object> toJson() => {
        'title': title,
        'url': '$url',
        'kind': kind.name,
        'date': date,
        if (practice) 'practice': true,
        if (grades.isNotEmpty) 'grades': grades
      };
  static Publication? parse(Object? raw) {
    if (raw is! Map) return null;
    final uri = publicLink('${raw['url'] ?? ''}'),
        title = '${raw['title'] ?? ''}'.trim();
    final kind =
        PublicationKind.values.where((k) => k.name == raw['kind']).firstOrNull;
    return uri == null || title.isEmpty || kind == null
        ? null
        : Publication(title, uri, kind,
            date: '${raw['date'] ?? ''}',
            practice: raw['practice'] == true,
            grades: PracticeGrade.numbers(raw['grades']));
  }
}

class PageSnapshot {
  final DateTime checked;
  final List<Publication> entries;
  const PageSnapshot(this.checked, this.entries);
  Map<String, Object> toJson() => {
        'checked': checked.toIso8601String(),
        'entries': entries.map((e) => e.toJson()).toList()
      };
  static PageSnapshot? parse(Object? raw) {
    if (raw is! Map || raw['entries'] is! List) return null;
    final at = DateTime.tryParse('${raw['checked']}');
    return at == null
        ? null
        : PageSnapshot(
            at,
            (raw['entries'] as List)
                .map(Publication.parse)
                .nonNulls
                .take(40)
                .toList());
  }
}

import 'practice_grade.dart';
import 'dart:convert';
import '../services/native_bridge.dart';
import '../utils/date_utils.dart';

enum OlympiadLiveState {
  ongoing,
  upcoming,
  finished,
}

/// Shared string/URL/number parsing helpers for MESH `constuweb` & `studentportfolioweb`.
class OlympiadParsing {
  static final RegExp _safeIdRe = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  static final RegExp _bareUrlRe = RegExp(
    r'https?://[^\s<>"\)\]]+',
    caseSensitive: false,
  );

  static String cleanStr(dynamic v) {
    if (v == null) return '';
    final s = v.toString().trim();
    if (s.isEmpty || s == 'null' || s == 'undefined') return '';
    return s;
  }

  static double? tryDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    final s = cleanStr(v).replaceAll(',', '.');
    if (s.isEmpty) return null;
    return double.tryParse(s);
  }

  static int? tryInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    final s = cleanStr(v);
    if (s.isEmpty) return null;
    return int.tryParse(s);
  }

  static bool isSafePathSegmentId(String id) => _safeIdRe.hasMatch(id.trim());

  /// Converts an HTTP(S) URL whose host contains internationalized (e.g. Cyrillic `.рф`)
  /// labels into valid RFC 3492 Punycode ASCII so `Uri.tryParse` and Android `launchUrl`
  /// always handle official portals like `https://всош.цпм.рф` and `https://мош.цпм.рф/schedule`.
  static String _normalizeIdnHttpUrl(String input) {
    final m = RegExp(
      r'^(https?)://([^/?#@\s]+)(.*)$',
      caseSensitive: false,
    ).firstMatch(input);
    if (m == null) return input;
    final scheme = m.group(1)!.toLowerCase();
    final authority = m.group(2)!;
    final rest = m.group(3)!;

    // Split optional `:port`
    var host = authority;
    var portSuffix = '';
    final lastColon = authority.lastIndexOf(':');
    if (lastColon > 0 &&
        RegExp(r'^\d{1,5}$').hasMatch(authority.substring(lastColon + 1))) {
      host = authority.substring(0, lastColon);
      portSuffix = authority.substring(lastColon);
    }

    final hasNonAscii = host.runes.any((r) => r >= 0x80);
    if (!hasNonAscii) return '$scheme://$host$portSuffix$rest';

    final labels = host.split('.');
    final asciiLabels = <String>[];
    for (final rawLabel in labels) {
      final label = rawLabel.trim().toLowerCase();
      if (label.isEmpty) return '';
      if (label.runes.every((r) => r < 0x80)) {
        asciiLabels.add(label);
      } else {
        final encoded = _punycodeEncodeLabel(label);
        if (encoded.isEmpty) return '';
        asciiLabels.add('xn--$encoded');
      }
    }
    return '$scheme://${asciiLabels.join('.')}$portSuffix$rest';
  }

  /// Standard RFC 3492 Punycode encoder for a single lowercase domain label.
  static String _punycodeEncodeLabel(String input) {
    const base = 36;
    const tMin = 1;
    const tMax = 26;
    const skew = 38;
    const damp = 700;
    const initialBias = 72;
    const initialN = 0x80;

    int adapt(int deltaVal, int numPoints, bool firstTime) {
      var d = firstTime ? deltaVal ~/ damp : deltaVal >> 1;
      d += d ~/ numPoints;
      var k = 0;
      while (d > ((base - tMin) * tMax) >> 1) {
        d ~/= base - tMin;
        k += base;
      }
      return k + (((base - tMin + 1) * d) ~/ (d + skew));
    }

    int encodeDigit(int d) => d < 26 ? d + 0x61 : d - 26 + 0x30;

    final cps = input.runes.toList();
    final out = StringBuffer();
    for (final cp in cps) {
      if (cp < 0x80) out.writeCharCode(cp);
    }
    final basicLen = out.length;
    var handled = basicLen;
    if (basicLen > 0) out.writeCharCode(0x2D); // '-'

    var n = initialN;
    var delta = 0;
    var bias = initialBias;

    while (handled < cps.length) {
      var minCp = 0x10FFFF;
      for (final cp in cps) {
        if (cp >= n && cp < minCp) minCp = cp;
      }
      delta += (minCp - n) * (handled + 1);
      n = minCp;

      for (final cp in cps) {
        if (cp < n) {
          delta++;
        } else if (cp == n) {
          var q = delta;
          for (var k = base;; k += base) {
            final t = k <= bias
                ? tMin
                : (k >= bias + tMax ? tMax : k - bias);
            if (q < t) break;
            out.writeCharCode(encodeDigit(t + ((q - t) % (base - t))));
            q = (q - t) ~/ (base - t);
          }
          out.writeCharCode(encodeDigit(q));
          bias = adapt(delta, handled + 1, handled == basicLen);
          delta = 0;
          handled++;
        }
      }
      delta++;
      n++;
    }
    return out.toString();
  }

  /// Strictly permits only `http://` and `https://` URLs with a non-empty host
  /// (including Cyrillic IDN `.рф` domains converted via Punycode).
  /// Blocks `javascript:`, `data:`, `file:`, `intent:`, `vbscript:`, etc.
  static String sanitizeHttpUrl(
    String raw, {
    bool allowBareDomain = false,
  }) {
    var s = raw.trim();
    if (s.isEmpty || s == 'null') return '';
    // Strip trailing punctuation sometimes captured around bare links.
    while (s.isNotEmpty && '.,;:!?'.contains(s[s.length - 1])) {
      s = s.substring(0, s.length - 1).trim();
    }
    if (s.isEmpty) return '';

    final colonIdx = s.indexOf(':');
    if (colonIdx > 0) {
      final schemeCandidate = s.substring(0, colonIdx).toLowerCase();
      if (RegExp(r'^[a-z][a-z0-9+.-]*$').hasMatch(schemeCandidate)) {
        if (schemeCandidate != 'http' && schemeCandidate != 'https') {
          return '';
        }
      }
    } else if (allowBareDomain && s.contains('.') && !s.contains(' ')) {
      s = 'https://$s';
    } else if (s.startsWith('/api/contests/') || s.startsWith('/contests/')) {
      s = 'https://school.mos.ru$s';
    } else {
      return '';
    }

    final normalized = _normalizeIdnHttpUrl(s);
    if (normalized.isEmpty) return '';
    final uri = Uri.tryParse(normalized);
    if (uri == null) return '';
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return '';
    if (uri.host.trim().isEmpty) return '';
    if (uri.userInfo.isNotEmpty) return '';
    return uri.toString();
  }

  /// Formats a numeric score neatly in Russian (`18`, `18,5`).
  static String formatScoreNum(double value) {
    final roundedInt = value.roundToDouble();
    if ((value - roundedInt).abs() < 0.001) {
      return roundedInt.toInt().toString();
    }
    final oneDec = (value * 10).roundToDouble() / 10;
    if ((value - oneDec).abs() < 0.005) {
      return value.toStringAsFixed(1).replaceAll('.', ',');
    }
    return value
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '')
        .replaceAll('.', ',');
  }

  static String formatScorePair(double? score, double? maxScore) {
    if (score == null) return '';
    final s = formatScoreNum(score);
    if (maxScore != null && maxScore > 0) {
      return '$s из ${formatScoreNum(maxScore)}';
    }
    return s;
  }

  static DateTime? tryParseTimestamp(String raw) {
    final s = cleanStr(raw);
    if (s.isEmpty) return null;
    final direct = DateTime.tryParse(s);
    if (direct != null) return direct.toLocal();
    final ru = MeshDateUtils.tryParseIso(s);
    return ru;
  }

  /// Parses date-only strings as end-of-day `23:59:59` so single-day contests
  /// remain `ongoing` throughout the day.
  static DateTime? _parseFinishBound(String raw) {
    final s = cleanStr(raw);
    if (s.isEmpty) return null;
    final hasExplicitTime = s.contains('T') || s.contains(':');
    final dt = tryParseTimestamp(s);
    if (dt == null) return null;
    if (!hasExplicitTime) {
      return DateTime(dt.year, dt.month, dt.day, 23, 59, 59);
    }
    return dt;
  }

  static const Set<String> _terminalStatusCodes = {
    'REVIEW_STARTED',
    'REWARDING',
    'APPEAL',
    'APPEAL_STARTED',
    'APPEAL_FINISHED',
    'PUBLISHED_PRELIMINARY_RESULTS',
    'PUBLISHED_FINAL_RESULTS',
    'RESULTS_PUBLISHED',
    'FINISHED',
    'COMPLETED',
    'ARCHIVED',
    'CANCELED',
    'CANCELLED',
    'CLOSED',
  };

  static const Set<String> _pendingReviewCodes = {
    'REVIEW_STARTED',
    'REWARDING',
    'APPEAL',
    'APPEAL_STARTED',
    'PUBLISHED_PRELIMINARY_RESULTS',
  };

  static const Set<String> _activeStatusCodes = {
    'STARTED',
    'IN_PROGRESS',
    'RUNNING',
    'ACTIVE',
    'OPEN',
  };

  static const Set<String> _upcomingStatusCodes = {
    'PLANNED',
    'SCHEDULED',
    'CREATED',
    'PUBLISHED',
    'ANNOUNCED',
    'NOT_STARTED',
    'WAITING',
    'REGISTRATION_NOT_STARTED',
    'REGISTRATION_OPEN',
  };

  static bool isPendingResultsCode(String statusCode) =>
      _pendingReviewCodes.contains(statusCode.trim().toUpperCase());

  static OlympiadLiveState classifyState({
    String startAt = '',
    String finishAt = '',
    String statusCode = '',
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now()).toLocal();
    final code = statusCode.trim().toUpperCase();

    if (_terminalStatusCodes.contains(code)) {
      return OlympiadLiveState.finished;
    }

    final startDt = tryParseTimestamp(startAt);
    final finishDt = _parseFinishBound(finishAt);

    if (startDt != null && finishDt != null) {
      if (current.isBefore(startDt)) return OlympiadLiveState.upcoming;
      if (!current.isAfter(finishDt)) return OlympiadLiveState.ongoing;
      return OlympiadLiveState.finished;
    }

    if (startDt != null) {
      if (current.isBefore(startDt)) return OlympiadLiveState.upcoming;
      final sameDay = startDt.year == current.year &&
          startDt.month == current.month &&
          startDt.day == current.day;
      if (sameDay || _activeStatusCodes.contains(code)) {
        return OlympiadLiveState.ongoing;
      }
      return OlympiadLiveState.finished;
    }

    if (finishDt != null) {
      return current.isAfter(finishDt)
          ? OlympiadLiveState.finished
          : OlympiadLiveState.ongoing;
    }

    if (_activeStatusCodes.contains(code)) return OlympiadLiveState.ongoing;
    if (_upcomingStatusCodes.contains(code)) return OlympiadLiveState.upcoming;
    return OlympiadLiveState.finished;
  }

  /// Calendar visibility is intentionally more permissive than starting a test.
  /// Never treat an open registration, a submitted work or a future end date
  /// alone as permission to start. Check the current time again on tap.
  static bool isTourActive(
      {required String startAt,
      required String finishAt,
      required String statusCode,
      String passingState = '',
      DateTime? now}) {
    final code = statusCode.trim().toUpperCase();
    if (_terminalStatusCodes.contains(code) ||
        code.startsWith('REGISTRATION') ||
        {'FINISHED', 'FINISHED_TEST', 'UNREGISTERED'}
            .contains(passingState.toUpperCase())) return false;
    final at = now ?? DateTime.now(),
        start = tryParseTimestamp(startAt),
        end = _parseFinishBound(finishAt);
    if (start != null && at.isBefore(start) || end != null && !at.isBefore(end))
      return false;
    return start != null && end != null || _activeStatusCodes.contains(code);
  }

  static String formatStatusLabel(
    String statusCode,
    OlympiadLiveState state,
  ) {
    switch (statusCode.trim().toUpperCase()) {
      case 'REVIEW_STARTED':
        return 'Идёт проверка';
      case 'REWARDING':
        return 'Подведение итогов';
      case 'APPEAL':
      case 'APPEAL_STARTED':
        return 'Приём апелляций';
      case 'APPEAL_FINISHED':
        return 'Апелляции рассмотрены';
      case 'PUBLISHED_PRELIMINARY_RESULTS':
        return 'Предварительные итоги';
      case 'PUBLISHED_FINAL_RESULTS':
      case 'RESULTS_PUBLISHED':
        return 'Итоги опубликованы';
      case 'REGISTRATION_OPEN':
        return state == OlympiadLiveState.upcoming
            ? 'Открыта регистрация'
            : 'Уже идёт';
      case 'CANCELED':
      case 'CANCELLED':
        return 'Отменена';
      default:
        switch (state) {
          case OlympiadLiveState.ongoing:
            return 'Уже идёт';
          case OlympiadLiveState.upcoming:
            return 'Предстоящая';
          case OlympiadLiveState.finished:
            return 'Завершена';
        }
    }
  }

  /// Extracts a subject hint from a Russian olympiad title when dictionary lookup misses.
  static String inferSubjectFromTitle(String title) {
    final lower = title.toLowerCase().replaceAll('ё', 'е');
    const patterns = <(String, String)>[
      ('математик', 'Математика'),
      ('информатик', 'Информатика'),
      ('программирован', 'Информатика'),
      ('искусственн', 'Искусственный интеллект'),
      ('робототехник', 'Робототехника'),
      ('физик', 'Физика'),
      ('астрономи', 'Астрономия'),
      ('хими', 'Химия'),
      ('биологи', 'Биология'),
      ('генети', 'Биология'),
      ('экологи', 'Экология'),
      ('географи', 'География'),
      ('русскому языку', 'Русский язык'),
      ('русский язык', 'Русский язык'),
      ('лингвистик', 'Лингвистика'),
      ('литератур', 'Литература'),
      ('истори', 'История'),
      ('обществознан', 'Обществознание'),
      ('экономик', 'Экономика'),
      ('финансов', 'Финансовая грамотность'),
      ('праву', 'Право'),
      ('право', 'Право'),
      ('английск', 'Английский язык'),
      ('немецк', 'Немецкий язык'),
      ('французск', 'Французский язык'),
      ('испанск', 'Испанский язык'),
      ('китайск', 'Китайский язык'),
      ('итальянск', 'Итальянский язык'),
      ('технологи', 'Технология'),
      ('труд', 'Труд (технология)'),
      ('черчени', 'Черчение'),
      ('искусств', 'МХК'),
      ('мхк', 'МХК'),
      ('изобразительн', 'ИЗО'),
      ('физической культур', 'Физкультура'),
      ('безопасност', 'ОБЗР'),
      ('обзр', 'ОБЗР'),
      ('обж', 'ОБЗР'),
      ('предприниматель', 'Предпринимательство'),
      ('музеи. парки', 'Музеи. Парки. Усадьбы'),
    ];
    for (final (needle, label) in patterns) {
      if (lower.contains(needle)) return label;
    }
    return '';
  }

  static Iterable<String> extractBareUrls(String text) sync* {
    for (final m in _bareUrlRe.allMatches(text)) {
      final clean = sanitizeHttpUrl(m.group(0) ?? '');
      if (clean.isNotEmpty) yield clean;
    }
  }
}

class DraftJsLink {
  final String label;
  final String url;

  const DraftJsLink({
    required this.label,
    required this.url,
  });
}

class DraftJsContent {
  final String plainText;
  final List<DraftJsLink> links;

  const DraftJsContent({
    required this.plainText,
    this.links = const [],
  });

  bool get isEmpty => plainText.trim().isEmpty && links.isEmpty;

  /// Parses MESH `additionalInfo.contestDescription` stored as serialized Draft.js JSON
  /// (`{ "blocks": [...], "entityMap": { "0": { "type": "LINK", "data": { "url": "..." } } } }`),
  /// gracefully falling back to plain text.
  static DraftJsContent parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'null') {
      return const DraftJsContent(plainText: '');
    }

    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map && decoded['blocks'] is List) {
          final blocks = decoded['blocks'] as List;
          final entityMap = decoded['entityMap'] is Map
              ? Map<String, dynamic>.from(
                  (decoded['entityMap'] as Map).map(
                    (k, v) => MapEntry(k.toString(), v),
                  ),
                )
              : const <String, dynamic>{};

          final lines = <String>[];
          final links = <DraftJsLink>[];
          final seenUrls = <String>{};
          var orderedCounter = 0;

          for (final item in blocks) {
            if (item is! Map) continue;
            final text = item['text']?.toString() ?? '';
            final type = item['type']?.toString() ?? 'unstyled';
            final ranges = item['entityRanges'] as List? ?? const [];

            // Draft.js offsets count Unicode scalar values (runes), not UTF-16 units.
            final runes = text.runes.toList();
            for (final r in ranges) {
              if (r is! Map) continue;
              final key = r['key']?.toString() ?? '';
              final entity = entityMap[key];
              if (entity is! Map) continue;
              final entType = entity['type']?.toString().toUpperCase() ?? '';
              if (entType != 'LINK') continue;
              final data = entity['data'];
              if (data is! Map) continue;
              final rawUrl = OlympiadParsing.cleanStr(
                data['url'] ?? data['href'] ?? data['link'],
              );
              final safeUrl = OlympiadParsing.sanitizeHttpUrl(
                rawUrl,
                allowBareDomain: true,
              );
              if (safeUrl.isEmpty || !seenUrls.add(safeUrl)) continue;

              final offset = (OlympiadParsing.tryInt(r['offset']) ?? 0)
                  .clamp(0, runes.length);
              final length = (OlympiadParsing.tryInt(r['length']) ?? 0)
                  .clamp(0, runes.length - offset);
              final slice = length > 0
                  ? String.fromCharCodes(runes.sublist(offset, offset + length))
                      .trim()
                  : '';
              links.add(
                DraftJsLink(
                  label: slice.isNotEmpty ? slice : _hostLabel(safeUrl),
                  url: safeUrl,
                ),
              );
            }

            for (final bare in OlympiadParsing.extractBareUrls(text)) {
              if (seenUrls.add(bare)) {
                links.add(DraftJsLink(label: _hostLabel(bare), url: bare));
              }
            }

            final cleanLine = text.trim();
            if (cleanLine.isEmpty) {
              orderedCounter = 0;
              if (lines.isNotEmpty && lines.last.isNotEmpty) {
                lines.add('');
              }
              continue;
            }

            if (type == 'unordered-list-item') {
              orderedCounter = 0;
              lines.add('• $cleanLine');
            } else if (type == 'ordered-list-item') {
              orderedCounter++;
              lines.add('$orderedCounter. $cleanLine');
            } else {
              orderedCounter = 0;
              lines.add(cleanLine);
            }
          }

          while (lines.isNotEmpty && lines.last.isEmpty) {
            lines.removeLast();
          }

          return DraftJsContent(
            plainText: lines.join('\n'),
            links: links,
          );
        }
      } catch (_) {
        // Fall through to plain text treatment below.
      }
    }

    // Plain-text fallback (strip simple HTML tags if any).
    final stripped = trimmed
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&laquo;', '«')
        .replaceAll('&raquo;', '»')
        .replaceAll('&mdash;', '—')
        .replaceAll('&amp;', '&')
        .trim();

    final seen = <String>{};
    final links = <DraftJsLink>[];
    for (final bare in OlympiadParsing.extractBareUrls(stripped)) {
      if (seen.add(bare)) {
        links.add(DraftJsLink(label: _hostLabel(bare), url: bare));
      }
    }
    return DraftJsContent(plainText: stripped, links: links);
  }

  static String _hostLabel(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    return uri.host.replaceFirst(RegExp(r'^www\.'), '');
  }
}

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
        name.contains('всероссийская олимпиада школьников')) return 'ВсОШ';
    if (RegExp(r'(?:^|\s)мош(?:\s|$)').hasMatch(name) ||
        name.contains('московская олимпиада школьников')) return 'МОШ';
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

class OlympiadScoreBreakdown {
  final double? mark;
  final double? markScale;
  final int totalCount;
  final int passedCount;
  final int partialPassedCount;
  final int wrongCount;

  const OlympiadScoreBreakdown({
    this.mark,
    this.markScale,
    this.totalCount = 0,
    this.passedCount = 0,
    this.partialPassedCount = 0,
    this.wrongCount = 0,
  });

  String get scoreLabel => OlympiadParsing.formatScorePair(mark, markScale);

  double? get scorePercent {
    if (mark == null || markScale == null || markScale! <= 0) return null;
    return (mark! / markScale!).clamp(0.0, 1.0);
  }

  int get effectiveTotalTasks {
    final sum = passedCount + partialPassedCount + wrongCount;
    return totalCount >= sum ? totalCount : sum;
  }

  int get unansweredCount {
    final diff =
        totalCount - (passedCount + partialPassedCount + wrongCount);
    return diff > 0 ? diff : 0;
  }

  bool get hasTaskBreakdown => effectiveTotalTasks > 0;

  factory OlympiadScoreBreakdown.fromJson(Map<String, dynamic> json) {
    return OlympiadScoreBreakdown(
      mark: OlympiadParsing.tryDouble(json['mark'] ?? json['score']),
      markScale: OlympiadParsing.tryDouble(json['markScale'] ?? json['maxScore']),
      totalCount: OlympiadParsing.tryInt(json['totalCount']) ?? 0,
      passedCount: OlympiadParsing.tryInt(json['passedCount']) ?? 0,
      partialPassedCount:
          OlympiadParsing.tryInt(json['partialPassedCount']) ?? 0,
      wrongCount: OlympiadParsing.tryInt(json['wrongCount']) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        if (mark != null) 'mark': mark,
        if (markScale != null) 'markScale': markScale,
        'totalCount': totalCount,
        'passedCount': passedCount,
        'partialPassedCount': partialPassedCount,
        'wrongCount': wrongCount,
      };
}

/// Per-task scores are optional; aggregate counters do not identify individual tasks.
class OlympiadTaskScore {
  final String title;
  final double? points, maximum;
  final String status;
  const OlympiadTaskScore(this.title, this.points, this.maximum, this.status);
  factory OlympiadTaskScore.fromJson(Map json, int number) {
    final earned = OlympiadParsing.tryDouble(json['mark'] ?? json['score']);
    final max =
        OlympiadParsing.tryDouble(json['markScale'] ?? json['maxScore']);
    final code = OlympiadParsing.cleanStr(json['status']).toUpperCase();
    final state = switch (code) {
      'PASSED' || 'CORRECT' => 'Верно',
      'PARTIAL' || 'PARTIALLY_CORRECT' => 'Частично',
      'WRONG' || 'INCORRECT' => 'Неверно',
      _ => earned == null || max == null || max <= 0
          ? ''
          : earned >= max
              ? 'Верно'
              : earned > 0
                  ? 'Частично'
                  : 'Неверно',
    };
    return OlympiadTaskScore(
        OlympiadParsing.cleanStr(json['name'] ?? 'Задание $number'),
        earned,
        max,
        state);
  }
  Map<String, dynamic> toJson() => {
        'name': title,
        'score': points,
        'maxScore': maximum,
        'status': {
          'Верно': 'CORRECT',
          'Частично': 'PARTIAL',
          'Неверно': 'WRONG'
        }[status]
      };
}

class OlympiadResultModel {
  final String resultId;
  final String contestId;
  final String participantId;
  final String startedAt;
  final String finishedAt;
  final bool? success;
  final int? rank;
  final bool finalResult;
  final String detailsUrl;
  final OlympiadScoreBreakdown? score;
  final String rewardCode;
  final String rewardName;
  final String participationStatusCode;
  final String participationStatusName;
  final String participationJustification;
  final List<OlympiadTaskScore> tasks;
  final bool inPortfolio;

  const OlympiadResultModel({
    required this.resultId,
    this.contestId = '',
    this.participantId = '',
    this.startedAt = '',
    this.finishedAt = '',
    this.success,
    this.rank,
    this.finalResult = false,
    this.detailsUrl = '',
    this.score,
    this.rewardCode = '',
    this.rewardName = '',
    this.participationStatusCode = '',
    this.participationStatusName = '',
    this.participationJustification = '',
    this.inPortfolio = false,
    this.tasks = const [],
  });

  bool get isWinner => rewardCode.toUpperCase() == 'WINNER';
  bool get isAwardee => rewardCode.toUpperCase() == 'AWARDEE';
  bool get isCommendation => rewardCode.toUpperCase() == 'HONOURABLE_MENTION';
  bool get isHighAward => isWinner || isAwardee || isCommendation;

  String rewardLabel(OlympiadDictionaries dict) {
    final code = rewardCode.trim().toUpperCase();
    if (code == 'NOT_ASSIGNED') return '';
    if (code.isNotEmpty) {
      final mapped = dict.rewardLabel(code);
      if (mapped.isNotEmpty && mapped != 'Без статуса') return mapped;
    }
    return rewardName;
  }

  String participationLabel(OlympiadDictionaries dict) {
    if (participationStatusName.isNotEmpty) return participationStatusName;
    return dict.participationStatusLabel(participationStatusCode);
  }

  int? get durationMinutes {
    final s = OlympiadParsing.tryParseTimestamp(startedAt);
    final f = OlympiadParsing.tryParseTimestamp(finishedAt);
    if (s == null || f == null || !f.isAfter(s)) return null;
    final mins = f.difference(s).inMinutes;
    return mins > 0 && mins <= 1440 ? mins : null;
  }

  static OlympiadResultModel? fromApiPayload(
    dynamic decoded, {
    String contestId = '',
  }) {
    if (decoded is! Map) return null;
    if (decoded['hasResult'] == false) return null;
    final inner = decoded['resultModel'] is Map
        ? Map<String, dynamic>.from(decoded['resultModel'] as Map)
        : (decoded.containsKey('resultId') || decoded.containsKey('score')
            ? Map<String, dynamic>.from(decoded)
            : null);
    if (inner == null) return null;
    return OlympiadResultModel.fromJson(inner, fallbackContestId: contestId);
  }

  factory OlympiadResultModel.fromJson(
    Map<String, dynamic> json, {
    String fallbackContestId = '',
  }) {
    var rewardCode = '';
    var rewardName = '';
    final rawReward = json['reward'];
    if (rawReward is Map) {
      rewardCode = OlympiadParsing.cleanStr(rawReward['code'] ?? rawReward['id']);
      rewardName = OlympiadParsing.cleanStr(rawReward['name'] ?? rawReward['fullName']);
    } else if (rawReward != null) {
      rewardCode = OlympiadParsing.cleanStr(rawReward);
    }
    if (rewardCode.isEmpty) {
      rewardCode = OlympiadParsing.cleanStr(json['rewardCode']);
    }
    if (rewardName.isEmpty) {
      rewardName = OlympiadParsing.cleanStr(json['rewardName']);
    }

    var pCode = '';
    var pName = '';
    var pJust = '';
    final rawPStatus = json['participationStatus'];
    if (rawPStatus is Map) {
      pCode = OlympiadParsing.cleanStr(rawPStatus['code'] ?? rawPStatus['id']);
      pName = OlympiadParsing.cleanStr(rawPStatus['name']);
      pJust = OlympiadParsing.cleanStr(rawPStatus['justification']);
    } else if (rawPStatus != null) {
      pCode = OlympiadParsing.cleanStr(rawPStatus);
    }
    if (pCode.isEmpty) {
      pCode = OlympiadParsing.cleanStr(json['participationStatusCode']);
    }
    if (pName.isEmpty) {
      pName = OlympiadParsing.cleanStr(json['participationStatusName']);
    }
    if (pJust.isEmpty) {
      pJust = OlympiadParsing.cleanStr(json['participationJustification']);
    }

    final score = json['score'] is Map
        ? OlympiadScoreBreakdown.fromJson(
            Map<String, dynamic>.from(json['score'] as Map),
          )
        : null;

    final rawDetails = OlympiadParsing.cleanStr(json['detailsUrl']);
    final safeDetails = OlympiadParsing.sanitizeHttpUrl(rawDetails);

    final tasks = json['tasks'] ?? json['taskResults'];
    return OlympiadResultModel(
      tasks: [
        if (tasks is List)
          for (final (i, task) in tasks.whereType<Map>().indexed)
            OlympiadTaskScore.fromJson(task, i + 1)
      ],
      resultId: OlympiadParsing.cleanStr(json['resultId'] ?? json['id']),
      contestId: OlympiadParsing.cleanStr(json['contestId']).isNotEmpty
          ? OlympiadParsing.cleanStr(json['contestId'])
          : fallbackContestId,
      participantId: OlympiadParsing.cleanStr(json['participantId']),
      startedAt: OlympiadParsing.cleanStr(json['startedAt']),
      finishedAt: OlympiadParsing.cleanStr(json['finishedAt']),
      success: json['success'] is bool ? json['success'] as bool : null,
      rank: OlympiadParsing.tryInt(json['rank']),
      finalResult: json['finalResult'] == true,
      detailsUrl: safeDetails,
      score: score,
      rewardCode: rewardCode,
      rewardName: rewardName,
      participationStatusCode: pCode,
      participationStatusName: pName,
      participationJustification: pJust,
      inPortfolio: json['inPortfolio'] == true || json['portfolioInfo'] != null,
    );
  }

  Map<String, dynamic> toJson() => {
        'resultId': resultId,
        'contestId': contestId,
        'participantId': participantId,
        'startedAt': startedAt,
        'finishedAt': finishedAt,
        if (success != null) 'success': success,
        if (rank != null) 'rank': rank,
        'finalResult': finalResult,
        'detailsUrl': detailsUrl,
        if (score != null) 'score': score!.toJson(),
        'rewardCode': rewardCode,
        'rewardName': rewardName,
        'participationStatusCode': participationStatusCode,
        'participationStatusName': participationStatusName,
        'participationJustification': participationJustification,
        'inPortfolio': inPortfolio,
        'tasks': tasks.map((t) => t.toJson()).toList(),
      };
}

class OlympiadParticipantInfo {
  final String id;
  final String registeredAt;
  final String passingState;
  final String participationStatusCode;
  final String participationStatusName;
  final bool covered;
  final String orgName;
  final String resultsPublicationInfoCode;
  final String checkResultsLink;

  const OlympiadParticipantInfo({
    this.id = '',
    this.registeredAt = '',
    this.passingState = '',
    this.participationStatusCode = '',
    this.participationStatusName = '',
    this.covered = false,
    this.orgName = '',
    this.resultsPublicationInfoCode = '',
    this.checkResultsLink = '',
  });

  bool get didParticipate {
    final s = passingState.trim().toUpperCase();
    return s == 'FINISHED_TEST' ||
        s == 'FINISHED' ||
        s == 'STARTED' ||
        s == 'IN_PROGRESS' ||
        s == 'REGISTERED' ||
        registeredAt.isNotEmpty;
  }

  String get passingStateLabel {
    switch (passingState.trim().toUpperCase()) {
      case 'FINISHED_TEST':
      case 'FINISHED':
        return 'Работа сдана';
      case 'STARTED':
      case 'IN_PROGRESS':
        return 'Выполняется';
      case 'REGISTERED':
        return 'Вы зарегистрированы';
      case 'UNREGISTERED':
        return resultsPublicationInfoCode.toUpperCase() ==
                'CONTEST_FINISHED_RESULTS_NOT_EXIST'
            ? 'Вы не участвовали'
            : 'Регистрация не пройдена';
      default:
        if (resultsPublicationInfoCode.toUpperCase() ==
            'CONTEST_FINISHED_RESULTS_NOT_EXIST') {
          return 'Результаты отсутствуют';
        }
        return '';
    }
  }

  factory OlympiadParticipantInfo.fromJson(Map<String, dynamic> json) {
    var pCode = '';
    var pName = '';
    final rawStatus = json['participationStatus'];
    if (rawStatus is Map) {
      pCode = OlympiadParsing.cleanStr(rawStatus['code'] ?? rawStatus['id']);
      pName = OlympiadParsing.cleanStr(rawStatus['name']);
    } else if (rawStatus != null) {
      pCode = OlympiadParsing.cleanStr(rawStatus);
    }
    final personal = json['personalInfo'] is Map
        ? Map<String, dynamic>.from(json['personalInfo'] as Map)
        : null;
    final org = OlympiadParsing.cleanStr(
      json['orgName'] ?? personal?['orgName'],
    );
    final checkLink = OlympiadParsing.sanitizeHttpUrl(
      OlympiadParsing.cleanStr(json['checkResultsLink']),
      allowBareDomain: true,
    );
    return OlympiadParticipantInfo(
      id: OlympiadParsing.cleanStr(json['id']),
      registeredAt: OlympiadParsing.cleanStr(json['registeredAt']),
      passingState: OlympiadParsing.cleanStr(json['passingState']),
      participationStatusCode: pCode.isNotEmpty
          ? pCode
          : OlympiadParsing.cleanStr(json['participationStatusCode']),
      participationStatusName: pName.isNotEmpty
          ? pName
          : OlympiadParsing.cleanStr(json['participationStatusName']),
      covered: json['covered'] == true,
      orgName: org,
      resultsPublicationInfoCode:
          OlympiadParsing.cleanStr(json['resultsPublicationInfoCode']),
      checkResultsLink: checkLink,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'registeredAt': registeredAt,
        'passingState': passingState,
        'participationStatusCode': participationStatusCode,
        'participationStatusName': participationStatusName,
        'covered': covered,
        'orgName': orgName,
        'resultsPublicationInfoCode': resultsPublicationInfoCode,
        'checkResultsLink': checkResultsLink,
      };
}

class OlympiadAppealConfig {
  final String applicationDeadline;
  final String conclusionDeadline;
  final String applicationDeadlineDate;
  final bool hasSubmittedAppeal;
  final String appealStatus;
  final String statement, conclusion;

  const OlympiadAppealConfig({
    this.applicationDeadline = '',
    this.conclusionDeadline = '',
    this.applicationDeadlineDate = '',
    this.hasSubmittedAppeal = false,
    this.appealStatus = '',
    this.statement = '',
    this.conclusion = '',
  });

  String get effectiveDeadline => applicationDeadlineDate.isNotEmpty
      ? applicationDeadlineDate
      : applicationDeadline;

  bool get hasAnyInfo =>
      effectiveDeadline.isNotEmpty ||
      conclusionDeadline.isNotEmpty ||
      statement.isNotEmpty ||
      conclusion.isNotEmpty ||
      hasSubmittedAppeal ||
      appealStatus.isNotEmpty;

  bool isAppealWindowOpen({DateTime? now}) {
    final dt = OlympiadParsing.tryParseTimestamp(effectiveDeadline);
    if (dt == null) return false;
    return (now ?? DateTime.now()).toLocal().isBefore(dt);
  }

  factory OlympiadAppealConfig.fromJson(
    Map<String, dynamic> json, {
    Map<String, dynamic>? appealResponse,
  }) {
    var submitted = json['hasSubmittedAppeal'] == true;
    var status = OlympiadParsing.cleanStr(json['appealStatus']);
    if (appealResponse != null) {
      final rawSt = OlympiadParsing.cleanStr(
        appealResponse['appealSummaryStatus'] ??
            appealResponse['status'] ??
            appealResponse['statusName'] ??
            appealResponse['state'] ??
            appealResponse['appealStatus'],
      );
      if (appealResponse['hasAppeal'] == true ||
          OlympiadParsing.cleanStr(appealResponse['id']).isNotEmpty ||
          OlympiadParsing.cleanStr(appealResponse['appealId']).isNotEmpty) {
        submitted = true;
      }
      if (rawSt.isNotEmpty) status = rawSt;
    }

    final appeals = appealResponse?['appeals'];
    final messages = appeals is List ? appeals.whereType<Map>() : const <Map>[];
    String field(String key) => messages
        .map((a) => OlympiadParsing.cleanStr(a[key]))
        .where((s) => s.isNotEmpty)
        .join('\n');
    return OlympiadAppealConfig(
      statement: OlympiadParsing.cleanStr(
          appealResponse?['text'] ?? json['statement'] ?? field('text')),
      conclusion: OlympiadParsing.cleanStr(appealResponse?['conclusion'] ??
          json['conclusion'] ??
          field('conclusion')),
      applicationDeadline: OlympiadParsing.cleanStr(
        json['appealApplicationDeadline'] ?? json['applicationDeadline'],
      ),
      conclusionDeadline: OlympiadParsing.cleanStr(
        json['appealConclusionDeadline'] ?? json['conclusionDeadline'],
      ),
      applicationDeadlineDate: OlympiadParsing.cleanStr(
        json['appealApplicationDeadlineDate'] ??
            json['applicationDeadlineDate'],
      ),
      hasSubmittedAppeal: submitted,
      appealStatus: status,
    );
  }

  Map<String, dynamic> toJson() => {
        'applicationDeadline': applicationDeadline,
        'conclusionDeadline': conclusionDeadline,
        'applicationDeadlineDate': applicationDeadlineDate,
        'hasSubmittedAppeal': hasSubmittedAppeal,
        'appealStatus': appealStatus,
        'statement': statement,
        'conclusion': conclusion,
      };
}

class OlympiadContestDetail {
  final String contestId;
  final String contestName;
  final String statusCode;
  final String startAt;
  final String finishAt;
  final List<String> parallelIds;
  final bool teamContest;
  final String address;
  final List<String> subjectIds;
  final String stageCode;
  final String levelCode;
  final bool resultUnavailable;
  final List<OlympiadContestItem> registrations;
  final String organizer;
  final String registrationFrom;
  final String registrationTo;
  final String duration;
  final String regulation;
  final String recommendation;
  final String entryCode;
  final String launchUrl;
  final String coverage;
  final String groupId;
  final String descriptionRaw;
  final List<String> testContestUrls;
  final Map<String,List<int>> trialGrades;
  final OlympiadAppealConfig? appealConfig;
  final OlympiadParticipantInfo? participant;
  final OlympiadResultModel? result;
  final int loadedAtMs;

  const OlympiadContestDetail({
    required this.contestId,
    required this.contestName,
    this.statusCode = '',
    this.startAt = '',
    this.finishAt = '',
    this.parallelIds = const [],
    this.teamContest = false,
    this.address = '',
    this.subjectIds = const [],
    this.stageCode = '',
    this.levelCode = '',
    this.resultUnavailable = false,
    this.registrations = const [],
    this.organizer = '',
    this.registrationFrom = '',
    this.registrationTo = '',
    this.duration = '',
    this.regulation = '',
    this.recommendation = '',
    this.entryCode = '',
    this.launchUrl = '',
    this.coverage = '',
    this.groupId = '',
    this.descriptionRaw = '',
    this.testContestUrls = const [],
    this.trialGrades=const {},
    this.appealConfig,
    this.participant,
    this.result,
    this.loadedAtMs = 0,
  });

  DraftJsContent get parsedDescription => DraftJsContent.parse(descriptionRaw);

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

  String get aboutWebUrl =>
      OlympiadParsing.isSafePathSegmentId(contestId)
          ? 'https://school.mos.ru/contests/$contestId/about'
          : '';

  String get resultWebUrl =>
      OlympiadParsing.isSafePathSegmentId(contestId)
          ? 'https://school.mos.ru/contests/$contestId/result'
          : '';

  factory OlympiadContestDetail.fromApiJson(
    Map<String, dynamic> json, {
    OlympiadParticipantInfo? participant,
    OlympiadResultModel? result,
    Map<String, dynamic>? appealResponse,
    int? loadedAtMs,
  }) {
    List<String> readIds(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .map(OlympiadParsing.cleanStr)
          .where((s) => s.isNotEmpty)
          .toList();
    }

    final partInfo = json['participationInfo'] is Map
        ? Map<String, dynamic>.from(json['participationInfo'] as Map)
        : const <String, dynamic>{};
    final commonInfo = json['commonInfo'] is Map
        ? Map<String, dynamic>.from(json['commonInfo'] as Map)
        : const <String, dynamic>{};
    final addInfo = json['additionalInfo'] is Map
        ? Map<String, dynamic>.from(json['additionalInfo'] as Map)
        : const <String, dynamic>{};
    final rawAppeal = json['appealConfig'] is Map
        ? Map<String, dynamic>.from(json['appealConfig'] as Map)
        : null;

    final rawTests =
        (addInfo['testContests'] ?? json['testContestUrls']) as List? ??
            const [];
    final testUrls = <String>[];
    final trialGrades=<String,List<int>>{};
    for (final entry in rawTests) {
      final rawUrl = entry is Map
          ? OlympiadParsing.cleanStr(entry['url'] ?? entry['link'])
          : OlympiadParsing.cleanStr(entry);
      final safe =
          OlympiadParsing.sanitizeHttpUrl(rawUrl, allowBareDomain: true);
      if (safe.isNotEmpty && !testUrls.contains(safe)) {
        testUrls.add(safe);
        // Read only metadata of this test entry. Contest-wide parallelIds are not task grades.
        if(entry is Map){
          final grades=PracticeGrade.numbers(entry['grades']??entry['classNumber']??entry['classLevel']);
          trialGrades[safe]=grades.isNotEmpty?grades:PracticeGrade.explicitCaption(OlympiadParsing.cleanStr(entry['title']??entry['name']));
        } else if(json['trialGrades'] is Map) {trialGrades[safe]=PracticeGrade.numbers(json['trialGrades'][safe]);}

      }
    }

    final appeal = (rawAppeal != null || appealResponse != null)
        ? OlympiadAppealConfig.fromJson(
            rawAppeal ?? const {},
            appealResponse: appealResponse,
          )
        : null;

    final cid = OlympiadParsing.cleanStr(json['contestId'] ?? json['id']);
    final cachedParticipant = participant ??
        (json['participant'] is Map
            ? OlympiadParticipantInfo.fromJson(
                Map<String, dynamic>.from(json['participant'] as Map),
              )
            : null);
    final cachedResult = result ??
        (json['result'] is Map
            ? OlympiadResultModel.fromJson(
                Map<String, dynamic>.from(json['result'] as Map),
                fallbackContestId: cid,
              )
            : null);

    return OlympiadContestDetail(
      contestId: cid,
      contestName: OlympiadParsing.cleanStr(json['contestName'] ?? json['name']),
      statusCode: OlympiadParsing.cleanStr(json['statusCode']),
      startAt: OlympiadParsing.cleanStr(partInfo['startAt'] ?? json['startAt']),
      finishAt:
          OlympiadParsing.cleanStr(partInfo['finishAt'] ?? json['finishAt']),
      parallelIds: readIds(partInfo['parallelIds'] ?? json['parallelIds']),
      teamContest:
          partInfo['teamContest'] == true || json['teamContest'] == true,
      address: OlympiadParsing.cleanStr(partInfo['address'] ?? json['address']),
      subjectIds: readIds(commonInfo['subjectIds'] ?? json['subjectIds']),
      stageCode: OlympiadParsing.cleanStr(
          commonInfo['stageCode'] ?? json['stageCode']),
      levelCode: OlympiadParsing.cleanStr(
          commonInfo['levelCode'] ?? json['levelCode']),
      resultUnavailable: json['resultUnavailable'] == true,
      registrations: [
        if (json['registrations'] is List)
          for (final r in (json['registrations'] as List).whereType<Map>())
            OlympiadContestItem.fromJson(Map<String, dynamic>.from(r),
                isMyContest: true)
      ],
      organizer: OlympiadParsing.cleanStr(
          commonInfo['organizerName'] ?? json['organizer']),
      registrationFrom: OlympiadParsing.cleanStr(
          partInfo['registrationStartAt'] ?? json['registrationFrom']),
      registrationTo: OlympiadParsing.cleanStr(
          partInfo['registrationFinishAt'] ?? json['registrationTo']),
      duration: OlympiadParsing.cleanStr(
          partInfo['durationMinutes'] ?? json['duration']),
      regulation: OlympiadParsing.cleanStr(
          addInfo['regulations'] ?? json['regulation']),
      recommendation: OlympiadParsing.cleanStr(json['recommendation']),
      entryCode: OlympiadParsing.cleanStr(
          partInfo['participationCode'] ?? json['entryCode']),
      launchUrl:
          OlympiadParsing.cleanStr(partInfo['launchUrl'] ?? json['launchUrl']),
      coverage:
          OlympiadParsing.cleanStr(json['coverageLabel'] ?? json['coverage']),
      groupId:
          OlympiadParsing.cleanStr(commonInfo['groupId'] ?? json['groupId']),
      descriptionRaw: OlympiadParsing.cleanStr(
        addInfo['contestDescription'] ?? json['descriptionRaw'],
      ),
      testContestUrls: testUrls,
      trialGrades:trialGrades,
      appealConfig: (appeal != null && appeal.hasAnyInfo) ? appeal : null,
      participant: cachedParticipant,
      result: cachedResult,
      loadedAtMs: loadedAtMs ??
          OlympiadParsing.tryInt(json['loadedAtMs']) ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toJson() => {
        'contestId': contestId,
        'contestName': contestName,
        'statusCode': statusCode,
        'startAt': startAt,
        'finishAt': finishAt,
        'parallelIds': parallelIds,
        'teamContest': teamContest,
        'address': address,
        'subjectIds': subjectIds,
        'stageCode': stageCode,
        'levelCode': levelCode,
        'resultUnavailable': resultUnavailable,
        'registrations': registrations.map((r) => r.toJson()).toList(),
        'organizer': organizer,
        'registrationFrom': registrationFrom,
        'registrationTo': registrationTo,
        'duration': duration,
        'regulation': regulation,
        'recommendation': recommendation,
        // Entry codes and short-lived launch links are never written to disk.
        'coverage': coverage,
        'groupId': groupId,
        'descriptionRaw': descriptionRaw,
        'testContestUrls': testContestUrls,
        'trialGrades':trialGrades,
        if (appealConfig != null) 'appealConfig': appealConfig!.toJson(),
        if (participant != null) 'participant': participant!.toJson(),
        if (result != null) 'result': result!.toJson(),
        'loadedAtMs': loadedAtMs,
      };
}

class OlympiadFileRef {
  final String id;
  final String name;
  final String url;

  const OlympiadFileRef({
    required this.id,
    required this.name,
    required this.url,
  });

  factory OlympiadFileRef.fromJson(Map<String, dynamic> json) {
    final rawUrl = OlympiadParsing.cleanStr(
      json['url'] ?? json['link'] ?? json['downloadUrl'] ?? json['fileUrl'],
    );
    return OlympiadFileRef(
      id: OlympiadParsing.cleanStr(json['id'] ?? json['fileId']),
      name: OlympiadParsing.cleanStr(
        json['name'] ?? json['fileName'] ?? json['title'] ?? 'Документ',
      ),
      url: OlympiadParsing.sanitizeHttpUrl(rawUrl),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
      };

  static List<OlympiadFileRef> parseList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => OlympiadFileRef.fromJson(Map<String, dynamic>.from(m)))
        .where((f) => f.url.isNotEmpty)
        .toList();
  }
}

/// Per-tour score entry from `studentportfolioweb` (`events/list -> olympiadResult[]`).
/// `olympiadTypeCode`: `1` = итоговый результат, `2` = теоретический тур, `3` = практический тур.
class OlympiadSubScore {
  final String contestScoreId;
  final int olympiadTypeCode;
  final String nameContest;
  final double? contestScore;
  final double? maxContestScore;

  const OlympiadSubScore({
    this.contestScoreId = '',
    required this.olympiadTypeCode,
    this.nameContest = '',
    this.contestScore,
    this.maxContestScore,
  });

  bool get isTotal => olympiadTypeCode == 1;

  String get tourLabel {
    if (nameContest.isNotEmpty) return nameContest;
    switch (olympiadTypeCode) {
      case 1:
        return 'Итоговый результат';
      case 2:
        return 'Теоретический тур';
      case 3:
        return 'Практический тур';
      default:
        return 'Тур';
    }
  }

  String get shortTourLabel {
    switch (olympiadTypeCode) {
      case 1:
        return 'Итог';
      case 2:
        return 'Теория';
      case 3:
        return 'Практика';
      default:
        return nameContest.isNotEmpty ? nameContest : 'Тур';
    }
  }

  String get scoreLabel =>
      OlympiadParsing.formatScorePair(contestScore, maxContestScore);

  factory OlympiadSubScore.fromJson(Map<String, dynamic> json) {
    return OlympiadSubScore(
      contestScoreId: OlympiadParsing.cleanStr(json['contestScoreId']),
      olympiadTypeCode: OlympiadParsing.tryInt(json['olympiadTypeCode']) ?? 0,
      nameContest: OlympiadParsing.cleanStr(json['nameContest']),
      contestScore: OlympiadParsing.tryDouble(json['contestScore']),
      maxContestScore: OlympiadParsing.tryDouble(json['maxContestScore']),
    );
  }

  Map<String, dynamic> toJson() => {
        'contestScoreId': contestScoreId,
        'olympiadTypeCode': olympiadTypeCode,
        'nameContest': nameContest,
        if (contestScore != null) 'contestScore': contestScore,
        if (maxContestScore != null) 'maxContestScore': maxContestScore,
      };
}

class PortfolioOlympiadEvent {
  final String id;
  final String name;
  final String description;
  final int? sourceId;
  final String sourceName;
  final int? typeCode;
  final String categoryName;
  final String levelEvent;
  final String levelOlympiad;
  final String stageEvent;
  final String format;
  final String organizators;
  final String startDate;
  final String endDate;
  final String participatedFrom;
  final String participatedTo;
  final double? score;
  final double? maxScore;
  final String resultText;
  final String contestId;
  final String resultId;
  final String resultUrl;
  final String parallelLabel;
  final String participationStatus;
  final List<OlympiadSubScore> subScores;
  final List<String> subjects;
  final List<OlympiadFileRef> fileReferences;

  const PortfolioOlympiadEvent({
    required this.id,
    required this.name,
    this.description = '',
    this.sourceId,
    this.sourceName = '',
    this.typeCode,
    this.categoryName = '',
    this.levelEvent = '',
    this.levelOlympiad = '',
    this.stageEvent = '',
    this.format = '',
    this.organizators = '',
    this.startDate = '',
    this.endDate = '',
    this.participatedFrom = '',
    this.participatedTo = '',
    this.score,
    this.maxScore,
    this.resultText = '',
    this.contestId = '',
    this.resultId = '',
    this.resultUrl = '',
    this.parallelLabel = '',
    this.participationStatus = '',
    this.subScores = const [],
    this.subjects = const [],
    this.fileReferences = const [],
  });

  String get effectiveDateRaw {
    if (participatedFrom.isNotEmpty) return participatedFrom;
    if (startDate.isNotEmpty) return startDate;
    if (participatedTo.isNotEmpty) return participatedTo;
    return endDate;
  }

  String get effectiveDateIso =>
      MeshDateUtils.normalizeIsoDate(effectiveDateRaw);

  String get academicYear =>
      MeshDateUtils.academicYearForIso(effectiveDateRaw);

  String get primarySubject {
    if (subjects.isNotEmpty) return subjects.first;
    return OlympiadParsing.inferSubjectFromTitle(name);
  }

  double? get effectiveScore {
    if (score != null) return score;
    for (final sub in subScores) {
      if (sub.isTotal && sub.contestScore != null) return sub.contestScore;
    }
    if (subScores.length == 1) return subScores.first.contestScore;
    return null;
  }

  double? get effectiveMaxScore {
    if (maxScore != null && maxScore! > 0) return maxScore;
    for (final sub in subScores) {
      if (sub.isTotal &&
          sub.maxContestScore != null &&
          sub.maxContestScore! > 0) {
        return sub.maxContestScore;
      }
    }
    if (subScores.length == 1) return subScores.first.maxContestScore;
    return null;
  }

  String get scoreLabel {
    final pair =
        OlympiadParsing.formatScorePair(effectiveScore, effectiveMaxScore);
    if (pair.isNotEmpty) return pair;
    return resultText;
  }

  /// Non-total sub-tour scores (e.g. theoretical + practical rounds).
  List<OlympiadSubScore> get tourBreakdown => subScores
      .where((s) => !s.isTotal && s.contestScore != null)
      .toList();

  static String _readCodedValue(dynamic raw) {
    if (raw is Map) {
      return OlympiadParsing.cleanStr(
        raw['value'] ?? raw['name'] ?? raw['title'] ?? raw['fullName'],
      );
    }
    return OlympiadParsing.cleanStr(raw);
  }

  factory PortfolioOlympiadEvent.fromJson(Map<String, dynamic> json) {
    final sourceMap = json['source'] is Map
        ? Map<String, dynamic>.from(json['source'] as Map)
        : null;
    final rawResult = json['result'];
    final numScore =
        OlympiadParsing.tryDouble(json['score']) ?? OlympiadParsing.tryDouble(rawResult);
    final resText = numScore == null ? _readCodedValue(rawResult) : '';

    final subs = <String>[];
    void collectSubjects(dynamic raw) {
      if (raw is! List) return;
      for (final item in raw) {
        final v = _readCodedValue(item);
        if (v.isNotEmpty && !subs.contains(v)) subs.add(v);
      }
    }

    collectSubjects(json['subjects']);
    collectSubjects(json['disciplines']);

    final rawSubScores =
        (json['olympiadResult'] ?? json['subScores']) as List? ?? const [];
    final subScores = rawSubScores
        .whereType<Map>()
        .map((m) => OlympiadSubScore.fromJson(Map<String, dynamic>.from(m)))
        .toList();

    final rawParallel = _readCodedValue(
      json['parallelLabel'] ?? json['parallelsCode'] ?? json['parallelId'],
    );
    final numPar = int.tryParse(rawParallel);
    final parLabel = (numPar != null && numPar >= 1 && numPar <= 11)
        ? '$numPar класс'
        : rawParallel;

    return PortfolioOlympiadEvent(
      id: OlympiadParsing.cleanStr(json['id']),
      name: OlympiadParsing.cleanStr(json['name'] ?? json['title']),
      description: OlympiadParsing.cleanStr(json['description']),
      sourceId: OlympiadParsing.tryInt(json['sourceId'] ?? sourceMap?['id']),
      sourceName: _readCodedValue(json['sourceName'] ?? sourceMap),
      typeCode: OlympiadParsing.tryInt(json['typeCode']),
      categoryName: _readCodedValue(json['categoryName'] ?? json['category']),
      levelEvent: _readCodedValue(json['levelEvent']),
      levelOlympiad: _readCodedValue(json['levelOlympiad']),
      stageEvent: _readCodedValue(json['stageEvent']),
      format: _readCodedValue(json['format']),
      organizators: _readCodedValue(json['organizators']),
      startDate: OlympiadParsing.cleanStr(json['startDate']),
      endDate: OlympiadParsing.cleanStr(json['endDate']),
      participatedFrom: OlympiadParsing.cleanStr(json['participatedFrom']),
      participatedTo: OlympiadParsing.cleanStr(json['participatedTo']),
      score: numScore,
      maxScore: OlympiadParsing.tryDouble(json['maxScore']),
      resultText: resText,
      contestId: OlympiadParsing.cleanStr(json['contestId']),
      resultId: OlympiadParsing.cleanStr(json['resultId']),
      resultUrl: OlympiadParsing.sanitizeHttpUrl(
        OlympiadParsing.cleanStr(json['resultUrl']),
        allowBareDomain: true,
      ),
      parallelLabel: parLabel,
      participationStatus: _readCodedValue(json['participationStatus']),
      subScores: subScores,
      subjects: subs,
      fileReferences: OlympiadFileRef.parseList(json['fileReferences']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        if (sourceId != null) 'sourceId': sourceId,
        'sourceName': sourceName,
        if (typeCode != null) 'typeCode': typeCode,
        'categoryName': categoryName,
        'levelEvent': levelEvent,
        'levelOlympiad': levelOlympiad,
        'stageEvent': stageEvent,
        'format': format,
        'organizators': organizators,
        'startDate': startDate,
        'endDate': endDate,
        'participatedFrom': participatedFrom,
        'participatedTo': participatedTo,
        if (score != null) 'score': score,
        if (maxScore != null) 'maxScore': maxScore,
        'resultText': resultText,
        'contestId': contestId,
        'resultId': resultId,
        'resultUrl': resultUrl,
        'parallelLabel': parallelLabel,
        'participationStatus': participationStatus,
        'subScores': subScores.map((e) => e.toJson()).toList(),
        'subjects': subjects,
        'fileReferences': fileReferences.map((e) => e.toJson()).toList(),
      };

  bool get isOlympiadRelevant {
    if (typeCode == 8) return true;
    if (sourceId == 18) return true;
    if (contestId.isNotEmpty || subScores.isNotEmpty) return true;
    if (levelOlympiad.isNotEmpty) return true;
    final blob =
        '${name.toLowerCase()} ${sourceName.toLowerCase()} ${categoryName.toLowerCase()}'
            .replaceAll('ё', 'е');
    return blob.contains('олимпиад') ||
        blob.contains('всош') ||
        blob.contains('мош') ||
        blob.contains('турнир') ||
        blob.contains('интеллектуальн') ||
        blob.contains('конкурс');
  }

  static List<PortfolioOlympiadEvent> parsePortfolioResponse(dynamic decoded) {
    final list = decoded is Map && decoded['data'] is List
        ? decoded['data'] as List
        : (decoded is List ? decoded : const []);
    final out = <PortfolioOlympiadEvent>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      if (map['isDelete'] == true) continue;
      final ev = PortfolioOlympiadEvent.fromJson(map);
      if (ev.id.isNotEmpty && ev.name.isNotEmpty && ev.isOlympiadRelevant) {
        out.add(ev);
      }
    }
    out.sort((a, b) => b.effectiveDateIso.compareTo(a.effectiveDateIso));
    return out;
  }
}

enum RewardRankKind {
  winner,
  awardee,
  commendation,
  participant,
  other,
}

class PortfolioOlympiadReward {
  final String id;
  final String name;
  final String date;
  final String statusReward;
  final String rewardTypeName;
  final String rewardNumber;
  final String description;
  final String levelReward;
  final String subjectName;
  final int? sourceId;
  final String sourceName;
  final String entityType;
  final List<String> entityIds;
  final List<OlympiadFileRef> fileReferences;

  const PortfolioOlympiadReward({
    required this.id,
    required this.name,
    this.date = '',
    this.statusReward = '',
    this.rewardTypeName = '',
    this.rewardNumber = '',
    this.description = '',
    this.levelReward = '',
    this.subjectName = '',
    this.sourceId,
    this.sourceName = '',
    this.entityType = '',
    this.entityIds = const [],
    this.fileReferences = const [],
  });

  String get dateIso => MeshDateUtils.normalizeIsoDate(date);
  String get academicYear => MeshDateUtils.academicYearForIso(date);

  RewardRankKind get rankKind {
    final blob = '$name $statusReward $rewardTypeName'
        .toLowerCase()
        .replaceAll('ё', 'е');
    if (blob.contains('победител') || blob.contains('winner')) {
      return RewardRankKind.winner;
    }
    if (blob.contains('призер') ||
        blob.contains('лауреат') ||
        blob.contains('дипломант') ||
        blob.contains('i степен') ||
        blob.contains('ii степен') ||
        blob.contains('iii степен') ||
        blob.contains('1 степен') ||
        blob.contains('2 степен') ||
        blob.contains('3 степен') ||
        blob.contains('awardee')) {
      return RewardRankKind.awardee;
    }
    if (blob.contains('похвальн') || blob.contains('грамот')) {
      return RewardRankKind.commendation;
    }
    if (blob.contains('участник') || blob.contains('participant')) {
      return RewardRankKind.participant;
    }
    return RewardRankKind.other;
  }

  /// True for diplomas (Победитель / Призёр / Похвальная грамота);
  /// false for generic mass participant certificates.
  bool get isHighAward {
    final k = rankKind;
    return k == RewardRankKind.winner ||
        k == RewardRankKind.awardee ||
        k == RewardRankKind.commendation;
  }

  String get badgeLabel {
    switch (rankKind) {
      case RewardRankKind.winner:
        return 'Победитель';
      case RewardRankKind.awardee:
        return 'Призёр';
      case RewardRankKind.commendation:
        return 'Похвальная грамота';
      case RewardRankKind.participant:
        return 'Участник';
      case RewardRankKind.other:
        return name.isNotEmpty ? name : rewardTypeName;
    }
  }

  bool linksToEvent(String eventId) =>
      eventId.isNotEmpty && entityIds.contains(eventId);

  factory PortfolioOlympiadReward.fromJson(Map<String, dynamic> json) {
    final sourceMap = json['source'] is Map
        ? Map<String, dynamic>.from(json['source'] as Map)
        : null;
    final ids = <String>[];
    final single = OlympiadParsing.cleanStr(json['entityId']);
    if (single.isNotEmpty) ids.add(single);
    final many = json['entityIds'];
    if (many is List) {
      for (final raw in many) {
        final s = OlympiadParsing.cleanStr(raw);
        if (s.isNotEmpty && !ids.contains(s)) ids.add(s);
      }
    }

    return PortfolioOlympiadReward(
      id: OlympiadParsing.cleanStr(json['id']),
      name: OlympiadParsing.cleanStr(json['name'] ?? json['title']),
      date: OlympiadParsing.cleanStr(json['date'] ?? json['createdAt']),
      statusReward: PortfolioOlympiadEvent._readCodedValue(json['statusReward']),
      rewardTypeName: PortfolioOlympiadEvent._readCodedValue(
        json['rewardTypeName'] ?? json['rewardType'],
      ),
      rewardNumber: OlympiadParsing.cleanStr(json['rewardNumber']),
      description: OlympiadParsing.cleanStr(json['description']),
      levelReward: PortfolioOlympiadEvent._readCodedValue(json['levelReward']),
      subjectName: PortfolioOlympiadEvent._readCodedValue(
        json['subjectName'] ?? json['subject'] ?? json['subjectCode'],
      ),
      sourceId: OlympiadParsing.tryInt(json['sourceId'] ?? sourceMap?['id']),
      sourceName: PortfolioOlympiadEvent._readCodedValue(
        json['sourceName'] ?? sourceMap,
      ),
      entityType: OlympiadParsing.cleanStr(json['entityType']),
      entityIds: ids,
      fileReferences: OlympiadFileRef.parseList(json['fileReferences']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'date': date,
        'statusReward': statusReward,
        'rewardTypeName': rewardTypeName,
        'rewardNumber': rewardNumber,
        'description': description,
        'levelReward': levelReward,
        'subjectName': subjectName,
        if (sourceId != null) 'sourceId': sourceId,
        'sourceName': sourceName,
        'entityType': entityType,
        'entityIds': entityIds,
        'fileReferences': fileReferences.map((e) => e.toJson()).toList(),
      };

  static List<PortfolioOlympiadReward> parsePortfolioResponse(dynamic decoded) {
    final list = decoded is Map && decoded['data'] is List
        ? decoded['data'] as List
        : (decoded is List ? decoded : const []);
    final out = <PortfolioOlympiadReward>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      if (map['isDelete'] == true) continue;
      final r = PortfolioOlympiadReward.fromJson(map);
      if (r.id.isNotEmpty && (r.name.isNotEmpty || r.rewardTypeName.isNotEmpty)) {
        out.add(r);
      }
    }
    out.sort((a, b) => b.dateIso.compareTo(a.dateIso));
    return out;
  }
}

/// Joined reward + its parent portfolio olympiad (via `entityId`/`entityIds[] -> event.id`).
class LinkedOlympiadReward {
  final PortfolioOlympiadReward reward;
  final PortfolioOlympiadEvent? event;

  const LinkedOlympiadReward({
    required this.reward,
    this.event,
  });

  String get olympiadTitle {
    if (event != null && event!.name.isNotEmpty) return event!.name;
    if (reward.description.isNotEmpty) return reward.description;
    if (reward.sourceName.isNotEmpty) return reward.sourceName;
    return reward.rewardTypeName.isNotEmpty
        ? reward.rewardTypeName
        : reward.name;
  }

  String get subject {
    if (event != null && event!.primarySubject.isNotEmpty) {
      return event!.primarySubject;
    }
    if (reward.subjectName.isNotEmpty &&
        int.tryParse(reward.subjectName) == null) {
      return reward.subjectName;
    }
    return OlympiadParsing.inferSubjectFromTitle(olympiadTitle);
  }

  String get stageLabel => event?.stageEvent ?? '';
  String get dateIso =>
      reward.dateIso.isNotEmpty ? reward.dateIso : (event?.effectiveDateIso ?? '');
  String get academicYear => reward.academicYear.isNotEmpty
      ? reward.academicYear
      : (event?.academicYear ?? '');
  String get scoreLabel => event?.scoreLabel ?? '';
  String get contestId => event?.contestId ?? '';
}

/// Merged student participation/result row combining `constuweb` + `studentportfolioweb`.
class UnifiedOlympiadResult {
  final String key;
  final String title;
  final String subject;
  final String stage;
  final String level;
  final String parallelLabel;
  final String dateIso;
  final String academicYear;
  final String scoreLabel;
  final double? score;
  final double? maxScore;
  final String statusCode;
  final String statusLabel;
  final bool isPendingReview;
  final String rewardBadge;
  final RewardRankKind? rewardKind;
  final String contestId;
  final OlympiadContestItem? contest;
  final OlympiadResultModel? meshResult;
  final PortfolioOlympiadEvent? portfolioEvent;
  final PortfolioOlympiadReward? linkedReward;

  const UnifiedOlympiadResult({
    required this.key,
    required this.title,
    this.subject = '',
    this.stage = '',
    this.level = '',
    this.parallelLabel = '',
    this.dateIso = '',
    this.academicYear = '',
    this.scoreLabel = '',
    this.score,
    this.maxScore,
    this.statusCode = '',
    this.statusLabel = '',
    this.isPendingReview = false,
    this.rewardBadge = '',
    this.rewardKind,
    this.contestId = '',
    this.contest,
    this.meshResult,
    this.portfolioEvent,
    this.linkedReward,
  });

  List<OlympiadSubScore> get tourBreakdown =>
      portfolioEvent?.tourBreakdown ?? const [];

  bool get isHighAward =>
      rewardKind == RewardRankKind.winner ||
      rewardKind == RewardRankKind.awardee ||
      rewardKind == RewardRankKind.commendation;

  double? get scorePercent {
    if (meshResult?.score?.scorePercent != null) {
      return meshResult!.score!.scorePercent;
    }
    if (score != null && maxScore != null && maxScore! > 0) {
      return (score! / maxScore!).clamp(0.0, 1.0);
    }
    return null;
  }
}

class OlympiadsSnapshot {
  final List<OlympiadContestItem> myContests;
  final List<OlympiadContestItem> catalogContests;
  final List<OlympiadContestItem> calendarOlympiads;
  final List<PortfolioOlympiadEvent> portfolioEvents;
  final List<PortfolioOlympiadReward> portfolioRewards;
  final List<OlympiadRegulatoryDoc> regulatoryDocs;
  final OlympiadDictionaries dictionaries;
  final Map<String, OlympiadContestDetail> cachedDetails;
  final int catalogTotal;
  final int syncedAtMs;
  final bool contestsAvailable;
  final bool portfolioAvailable;

  const OlympiadsSnapshot({
    this.myContests = const [],
    this.catalogContests = const [],
    this.calendarOlympiads = const [],
    this.portfolioEvents = const [],
    this.portfolioRewards = const [],
    this.regulatoryDocs = const [],
    this.dictionaries = const OlympiadDictionaries(),
    this.cachedDetails = const {},
    this.catalogTotal = 0,
    this.syncedAtMs = 0,
    this.contestsAvailable = false,
    this.portfolioAvailable = false,
  });

  DateTime? get syncedAt =>
      syncedAtMs > 0 ? DateTime.fromMillisecondsSinceEpoch(syncedAtMs) : null;

  bool get hasAnyData =>
      myContests.isNotEmpty ||
      catalogContests.isNotEmpty ||
      calendarOlympiads.isNotEmpty ||
      portfolioEvents.isNotEmpty ||
      portfolioRewards.isNotEmpty;

  List<OlympiadRegulatoryDoc> get effectiveDocs =>
      regulatoryDocs.isNotEmpty ? regulatoryDocs : OlympiadRegulatoryDoc.defaults;

  /// All known MESH contests deduplicated by `contestId` (preserving `isMyContest`).
  List<OlympiadContestItem> get allMeshContests {
    final map = <String, OlympiadContestItem>{};
    final myIds = <String>{
      for (final c in myContests) c.contestId,
      for (final e in portfolioEvents)
        if (e.contestId.isNotEmpty) e.contestId,
      for (final d in cachedDetails.values)
        if (d.result != null || (d.participant?.didParticipate ?? false))
          d.contestId,
    };

    for (final c in [...myContests, ...catalogContests]) {
      final existing = map[c.contestId];
      final mine = c.isMyContest || myIds.contains(c.contestId);
      if (existing == null) {
        map[c.contestId] = mine ? c.copyWith(isMyContest: true) : c;
      } else if (mine && !existing.isMyContest) {
        map[c.contestId] = existing.copyWith(isMyContest: true);
      }
    }
    return map.values.toList();
  }

  List<OlympiadContestItem> ongoingContests({DateTime? now}) {
    final current = now ?? DateTime.now();
    final seenIds = <String>{};
    final seenNames = <String>{};
    final out = <OlympiadContestItem>[];

    for (final c in [...allMeshContests, ...calendarOlympiads]) {
      if (c.liveState(now: current) != OlympiadLiveState.ongoing) continue;
      if (!seenIds.add(c.contestId)) continue;
      final normName = c.contestName.trim().toLowerCase();
      if (c.source == 'calendar' && seenNames.contains(normName)) continue;
      seenNames.add(normName);
      out.add(c);
    }

    out.sort((a, b) {
      // Student's own contests first, then soonest closing date.
      if (a.isMyContest != b.isMyContest) return a.isMyContest ? -1 : 1;
      final fa = a.finishAt.isNotEmpty ? a.finishAt : '9999';
      final fb = b.finishAt.isNotEmpty ? b.finishAt : '9999';
      return fa.compareTo(fb);
    });
    return out;
  }

  List<OlympiadContestItem> upcomingContests({DateTime? now}) {
    final current = now ?? DateTime.now();
    final studentPar = dictionaries.studentParallelId;
    final seenIds = <String>{};
    final seenNames = <String>{};
    final out = <OlympiadContestItem>[];

    for (final c in [...myContests, ...calendarOlympiads, ...allMeshContests]) {
      if (c.liveState(now: current) != OlympiadLiveState.upcoming) continue;
      if (!seenIds.add(c.contestId)) continue;
      final normName = c.contestName.trim().toLowerCase();
      if (c.source == 'calendar' && seenNames.contains(normName)) continue;
      // Filter general catalog to student's parallel when known.
      if (!c.isMyContest &&
          c.source == 'constuweb' &&
          studentPar.isNotEmpty &&
          c.parallelIds.isNotEmpty &&
          !c.parallelIds.contains(studentPar)) {
        continue;
      }
      seenNames.add(normName);
      out.add(c);
    }

    out.sort((a, b) {
      final sa = a.startAt.isNotEmpty ? a.startAt : '9999';
      final sb = b.startAt.isNotEmpty ? b.startAt : '9999';
      return sa.compareTo(sb);
    });
    return out;
  }

  /// Joins `studentportfolioweb` rewards with olympiad events via `entityId`/`entityIds[]`.
  List<LinkedOlympiadReward> get linkedRewards {
    final eventById = <String, PortfolioOlympiadEvent>{
      for (final e in portfolioEvents) e.id: e,
    };
    final out = <LinkedOlympiadReward>[];
    for (final r in portfolioRewards) {
      PortfolioOlympiadEvent? matched;
      for (final eid in r.entityIds) {
        final ev = eventById[eid];
        if (ev != null) {
          matched = ev;
          break;
        }
      }
      // Keep rewards bound to an olympiad event, from МЭШ Олимпиады (18), or explicitly mentioning olympiad.
      final blob =
          '${r.name} ${r.sourceName} ${r.description} ${r.rewardTypeName}'
              .toLowerCase()
              .replaceAll('ё', 'е');
      final isOlympiadReward = matched != null ||
          r.sourceId == 18 ||
          blob.contains('олимпиад') ||
          blob.contains('всош') ||
          blob.contains('мош');
      if (!isOlympiadReward) continue;
      out.add(LinkedOlympiadReward(reward: r, event: matched));
    }

    out.sort((a, b) => b.dateIso.compareTo(a.dateIso));
    return out;
  }

  int get diplomaCount =>
      linkedRewards.where((r) => r.reward.isHighAward).length;

  /// Builds unified, deduplicated student olympiad results list across
  /// `constuweb` (live review status + task breakdown) and `studentportfolioweb` (all years + multi-tour scores).
  List<UnifiedOlympiadResult> buildUnifiedResults({DateTime? now}) {
    final current = now ?? DateTime.now();
    final contestById = <String, OlympiadContestItem>{
      for (final c in allMeshContests) c.contestId: c,
    };

    // Best reward per event id (prefer winner > awardee > commendation > participant).
    int rankPriority(RewardRankKind k) {
      switch (k) {
        case RewardRankKind.winner:
          return 4;
        case RewardRankKind.awardee:
          return 3;
        case RewardRankKind.commendation:
          return 2;
        case RewardRankKind.participant:
          return 1;
        case RewardRankKind.other:
          return 0;
      }
    }

    final rewardByEventId = <String, PortfolioOlympiadReward>{};
    for (final r in portfolioRewards) {
      for (final eid in r.entityIds) {
        final prev = rewardByEventId[eid];
        if (prev == null ||
            rankPriority(r.rankKind) > rankPriority(prev.rankKind)) {
          rewardByEventId[eid] = r;
        }
      }
    }

    final usedContestIds = <String>{};
    final results = <UnifiedOlympiadResult>[];

    // 1. Portfolio events (enriched with `constuweb` contest & resultModel when `contestId` matches).
    for (final ev in portfolioEvents) {
      final contest = ev.contestId.isNotEmpty ? contestById[ev.contestId] : null;
      final detail =
          ev.contestId.isNotEmpty ? cachedDetails[ev.contestId] : null;
      final meshRes = detail?.result;
      final reward = rewardByEventId[ev.id];
      if (ev.contestId.isNotEmpty) usedContestIds.add(ev.contestId);

      final statusCode = detail?.statusCode.isNotEmpty == true
          ? detail!.statusCode
          : (contest?.statusCode ?? 'PUBLISHED_FINAL_RESULTS');
      final pending = OlympiadParsing.isPendingResultsCode(statusCode);
      final statusLabel = OlympiadParsing.formatStatusLabel(
        statusCode,
        OlympiadLiveState.finished,
      );

      var badge = '';
      RewardRankKind? kind;
      if (meshRes != null && meshRes.rewardLabel(dictionaries).isNotEmpty) {
        badge = meshRes.rewardLabel(dictionaries);
        if (meshRes.isWinner) {
          kind = RewardRankKind.winner;
        } else if (meshRes.isAwardee) {
          kind = RewardRankKind.awardee;
        } else if (meshRes.isCommendation) {
          kind = RewardRankKind.commendation;
        } else {
          kind = RewardRankKind.participant;
        }
      } else if (reward != null) {
        badge = reward.badgeLabel;
        kind = reward.rankKind;
      }

      final scoreVal = meshRes?.score?.mark ?? ev.effectiveScore;
      final maxVal = meshRes?.score?.markScale ?? ev.effectiveMaxScore;
      final scoreStr = meshRes?.score?.scoreLabel.isNotEmpty == true
          ? meshRes!.score!.scoreLabel
          : ev.scoreLabel;

      final subject = ev.primarySubject.isNotEmpty
          ? ev.primarySubject
          : (contest?.primarySubject(dictionaries) ?? '');
      final stage = ev.stageEvent.isNotEmpty
          ? ev.stageEvent
          : (contest?.stageLabel(dictionaries) ?? '');
      final level = ev.levelOlympiad.isNotEmpty
          ? ev.levelOlympiad
          : (detail != null ? dictionaries.levelLabel(detail.levelCode) : '');

      results.add(
        UnifiedOlympiadResult(
          key: 'pf_${ev.id}',
          title: ev.name,
          subject: subject,
          stage: stage,
          level: level,
          parallelLabel: ev.parallelLabel.isNotEmpty
              ? ev.parallelLabel
              : (contest?.parallelsLabel(dictionaries) ?? ''),
          dateIso: ev.effectiveDateIso.isNotEmpty
              ? ev.effectiveDateIso
              : MeshDateUtils.normalizeIsoDate(contest?.startAt ?? ''),
          academicYear: ev.academicYear.isNotEmpty
              ? ev.academicYear
              : (contest?.academicYear ?? ''),
          scoreLabel: scoreStr,
          score: scoreVal,
          maxScore: maxVal,
          statusCode: statusCode,
          statusLabel: statusLabel,
          isPendingReview: pending,
          rewardBadge: badge,
          rewardKind: kind,
          contestId: ev.contestId,
          contest: contest,
          meshResult: meshRes,
          portfolioEvent: ev,
          linkedReward: reward,
        ),
      );
    }

    // 2. MESH contests where student participated or results are under review (not yet in portfolio).
    for (final c in allMeshContests) {
      if (usedContestIds.contains(c.contestId)) continue;
      final detail = cachedDetails[c.contestId];
      final meshRes = detail?.result;
      final didTake = c.isMyContest ||
          meshRes != null ||
          (detail?.participant?.passingState.toUpperCase() == 'FINISHED_TEST');
      if (!didTake) continue;
      final state = c.liveState(now: current);
      if (state == OlympiadLiveState.upcoming) continue;
      if (state == OlympiadLiveState.ongoing && meshRes == null) continue;

      final statusCode = detail?.statusCode.isNotEmpty == true
          ? detail!.statusCode
          : c.statusCode;
      final pending = OlympiadParsing.isPendingResultsCode(statusCode);
      final statusLabel = OlympiadParsing.formatStatusLabel(statusCode, state);

      var badge = '';
      RewardRankKind? kind;
      if (meshRes != null) {
        badge = meshRes.rewardLabel(dictionaries);
        if (meshRes.isWinner) {
          kind = RewardRankKind.winner;
        } else if (meshRes.isAwardee) {
          kind = RewardRankKind.awardee;
        } else if (meshRes.isCommendation) {
          kind = RewardRankKind.commendation;
        } else if (badge.isNotEmpty) {
          kind = RewardRankKind.participant;
        }
      }

      results.add(
        UnifiedOlympiadResult(
          key: 'mc_${c.contestId}',
          title: c.contestName,
          subject: c.primarySubject(dictionaries),
          stage: c.stageLabel(dictionaries),
          level:
              detail != null ? dictionaries.levelLabel(detail.levelCode) : '',
          parallelLabel: c.parallelsLabel(dictionaries),
          dateIso: MeshDateUtils.normalizeIsoDate(
            meshRes?.startedAt.isNotEmpty == true
                ? meshRes!.startedAt
                : c.startAt,
          ),
          academicYear: c.academicYear,
          scoreLabel: meshRes?.score?.scoreLabel ?? '',
          score: meshRes?.score?.mark,
          maxScore: meshRes?.score?.markScale,
          statusCode: statusCode,
          statusLabel: statusLabel,
          isPendingReview: pending,
          rewardBadge: badge,
          rewardKind: kind,
          contestId: c.contestId,
          contest: c,
          meshResult: meshRes,
        ),
      );
    }

    results.sort((a, b) {
      if (a.isPendingReview != b.isPendingReview) {
        return a.isPendingReview ? -1 : 1;
      }
      return b.dateIso.compareTo(a.dateIso);
    });
    return results;
  }

  OlympiadsSnapshot withCachedDetail(OlympiadContestDetail detail) {
    final next = Map<String, OlympiadContestDetail>.from(cachedDetails);
    next[detail.contestId] = detail;
    // Cap cached details to 30 most recent entries to keep offline cache small.
    if (next.length > 30) {
      final sorted = next.entries.toList()
        ..sort((a, b) => b.value.loadedAtMs.compareTo(a.value.loadedAtMs));
      next
        ..clear()
        ..addEntries(sorted.take(30));
    }
    return copyWith(cachedDetails: next);
  }

  OlympiadsSnapshot copyWith({
    List<OlympiadContestItem>? myContests,
    List<OlympiadContestItem>? catalogContests,
    List<OlympiadContestItem>? calendarOlympiads,
    List<PortfolioOlympiadEvent>? portfolioEvents,
    List<PortfolioOlympiadReward>? portfolioRewards,
    List<OlympiadRegulatoryDoc>? regulatoryDocs,
    OlympiadDictionaries? dictionaries,
    Map<String, OlympiadContestDetail>? cachedDetails,
    int? catalogTotal,
    int? syncedAtMs,
    bool? contestsAvailable,
    bool? portfolioAvailable,
  }) {
    return OlympiadsSnapshot(
      myContests: myContests ?? this.myContests,
      catalogContests: catalogContests ?? this.catalogContests,
      calendarOlympiads: calendarOlympiads ?? this.calendarOlympiads,
      portfolioEvents: portfolioEvents ?? this.portfolioEvents,
      portfolioRewards: portfolioRewards ?? this.portfolioRewards,
      regulatoryDocs: regulatoryDocs ?? this.regulatoryDocs,
      dictionaries: dictionaries ?? this.dictionaries,
      cachedDetails: cachedDetails ?? this.cachedDetails,
      catalogTotal: catalogTotal ?? this.catalogTotal,
      syncedAtMs: syncedAtMs ?? this.syncedAtMs,
      contestsAvailable: contestsAvailable ?? this.contestsAvailable,
      portfolioAvailable: portfolioAvailable ?? this.portfolioAvailable,
    );
  }

  Map<String, dynamic> toJson() => {
        'myContests': myContests.map((e) => e.toJson()).toList(),
        'catalogContests': catalogContests.map((e) => e.toJson()).toList(),
        'calendarOlympiads': calendarOlympiads.map((e) => e.toJson()).toList(),
        'portfolioEvents': portfolioEvents.map((e) => e.toJson()).toList(),
        'portfolioRewards': portfolioRewards.map((e) => e.toJson()).toList(),
        'regulatoryDocs': regulatoryDocs.map((e) => e.toJson()).toList(),
        'dictionaries': dictionaries.toJson(),
        'cachedDetails': cachedDetails.map((k, v) => MapEntry(k, v.toJson())),
        'catalogTotal': catalogTotal,
        'syncedAtMs': syncedAtMs,
        'contestsAvailable': contestsAvailable,
        'portfolioAvailable': portfolioAvailable,
      };

  factory OlympiadsSnapshot.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OlympiadsSnapshot();
    List<T> readList<T>(String key, T Function(Map<String, dynamic>) parse) {
      final raw = json[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => parse(Map<String, dynamic>.from(m)))
          .toList();
    }

    final details = <String, OlympiadContestDetail>{};
    if (json['cachedDetails'] is Map) {
      (json['cachedDetails'] as Map).forEach((k, v) {
        if (v is Map) {
          final d =
              OlympiadContestDetail.fromApiJson(Map<String, dynamic>.from(v));
          if (d.contestId.isNotEmpty) details[k.toString()] = d;
        }
      });
    }

    return OlympiadsSnapshot(
      myContests: readList(
        'myContests',
        (m) => OlympiadContestItem.fromJson(m, isMyContest: true),
      ),
      catalogContests: readList('catalogContests', OlympiadContestItem.fromJson),
      calendarOlympiads:
          readList('calendarOlympiads', OlympiadContestItem.fromJson),
      portfolioEvents:
          readList('portfolioEvents', PortfolioOlympiadEvent.fromJson),
      portfolioRewards:
          readList('portfolioRewards', PortfolioOlympiadReward.fromJson),
      regulatoryDocs:
          readList('regulatoryDocs', OlympiadRegulatoryDoc.fromJson),
      dictionaries: json['dictionaries'] is Map
          ? OlympiadDictionaries.fromJson(
              Map<String, dynamic>.from(json['dictionaries'] as Map),
            )
          : const OlympiadDictionaries(),
      cachedDetails: details,
      catalogTotal: OlympiadParsing.tryInt(json['catalogTotal']) ?? 0,
      syncedAtMs: OlympiadParsing.tryInt(json['syncedAtMs']) ?? 0,
      contestsAvailable: json['contestsAvailable'] == true,
      portfolioAvailable: json['portfolioAvailable'] == true,
    );
  }
}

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

part of '../olympiad_models.dart';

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
            .contains(passingState.toUpperCase())) {
      return false;
    }
    final at = now ?? DateTime.now(),
        start = tryParseTimestamp(startAt),
        end = _parseFinishBound(finishAt);
    if (start != null && at.isBefore(start) || end != null && !at.isBefore(end)) {
      return false;
    }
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

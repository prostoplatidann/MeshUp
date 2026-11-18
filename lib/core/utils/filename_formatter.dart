import '../models/app_settings.dart';

class FilenameMeta {
  final String subject;
  final String teacher;

  const FilenameMeta({
    this.subject = '',
    this.teacher = '',
  });
}

/// 1:1 Dart port of МЭШап's `MeshUpFilename` formatter (`shared/filename-format.js`).
class MeshUpFilenameFormatter {
  static final RegExp _badChars = RegExp(r'[\\/:*?"<>|\x00-\x1f\x7f]');
  static final RegExp _extRe = RegExp(r'\.(?=[a-z0-9]*[a-z])[a-z0-9]{1,10}$', caseSensitive: false);
  static final RegExp _spacesRe = RegExp(r'\s+');
  static final RegExp _leadingDotsSpaces = RegExp(r'^[.\s]+');
  static final RegExp _trailingSpaces = RegExp(r'\s+$');

  static String sanitizePart(String? s) {
    return (s ?? '')
        .replaceAll(_badChars, '_')
        .replaceAll(_spacesRe, ' ')
        .trim();
  }

  static String sanitizeFilename(String? name) {
    var n = (name ?? '').trim().replaceAll(_badChars, '_');
    n = n.replaceAll(_leadingDotsSpaces, '').replaceAll(_trailingSpaces, '');
    if (n.length > 190) {
      final dot = n.lastIndexOf('.');
      n = dot > 3 ? '${n.substring(0, 184)}${n.substring(dot)}' : n.substring(0, 190);
    }
    return n.isEmpty ? 'download' : n;
  }

  static ({String stem, String ext}) splitExt(String? name) {
    final s = (name ?? '').trim();
    final match = _extRe.firstMatch(s);
    if (match == null) return (stem: s, ext: '');
    return (
      stem: s.substring(0, match.start),
      ext: match.group(0) ?? '',
    );
  }

  static String formatTeacher(String? fullName, String mode) {
    final clean = sanitizePart(fullName);
    if (clean.isEmpty) return '';
    final parts = clean.split(_spacesRe).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    if (mode == 'full') return parts.join(' ');
    if (mode == 'last') return parts[0];
    if (parts.length >= 3) {
      return '${parts[0]} ${parts[1][0].toUpperCase()}.${parts[2][0].toUpperCase()}.';
    }
    if (parts.length == 2) {
      return '${parts[0]} ${parts[1][0].toUpperCase()}.';
    }
    return parts[0];
  }

  static String formatDateStr(DateTime dateObj, String format) {
    final dd = dateObj.day.toString().padLeft(2, '0');
    final mm = dateObj.month.toString().padLeft(2, '0');
    final yyyy = dateObj.year.toString().padLeft(4, '0');
    if (format == 'iso') return '$yyyy-$mm-$dd';
    if (format == 'short') return '$dd.$mm';
    return '$dd.$mm.$yyyy';
  }

  static String formatDayStr(DateTime dateObj) =>
      dateObj.day.toString().padLeft(2, '0');

  static String formatDownloadName(
    String baseFilename,
    FilenameMeta meta,
    FilenameConfig cfg, {
    DateTime? nowDate,
  }) {
    final cleanBase = sanitizeFilename(baseFilename);
    final (:stem, :ext) = splitExt(cleanBase);
    final now = nowDate ?? DateTime.now();

    final parts = <String>[];
    for (final tok in cfg.tokens) {
      if (cfg.enabled[tok] != true) continue;
      var val = '';
      if (tok == 'filename') {
        val = stem;
      } else if (tok == 'subject') {
        val = sanitizePart(meta.subject);
      } else if (tok == 'teacher') {
        val = formatTeacher(meta.teacher, cfg.teacherFormat);
      } else if (tok == 'date') {
        val = formatDateStr(now, cfg.dateFormat);
      } else if (tok == 'day') {
        val = formatDayStr(now);
      }
      if (val.isNotEmpty) parts.add(val);
    }

    final joined = parts.isNotEmpty ? parts.join(cfg.separator) : (stem.isNotEmpty ? stem : 'download');
    return sanitizeFilename('$joined$ext');
  }
}

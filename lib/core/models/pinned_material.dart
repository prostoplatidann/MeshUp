import 'olympiad_models.dart';

/// A reference file / textbook / handout pinned by the student for a SINGLE
/// specific school subject (e.g. a PDF textbook attached to Algebra on 17.11
/// stays accessible on all future Algebra lessons, never shown in Biology).
class PinnedMaterial {
  final String id;
  final String subjectKey;
  final String subjectName;
  final String title;
  final String originalFileName;
  final String url;
  final String localUri;

  /// Local-only profile/student hash for explicitly pinned reader files.
  final String readerOwnerHash;
  final String mimeType;
  final String sourceDateIso;
  final String teacherName;
  final int pinnedAtMs;

  const PinnedMaterial({
    required this.id,
    required this.subjectKey,
    required this.subjectName,
    required this.title,
    this.originalFileName = '',
    this.url = '',
    this.localUri = '',
    this.readerOwnerHash = '',
    this.mimeType = '',
    this.sourceDateIso = '',
    this.teacherName = '',
    this.pinnedAtMs = 0,
  });

  static const privateCopy = 'meshup:private-pin-v2';
  bool get hasOfflineCopy => localUri == privateCopy;

  String get effectiveFileName {
    final orig = originalFileName.trim();
    final t = title.trim();
    if (t.isEmpty) return orig.isNotEmpty ? orig : 'material.pdf';
    // Preserve file extension when user renames "algebra_10.pdf" -> "Учебник Мордкович"
    final extMatch = RegExp(r'\.[a-zA-Z0-9]{1,6}$').firstMatch(orig);
    if (extMatch != null) {
      final ext = extMatch.group(0)!;
      if (!t.toLowerCase().endsWith(ext.toLowerCase())) {
        return '$t$ext';
      }
    }
    return t;
  }

  String get extensionBadge {
    final target = originalFileName.isNotEmpty ? originalFileName : title;
    final m = RegExp(r'\.([a-zA-Z0-9]{2,5})$').firstMatch(target.trim());
    if (m != null) return m.group(1)!.toUpperCase();
    final lowerMime = mimeType.toLowerCase();
    if (lowerMime.contains('pdf')) return 'PDF';
    if (lowerMime.contains('word')) return 'DOC';
    if (lowerMime.contains('sheet') || lowerMime.contains('excel'))
      return 'XLS';
    if (lowerMime.contains('presentation') ||
        lowerMime.contains('powerpoint')) {
      return 'PPT';
    }
    if (lowerMime.startsWith('image/')) return 'IMG';
    return 'ФАЙЛ';
  }

  /// Normalizes a subject name so all lessons of the same subject share one
  /// isolated pinned-materials shelf while distinct subjects never collide.
  static String normalizeSubjectKey(String rawSubject) {
    var s = rawSubject.trim().toLowerCase().replaceAll('ё', 'е');
    // Remove trailing subgroup suffixes like "(1 гр.)", "(группа 2)", "[подгр. 1]"
    s = s.replaceAll(
      RegExp(
          r'[\(\[]\s*(?:\d+\s*(?:гр|группа|подгр|подгруппа)\.?|(?:гр|группа|подгр|подгруппа)\.?\s*\d+)\s*[\)\]]$'),
      '',
    );
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return s;
  }

  bool belongsToSubject(String rawSubject) {
    final key = normalizeSubjectKey(rawSubject);
    return key.isNotEmpty && key == subjectKey;
  }

  bool matchesAttachment({
    required String subject,
    required String attachmentUrl,
    required String attachmentTitle,
  }) {
    if (!belongsToSubject(subject)) return false;
    final cleanUrl = OlympiadParsing.sanitizeHttpUrl(attachmentUrl);
    if (cleanUrl.isNotEmpty && url.isNotEmpty) {
      return cleanUrl == url;
    }
    final cleanOrig = originalFileName.trim().toLowerCase();
    final cleanTarget = attachmentTitle.trim().toLowerCase();
    return cleanTarget.isNotEmpty &&
        (cleanOrig == cleanTarget || title.trim().toLowerCase() == cleanTarget);
  }

  PinnedMaterial copyWith({
    String? title,
    String? url,
    String? localUri,
    String? readerOwnerHash,
    String? mimeType,
  }) {
    return PinnedMaterial(
      id: id,
      subjectKey: subjectKey,
      subjectName: subjectName,
      title: title ?? this.title,
      originalFileName: originalFileName,
      url: url ?? this.url,
      localUri: localUri ?? this.localUri,
      readerOwnerHash: readerOwnerHash ?? this.readerOwnerHash,
      mimeType: mimeType ?? this.mimeType,
      sourceDateIso: sourceDateIso,
      teacherName: teacherName,
      pinnedAtMs: pinnedAtMs,
    );
  }

  // External/signed attachment locators can carry access parameters. A portable
  // backup keeps plain diary links only; the user can re-pin other originals.
  String get _portableUrl {
    final u = Uri.tryParse(url);
    return u != null &&
            u.scheme == 'https' &&
            u.host == 'school.mos.ru' &&
            u.port == 443 &&
            u.userInfo.isEmpty &&
            !u.hasQuery &&
            !u.hasFragment
        ? url
        : '';
  }

  Map<String, dynamic> toJson({bool includeLocalUri = true}) => {
        'id': id,
        'subjectKey': subjectKey,
        'subjectName': subjectName,
        'title': title,
        'originalFileName': originalFileName,
        'url': includeLocalUri ? url : _portableUrl,
        if (includeLocalUri && localUri.isNotEmpty) 'localUri': localUri,
        if (includeLocalUri &&
            RegExp(r'^[0-9a-f]{64}$').hasMatch(readerOwnerHash))
          'readerOwnerHash': readerOwnerHash,
        'mimeType': mimeType,
        'sourceDateIso': sourceDateIso,
        'teacherName': teacherName,
        'pinnedAtMs': pinnedAtMs,
      };

  factory PinnedMaterial.fromJson(
    Map<String, dynamic> json, {
    bool allowLocalUri = true,
  }) {
    final subjName = (json['subjectName'] ?? '').toString().trim();
    final rawKey = (json['subjectKey'] ?? '').toString().trim();
    final key = normalizeSubjectKey(rawKey.isNotEmpty ? rawKey : subjName);
    final rawTitle = (json['title'] ?? '').toString().trim();
    final rawOrig = (json['originalFileName'] ?? rawTitle).toString().trim();
    final cleanUrl =
        OlympiadParsing.sanitizeHttpUrl((json['url'] ?? '').toString());
    final rawLocal =
        allowLocalUri ? (json['localUri'] ?? '').toString().trim() : '';
    final safeLocal = rawLocal == privateCopy ? privateCopy : '';
    final rawOwner =
        allowLocalUri ? (json['readerOwnerHash'] ?? '').toString() : '';
    final safeOwner =
        RegExp(r'^[0-9a-f]{64}$').hasMatch(rawOwner) ? rawOwner : '';
    final rawDate = (json['sourceDateIso'] ?? '').toString().trim();
    final cleanDate =
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rawDate) ? rawDate : '';
    final rawId = (json['id'] ?? '').toString().trim();

    return PinnedMaterial(
      id: rawId.isNotEmpty
          ? rawId
          : 'pin_${DateTime.now().microsecondsSinceEpoch}',
      subjectKey: key,
      subjectName: subjName.isNotEmpty ? subjName : key,
      title: rawTitle.isNotEmpty
          ? (rawTitle.length > 160 ? rawTitle.substring(0, 160) : rawTitle)
          : (rawOrig.isNotEmpty ? rawOrig : 'Материал'),
      originalFileName:
          rawOrig.length > 180 ? rawOrig.substring(0, 180) : rawOrig,
      url: cleanUrl,
      localUri: safeLocal,
      readerOwnerHash: safeOwner,
      mimeType: (json['mimeType'] ?? '').toString().trim(),
      sourceDateIso: cleanDate,
      teacherName: (json['teacherName'] ?? '').toString().trim(),
      pinnedAtMs: (json['pinnedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

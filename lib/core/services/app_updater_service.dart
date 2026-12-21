import 'dart:convert';

import 'package:http/http.dart' as http;

import 'apk_delta.dart';

enum UpdateCheckStatus {
  /// Public GitHub releases repository is not connected (historic stub).
  notConfigured,
  upToDate,
  updateAvailable,
  error,
}

class GitHubReleaseInfo {
  final String version;
  final String tagName;
  final String releaseNotes;
  final String apkDownloadUrl;
  final int? apkBytes;
  final List<ApkDeltaAsset> deltaAssets;
  final String htmlUrl;
  final String? sha256Checksum;
  final DateTime? publishedAt;
  final bool isPrerelease;

  const GitHubReleaseInfo({
    required this.version,
    required this.tagName,
    this.releaseNotes = '',
    this.apkDownloadUrl = '',
    this.apkBytes,
    this.deltaAssets = const [],
    this.htmlUrl = '',
    this.sha256Checksum,
    this.publishedAt,
    this.isPrerelease = false,
  });

  /// Settings show the checksum separately from the selectable notes.
  String get displayNotes => const LineSplitter()
      .convert(releaseNotes)
      .map((line) => line
          .replaceFirst(RegExp(r'^\s*#{1,6}\s+'), '')
          .replaceFirst(RegExp(r'^\s*[-*+]\s+'), '• ')
          .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!)
          .replaceAllMapped(RegExp(r'(`+|\*\*|__|~~|\*)(.+?)\1'), (m) => m[2]!)
          .trimRight())
      .where((line) => !RegExp(
            r'^\s*(?:Контрольная сумма\s+)?SHA-?256:\s*[a-f0-9]{64}$',
            caseSensitive: false,
          ).hasMatch(line))
      .join('\n')
      .trim();

  /// Ready-to-use parser for `GET https://api.github.com/repos/{owner}/{repo}/releases/latest`.
  factory GitHubReleaseInfo.fromGitHubJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] ?? '').toString().trim();
    final cleanVer = tag.replaceFirst(RegExp(r'^[vV]'), '').trim();
    final body = (json['body'] ?? '').toString().trim();

    String apkUrl = '';
    int? apkBytes;
    String? assetSha;
    final deltaAssets = <ApkDeltaAsset>[];
    final assets = json['assets'];
    if (assets is List) {
      for (final raw in assets) {
        if (raw is! Map) continue;
        final name = (raw['name'] ?? '').toString().toLowerCase();
        final dl = (raw['browser_download_url'] ?? '').toString().trim();
        if (apkUrl.isEmpty &&
            name.endsWith('.apk') &&
            dl.startsWith('https://')) {
          apkUrl = dl;
          final size = raw['size'];
          if (size is int && size > 0) apkBytes = size;
          assetSha = githubSha256
              .firstMatch(raw['digest']?.toString() ?? '')
              ?.group(1);
        }
        final patch = ApkDeltaAsset.fromGitHubAsset(raw);
        if (patch != null) deltaAssets.add(patch);
      }
    }

    final notesSha = RegExp(r'\b([a-fA-F0-9]{64})\b')
        .firstMatch(body)
        ?.group(1)
        ?.toLowerCase();
    final apkSha = assetSha ?? notesSha;

    return GitHubReleaseInfo(
      version: cleanVer.isNotEmpty ? cleanVer : tag,
      tagName: tag,
      releaseNotes: body,
      apkDownloadUrl: apkUrl,
      apkBytes: apkBytes,
      deltaAssets: List.unmodifiable(
          deltaAssets.where((patch) => patch.targetSha == apkSha)),
      htmlUrl: (json['html_url'] ?? '').toString().trim(),
      sha256Checksum: apkSha,
      publishedAt:
          DateTime.tryParse((json['published_at'] ?? '').toString().trim()),
      isPrerelease: json['prerelease'] == true,
    );
  }
}

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final String currentVersion;
  final String message;
  final GitHubReleaseInfo? release;
  final DateTime checkedAt;

  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    required this.message,
    this.release,
    required this.checkedAt,
  });
}

/// Self-update check against the public GitHub repository
/// (`GitHub Releases` -> `MEShUp-android-release.apk` + SHA-256 verification).
///
/// The repository is public and anonymous `api.github.com` access is enough;
/// no token is embedded in the app (nothing to leak). The release body carries
/// the SHA-256 of the APK so in-app integrity can be shown to the user.
class AppUpdaterService {
  AppUpdaterService({http.Client? httpClient, String? repository})
      : _client = httpClient,
        _repository = repository ?? publicGitHubRepo;

  static const String currentVersion = '1.10.0-beta.12';
  static const int currentBuildNumber = 39;

  /// Public releases repository (`owner/repo`). Anonymous API access works
  /// only because the repository is public.
  static const String publicGitHubRepo = 'prostoplatidann/MeshUp';

  final http.Client? _client;
  final String _repository;

  /// Whether the bundled public releases repository is set (static: the app
  /// always ships the default public repository; tests may inject their own
  /// [repository] via the constructor).
  static bool get isRepositoryConfigured => publicGitHubRepo.trim().isNotEmpty;

  static Uri? latestReleaseEndpoint({
    String repository = publicGitHubRepo,
    bool includePrereleases = false,
  }) {
    final slug = repository.trim();
    if (slug.isEmpty || !slug.contains('/')) return null;
    final suffix =
        includePrereleases ? 'releases?per_page=5' : 'releases/latest';
    return Uri.parse('https://api.github.com/repos/$slug/$suffix');
  }

  static ({List<int> core, List<String> pre}) _parseSemver(String value) {
    var raw = value.trim().replaceFirst(RegExp(r'^[vV]'), '');
    raw = raw.split('+').first;
    final dash = raw.indexOf('-');
    final corePart = dash >= 0 ? raw.substring(0, dash) : raw;
    final prePart = dash >= 0 ? raw.substring(dash + 1) : '';
    final core = corePart
        .split('.')
        .map((part) => int.tryParse(part.trim()) ?? 0)
        .toList();
    final pre = prePart.isEmpty
        ? <String>[]
        : prePart
            .split('.')
            .map((part) => part.trim())
            .where((part) => part.isNotEmpty)
            .toList();
    return (core: core, pre: pre);
  }

  /// Compares semantic versions, including prerelease identifiers
  /// (`1.9.0-beta.2` is newer than `1.9.0-beta.1`; stable `1.9.0` is newer
  /// than any `1.9.0-*` prerelease). Build metadata (`+17`) is ignored.
  static int compareVersions(String a, String b) {
    final pa = _parseSemver(a);
    final pb = _parseSemver(b);
    final len =
        pa.core.length > pb.core.length ? pa.core.length : pb.core.length;
    for (var i = 0; i < len; i++) {
      final av = i < pa.core.length ? pa.core[i] : 0;
      final bv = i < pb.core.length ? pb.core[i] : 0;
      if (av < bv) return -1;
      if (av > bv) return 1;
    }

    final aPre = pa.pre;
    final bPre = pb.pre;
    if (aPre.isEmpty && bPre.isEmpty) return 0;
    if (aPre.isEmpty) return 1;
    if (bPre.isEmpty) return -1;
    final preLen = aPre.length > bPre.length ? aPre.length : bPre.length;
    for (var i = 0; i < preLen; i++) {
      if (i >= aPre.length) return -1;
      if (i >= bPre.length) return 1;
      final x = aPre[i];
      final y = bPre[i];
      final xn = int.tryParse(x);
      final yn = int.tryParse(y);
      if (xn != null && yn != null) {
        if (xn < yn) return -1;
        if (xn > yn) return 1;
      } else if (xn != null && yn == null) {
        return -1;
      } else if (xn == null && yn != null) {
        return 1;
      } else {
        final cmp = x.compareTo(y);
        if (cmp != 0) return cmp < 0 ? -1 : 1;
      }
    }
    return 0;
  }

  /// Compares semantic versions like `1.3.0` vs `1.4.1` (ignoring `+build` suffix).
  static bool isNewerVersion(String current, String candidate) =>
      compareVersions(candidate, current) > 0;

  bool includePrereleasesForChannel(String channel) => channel == 'beta';

  /// Checks GitHub Releases for a newer version.
  ///
  /// Stable channel uses `releases/latest` (never returns a prerelease);
  /// beta channel scans up to the 5 newest releases and takes the first
  /// non-draft (including prereleases).
  Future<UpdateCheckResult> checkForUpdates({
    String channel = 'stable',
  }) async {
    final now = DateTime.now();
    if (_repository.trim().isEmpty) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.notConfigured,
        currentVersion: currentVersion,
        checkedAt: now,
        message:
            'Автообновление ещё не подключено (репозиторий релизов не задан).',
      );
    }

    final includePrereleases = includePrereleasesForChannel(channel);
    final uri = latestReleaseEndpoint(
      repository: _repository,
      includePrereleases: includePrereleases,
    );
    if (uri == null) {
      return _error(now, 'Не удалось определить адрес проверки обновлений.');
    }

    final client = _client ?? http.Client();
    try {
      final resp = await client.get(
        uri,
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'MeshUp/$currentVersion (Android)',
        },
      ).timeout(const Duration(seconds: 12));

      GitHubReleaseInfo? release;
      if (resp.statusCode == 200) {
        final bodyBytes = resp.bodyBytes;
        if (bodyBytes.length > 256 * 1024) {
          return _error(
              now, 'Ответ GitHub слишком большой — проверка пропущена.');
        }
        final decoded = jsonDecode(utf8.decode(bodyBytes));
        if (includePrereleases) {
          if (decoded is List) {
            for (final raw in decoded) {
              if (raw is! Map) continue;
              if (raw['draft'] == true) continue;
              final candidate = GitHubReleaseInfo.fromGitHubJson(
                Map<String, dynamic>.from(raw),
              );
              if (release == null ||
                  compareVersions(candidate.version, release.version) > 0) {
                release = candidate;
              }
            }
          }
        } else if (decoded is Map) {
          release = GitHubReleaseInfo.fromGitHubJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      } else if (resp.statusCode == 404) {
        return _error(now, 'Релизов пока нет — загляните позже.');
      } else {
        return _error(now, 'GitHub ответил кодом ${resp.statusCode}.');
      }

      if (release == null) {
        return _error(
          now,
          includePrereleases
              ? 'Бета-сборок пока нет.'
              : 'Не удалось прочитать ответ GitHub.',
        );
      }

      if (isNewerVersion(currentVersion, release.version)) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.updateAvailable,
          currentVersion: currentVersion,
          checkedAt: now,
          release: release,
          message: 'Доступна новая версия МЭШап ${release.version}.',
        );
      }
      return UpdateCheckResult(
        status: UpdateCheckStatus.upToDate,
        currentVersion: currentVersion,
        checkedAt: now,
        release: release,
        message: 'Установлена актуальная версия МЭШап ($currentVersion).',
      );
    } catch (_) {
      return _error(now,
          'Не удалось проверить обновления. Проверьте интернет и попробуйте ещё раз.');
    } finally {
      if (_client == null) client.close();
    }
  }

  UpdateCheckResult _error(DateTime now, String message) => UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        checkedAt: now,
        message: message,
      );
}

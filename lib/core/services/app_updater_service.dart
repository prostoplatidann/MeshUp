enum UpdateCheckStatus {
  /// Public GitHub releases repository is not connected yet (intentional stub).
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
  final String htmlUrl;
  final String? sha256Checksum;
  final DateTime? publishedAt;
  final bool isPrerelease;

  const GitHubReleaseInfo({
    required this.version,
    required this.tagName,
    this.releaseNotes = '',
    this.apkDownloadUrl = '',
    this.htmlUrl = '',
    this.sha256Checksum,
    this.publishedAt,
    this.isPrerelease = false,
  });

  /// Ready-to-use parser for `GET https://api.github.com/repos/{owner}/{repo}/releases/latest`.
  factory GitHubReleaseInfo.fromGitHubJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] ?? '').toString().trim();
    final cleanVer = tag.replaceFirst(RegExp(r'^[vV]'), '').trim();
    final body = (json['body'] ?? '').toString().trim();

    String apkUrl = '';
    final assets = json['assets'];
    if (assets is List) {
      for (final raw in assets) {
        if (raw is! Map) continue;
        final name = (raw['name'] ?? '').toString().toLowerCase();
        final dl = (raw['browser_download_url'] ?? '').toString().trim();
        if (name.endsWith('.apk') && dl.startsWith('https://')) {
          apkUrl = dl;
          break;
        }
      }
    }

    final shaMatch =
        RegExp(r'\b([a-fA-F0-9]{64})\b').firstMatch(body)?.group(1);

    return GitHubReleaseInfo(
      version: cleanVer.isNotEmpty ? cleanVer : tag,
      tagName: tag,
      releaseNotes: body,
      apkDownloadUrl: apkUrl,
      htmlUrl: (json['html_url'] ?? '').toString().trim(),
      sha256Checksum: shaMatch?.toLowerCase(),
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

/// Architectural stub for self-updating via a public GitHub repository
/// (`GitHub Releases` -> `MEShUp-android-release.apk` + SHA-256 verification).
///
/// Once the public release repository is published, set [publicGitHubRepo]
/// (e.g. `'owner/meshup-releases'`) to enable live update checks and APK downloads.
class AppUpdaterService {
  static const String currentVersion = '1.6.4';
  static const int currentBuildNumber = 11;

  /// Placeholder slug (`owner/repo`) for the future public GitHub releases repo.
  /// Kept empty until the public repository is created and connected.
  static const String publicGitHubRepo = '';

  static bool get isRepositoryConfigured => publicGitHubRepo.trim().isNotEmpty;

  static Uri? latestReleaseEndpoint({bool includePrereleases = false}) {
    final slug = publicGitHubRepo.trim();
    if (slug.isEmpty || !slug.contains('/')) return null;
    final suffix = includePrereleases ? 'releases?per_page=5' : 'releases/latest';
    return Uri.parse('https://api.github.com/repos/$slug/$suffix');
  }

  /// Compares semantic versions like `1.3.0` vs `1.4.1` (ignoring `+build` suffix).
  static bool isNewerVersion(String current, String candidate) {
    List<int> parseParts(String v) {
      final core = v
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '')
          .split('+')
          .first
          .split('-')
          .first;
      return core
          .split('.')
          .map((s) => int.tryParse(s.trim()) ?? 0)
          .toList();
    }

    final a = parseParts(current);
    final b = parseParts(candidate);
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (bv > av) return true;
      if (bv < av) return false;
    }
    return false;
  }

  /// Stub entry point: returns [UpdateCheckStatus.notConfigured] while
  /// [publicGitHubRepo] is empty (makes zero background network calls).
  Future<UpdateCheckResult> checkForUpdates({
    String channel = 'stable',
  }) async {
    final now = DateTime.now();
    if (!isRepositoryConfigured) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.notConfigured,
        currentVersion: currentVersion,
        checkedAt: now,
        message:
            'Автообновление через открытый GitHub-репозиторий подготовлено '
            '(канал: ${channel == 'beta' ? 'бета' : 'стабильный'}) и заработает '
            'сразу после подключения публичного репозитория релизов.',
      );
    }

    return UpdateCheckResult(
      status: UpdateCheckStatus.upToDate,
      currentVersion: currentVersion,
      checkedAt: now,
      message: 'Установлена актуальная версия МЭШап ($currentVersion).',
    );
  }
}

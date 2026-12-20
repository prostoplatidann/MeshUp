import 'dart:math' as math;

const maxApkPatchBytes = 32 * 1024 * 1024;
final apkPatchName =
    RegExp(r'^meshup-from-([a-f0-9]{64})-([a-f0-9]{64})\.patch\.gz$');
final githubSha256 = RegExp(r'^sha256:([a-f0-9]{64})$');

class ApkDeltaAsset {
  final String baseSha;
  final String targetSha;
  final String sha;
  final Uri url;
  final int bytes;

  const ApkDeltaAsset({
    required this.baseSha,
    required this.targetSha,
    required this.sha,
    required this.url,
    required this.bytes,
  });

  static ApkDeltaAsset? fromGitHubAsset(Map<dynamic, dynamic> asset) {
    final name = apkPatchName.firstMatch(asset['name']?.toString() ?? '');
    final sha = githubSha256.firstMatch(asset['digest']?.toString() ?? '');
    final url = Uri.tryParse(asset['browser_download_url']?.toString() ?? '');
    final bytes = asset['size'];
    if (name == null ||
        sha == null ||
        url == null ||
        url.scheme != 'https' ||
        url.pathSegments.isEmpty ||
        url.pathSegments.last != name.group(0) ||
        bytes is! int ||
        bytes <= 0 ||
        bytes > maxApkPatchBytes) {
      return null;
    }
    return ApkDeltaAsset(
      baseSha: name.group(1)!,
      targetSha: name.group(2)!,
      sha: sha.group(1)!,
      url: url,
      bytes: bytes,
    );
  }
}

/// Compare the remaining transfer time, including on-device reconstruction.
/// The initial CPU and link estimates favor the full APK on a close call.
bool preferApkDelta({
  required int apkBytes,
  required int apkCached,
  required int patchBytes,
  required int patchCached,
  required int freeBytes,
  required bool lowMemory,
  required double bytesPerSecond,
  required int applyMs,
}) {
  if (lowMemory ||
      apkBytes <= 0 ||
      patchBytes <= 0 ||
      patchBytes > maxApkPatchBytes ||
      !bytesPerSecond.isFinite ||
      bytesPerSecond <= 0 ||
      applyMs <= 0) {
    return false;
  }
  final fullRemaining = math.max(0, apkBytes - apkCached);
  final patchRemaining = math.max(0, patchBytes - patchCached);
  const workspace = 80 * 1024 * 1024;
  if (freeBytes < workspace + apkBytes + patchRemaining) return false;
  final fullSeconds = fullRemaining / bytesPerSecond;
  final deltaSeconds = patchRemaining / bytesPerSecond + applyMs / 1000;
  return deltaSeconds + math.max(0.25, fullSeconds * 0.1) < fullSeconds;
}

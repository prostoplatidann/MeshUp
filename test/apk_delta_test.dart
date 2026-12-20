import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/services/apk_delta.dart';
import 'package:meshup_app/core/services/app_updater_service.dart';

void main() {
  test('matches release deltas by target and requires the asset digest', () {
    final old = 'a' * 64;
    final target = 'b' * 64;
    final otherTarget = 'c' * 64;
    final patchSha = 'd' * 64;
    final name = 'meshup-from-$old-$target.patch.gz';
    const base =
        'https://github.com/prostoplatidann/MeshUp/releases/download/v2/';
    Map<String, Object> patch(String name, String digest) => {
          'name': name,
          'digest': digest,
          'size': 1800000,
          'browser_download_url': '$base$name',
        };
    final release = GitHubReleaseInfo.fromGitHubJson({
      'tag_name': 'v2',
      'assets': [
        patch(name, 'sha256:$patchSha'),
        patch('meshup-from-$old-$otherTarget.patch.gz', 'sha256:$patchSha'),
        patch(name, ''),
        {
          'name': 'MeshUp.apk',
          'digest': 'sha256:$target',
          'size': 45000000,
          'browser_download_url': '${base}MeshUp.apk',
        },
      ],
    });

    expect(release.sha256Checksum, target);
    expect(release.apkBytes, 45000000);
    final matched = release.deltaAssets.single;
    expect(matched.baseSha, old);
    expect(matched.sha, patchSha);
    expect(matched.bytes, 1800000);
  });

  bool choose({
    int apkCached = 0,
    int patchCached = 0,
    int freeBytes = 200000000,
    bool lowMemory = false,
    double rate = 1250000,
    int applyMs = 2000,
  }) =>
      preferApkDelta(
        apkBytes: 45000000,
        apkCached: apkCached,
        patchBytes: 1800000,
        patchCached: patchCached,
        freeBytes: freeBytes,
        lowMemory: lowMemory,
        bytesPerSecond: rate,
        applyMs: applyMs,
      );

  test('uses the faster transfer after accounting for reconstruction', () {
    expect(choose(), isTrue);
    expect(choose(rate: 125000000), isFalse);
    expect(choose(rate: 125000000, applyMs: 50, patchCached: 1800000), isTrue);
  });

  test(
      'keeps the full APK path for an almost complete download or low resources',
      () {
    expect(choose(apkCached: 44000000), isFalse);
    expect(choose(freeBytes: 100000000), isFalse);
    expect(choose(lowMemory: true), isFalse);
  });
}

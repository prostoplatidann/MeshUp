import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/core/services/app_updater_service.dart';

void main() {
  test('GitHub formatting is removed while checksum remains available', () {
    final hash = 'a' * 64;
    final release = GitHubReleaseInfo.fromGitHubJson({
      'body': '## МЭШап\r\n\r\n- **Скачать** [APK](https://example.org)\r\n'
          '* `arm64-v8a`\r\n\r\nКонтрольная сумма SHA-256: `$hash`',
    });
    expect(release.displayNotes, 'МЭШап\n\n• Скачать APK\n• arm64-v8a');
    expect(release.sha256Checksum, hash);
  });

  test('plain text retains punctuation and filenames', () {
    const notes = 'Браслет (Xiaomi) → mesh_up_app.apk';
    const release =
        GitHubReleaseInfo(version: '1', tagName: 'v1', releaseNotes: notes);
    expect(release.displayNotes, notes);
  });
}

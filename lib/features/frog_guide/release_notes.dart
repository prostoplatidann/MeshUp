import '../../core/services/app_updater_service.dart';

class GuideReleaseNotes {
  static String currentNotes(String changelog) {
    final sections = changelog.split(RegExp(r'^##\s+', multiLine: true));
    for (final section in sections.skip(1)) {
      final end = section.indexOf('\n');
      if (end < 0 ||
          section.substring(0, end).split(RegExp(r'\s')).first !=
              AppUpdaterService.currentVersion) continue;
      return GitHubReleaseInfo(
        version: AppUpdaterService.currentVersion,
        tagName: 'v$AppUpdaterService.currentVersion',
        releaseNotes: section.substring(end + 1),
      ).displayNotes;
    }
    return '';
  }
}

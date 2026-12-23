import 'package:flutter/material.dart';
import '../../features/frog_guide/target.dart';
import '../../core/models/frog_presence.dart';
import '../../features/frog_guide/release_notes.dart';
import '../../state/app_controller.dart';

class DiaryGuide {
  static String currentNotes(String changelog) =>
      GuideReleaseNotes.currentNotes(changelog);
  static bool available(AppController ctrl, {bool automatic = false}) =>
      ctrl.settings.frogPresence != FrogPresence.off && sessionAvailable(ctrl, automatic: automatic);
  static bool sessionAvailable(AppController ctrl, {bool automatic = false}) =>
      (ctrl.isAuthenticated || ctrl.isDemo) &&
      !ctrl.isAppLocked &&
      ctrl.signOut == SignOutState.idle &&
      !ctrl.authExpiredNotice &&
      (!automatic || !ctrl.isDemo);
  static Future<void> show(BuildContext c, AppController ctrl,
      {bool automatic = false,
      String scenario = 'intro',
      bool resume = false}) async {
    if (!available(ctrl, automatic: automatic) ||
        ModalRoute.of(c)?.isCurrent == false) return;
    final scope = c.getInheritedWidgetOfExactType<FrogScope>();
    if (scope == null || !scope.targets.acceptsActions) return;
    final g = scope.guide;
    if (automatic) {
      final bundle = DefaultAssetBundle.of(c);
      await g.automatic(readNotes: () async {
        try {
          return currentNotes(await bundle.loadString('CHANGELOG.md'));
        } catch (_) {
          return '';
        }
      });
    } else {
      await g.manual(scenario, resume: resume);
    }
  }
}

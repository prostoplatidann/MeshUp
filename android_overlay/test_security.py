"""Unit-test the *shipping* monotonic policy; inspect platform wiring separately.
Does not use real PINs, accounts, device clocks, WebViews or servers.
"""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

OVERLAY = Path(__file__).resolve().parent
ROOT = OVERLAY.parent


class PlatformPolicyTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which('java') and shutil.which('javac'), 'JDK required (CI)')
    def test_elapsed_deadline_and_boot_rebase(self):
        with tempfile.TemporaryDirectory() as tmp:
            check = Path(tmp, 'Check.java')
            check.write_text('''package ru.meshup.meshup_app;
class Check { public static void main(String[] args) {
    assert PinPenalty.delayMillis(4)==0;
    assert PinPenalty.delayMillis(5)==30000;
    assert PinPenalty.delayMillis(12)==1800000;
    assert PinPenalty.deadline(0,0,false,900)==0;
    assert PinPenalty.deadline(50200,5,true,20200)==50200;
    assert PinPenalty.secondsLeft(50200,20200)==30;
    assert PinPenalty.secondsLeft(50200,50199)==1;
    assert PinPenalty.secondsLeft(50200,50200)==0;
    long postBoot=PinPenalty.deadline(50200,5,false,700);
    assert postBoot==30700;
    assert PinPenalty.deadline(postBoot,5,true,1000)==postBoot;
}}''')
            subprocess.run(['javac', '-d', tmp, str(OVERLAY/'PinPenalty.java'), str(check)], check=True)
            subprocess.run(['java', '-ea', '-cp', tmp, 'ru.meshup.meshup_app.Check'], check=True)

    def test_android_boundaries_are_wired(self):
        activity = (OVERLAY/'MainActivity.kt').read_text()
        self.assertGreaterEqual(activity.count('Authenticators.BIOMETRIC_STRONG'), 2)
        self.assertNotIn('BIOMETRIC_WEAK', activity)
        self.assertIn('PinPenalty.deadline', activity)
        self.assertIn('SystemClock.elapsedRealtime()', activity)
        self.assertNotIn('System.currentTimeMillis()', activity)
        self.assertIn('Settings.Global.BOOT_COUNT', activity)
        self.assertNotIn('pickAnswerDocuments', activity)
        policy = (ROOT/'lib/ui/widgets/browser_file_policy.dart').read_text()
        self.assertRegex(policy, r'setOnShowFileSelector\(\(_\) async\s*=>\s*const <String>\[\]')
        self.assertLess(policy.index('setOnShowFileSelector'), policy.index('web.loadRequest'))
        for path in ('lib/ui/screens/auth_screen.dart', 'lib/ui/widgets/cdz_browser_sheet.dart'):
            self.assertIn('loadWithoutFileAccess(_controller', (ROOT/path).read_text())
        self.assertIn('window.setHideOverlayWindows(true)', activity)
        self.assertIn('setRecentsScreenshotEnabled(false)', activity)
        cleanup = activity.split('"clearCookies" ->', 1)[1].split('"saveDownload" ->', 1)[0]
        self.assertIn('!cm.hasCookies()', cleanup)
        self.assertIn('if (empty && storageCleared && cacheCleared)', cleanup)
        notifications = (OVERLAY/'NotificationReceiver.kt').read_text()
        self.assertIn('if (showOnLockScreen) NotificationCompat.VISIBILITY_PUBLIC', notifications)
        self.assertIn('else NotificationCompat.VISIBILITY_SECRET', notifications)
        self.assertIn('registerScreenCaptureCallback(mainExecutor, callback)', activity)

    def test_strict_dependencies_and_release_policy(self):
        workflow = (ROOT/'.github/workflows/build-apk.yml').read_text()
        composite = (ROOT/'.github/actions/build-android/action.yml').read_text()
        for ref in re.findall(r'\buses: ([^\s]+)', workflow + composite):
            if ref.startswith('./'):
                self.assertEqual(ref, './.github/actions/build-android')
            else:
                self.assertRegex(ref, r'@[0-9a-f]{40}$')
        self.assertEqual((workflow + composite).count('flutter pub get --enforce-lockfile'), 2)
        self.assertTrue((ROOT/'pubspec.lock').is_file())
        self.assertIn('attest-build-provenance@', workflow)
        self.assertIn('verify --verbose --print-certs', workflow)

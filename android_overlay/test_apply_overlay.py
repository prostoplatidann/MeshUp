"""Exercise CI-only Gradle settings without an Android SDK or a real tag."""
import importlib.util
import os
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from xml.etree import ElementTree

spec = importlib.util.spec_from_file_location('overlay', Path(__file__).with_name('apply_overlay.py'))
overlay = importlib.util.module_from_spec(spec)
spec.loader.exec_module(overlay)


class GradleOverlayTest(unittest.TestCase):
    def test_phone_abis_and_release_flags(self):
        for ext in ('gradle', 'gradle.kts'):
            with self.subTest(ext=ext), TemporaryDirectory() as tmp:
                root = Path(tmp)
                app = root / 'android' / 'app'
                app.mkdir(parents=True)
                build = app / f'build.{ext}'
                build.write_text('android {\n    defaultConfig {}\n}\n')
                with patch.object(overlay, 'ROOT', root), patch.object(overlay, 'ANDROID_DIR', root / 'android'):
                    for ref in ('refs/heads/test', 'refs/tags/v1.6.0', ''):
                        with patch.dict(os.environ, GITHUB_REF=ref):
                            overlay.patch_gradle()
                            result = build.read_text()
                            overlay.patch_gradle()
                        self.assertEqual(build.read_text(), result)
                        self.assertEqual(result.count('abiFilters.clear()'), int(bool(ref)))
                        self.assertEqual('abiFilters.add("arm64-v8a")' in result, bool(ref))
                        self.assertEqual('abiFilters.add("armeabi-v7a")' in result, ref.startswith('refs/tags/'))
                        self.assertNotIn('x86', result)
                        self.assertEqual('minifyenabled' in result.lower(), ref.startswith('refs/heads/'))
                        self.assertIn('xms-wearable-lib_1.4_release.aar', result)
                        self.assertEqual(result.count('xms-wearable-lib_1.4_release.aar'), 1)


class OverlayInstallTest(unittest.TestCase):
    def test_kotlin_sources_and_watch_aar_installed(self):
        overlay_dir = Path(__file__).resolve().parent
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            android = root / 'android'
            with patch.object(overlay, 'ROOT', root), \
                    patch.object(overlay, 'ANDROID_DIR', android), \
                    patch.object(overlay, 'OVERLAY_DIR', overlay_dir):
                overlay.install_kotlin_sources()
                overlay.install_watch_libs()
            kt_dir = android / 'app' / 'src' / 'main' / 'kotlin' / 'ru' / 'meshup' / 'meshup_app'
            for name in ('MainActivity.kt', 'NotificationReceiver.kt', 'WatchSyncBridge.kt', 'BandPairingVault.kt', 'WatchAutoJob.kt'):
                target = kt_dir / name
                self.assertTrue(target.exists(), name)
                self.assertGreater(target.stat().st_size, 100)
            policy = android / 'app' / 'src' / 'main' / 'java' / 'ru' / 'meshup' / 'meshup_app' / 'PinPenalty.java'
            self.assertTrue(policy.exists())
            aar = android / 'app' / 'libs' / 'xms-wearable-lib_1.4_release.aar'
            self.assertTrue(aar.exists())
            self.assertGreater(aar.stat().st_size, 10_000)
            combined = (kt_dir / 'MainActivity.kt').read_text(encoding='utf-8') + \
                (kt_dir / 'WatchSyncBridge.kt').read_text(encoding='utf-8')
            self.assertIn('watchSendSchedule', combined)
            self.assertIn('WatchSyncBridge', combined)

    def test_band_pairing_vault_excluded_from_backup_and_transfer(self):
        xml = Path(__file__).with_name('res') / 'xml'
        band_vault = "exclude[@domain='sharedpref'][@path='meshup_band_pairing_vault.xml']"
        self.assertIsNotNone(ElementTree.parse(xml / 'backup_rules.xml').find(band_vault))
        modern = ElementTree.parse(xml / 'data_extraction_rules.xml')
        for rule in ('cloud-backup', 'device-transfer'):
            self.assertIsNotNone(modern.find(f'{rule}/{band_vault}'), rule)

    def test_manifest_watch_permission_and_idempotence(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            android = root / 'android'
            manifest = android / 'app' / 'src' / 'main' / 'AndroidManifest.xml'
            manifest.parent.mkdir(parents=True)
            manifest.write_text(
                '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <application android:label="old">\n'
                '    </application>\n'
                '    <queries>\n'
                '        <intent>\n'
                '            <action android:name="android.intent.action.VIEW" />\n'
                '            <data android:scheme="https" />\n'
                '        </intent>\n'
                '    </queries>\n'
                '</manifest>\n',
                encoding='utf-8',
            )
            with patch.object(overlay, 'ROOT', root), \
                    patch.object(overlay, 'ANDROID_DIR', android), \
                    patch.dict(os.environ, MESHUP_ID_SUFFIX=''):
                overlay.patch_manifest()
                first = manifest.read_text(encoding='utf-8')
                overlay.patch_manifest()
                second = manifest.read_text(encoding='utf-8')
            self.assertEqual(first, second)
            self.assertEqual(second.count('ru.meshup.meshup_app.WatchAutoJob'), 1)
            self.assertIn('android:permission="android.permission.BIND_JOB_SERVICE"', second)
            self.assertEqual(second.count('android.permission.HIDE_OVERLAY_WINDOWS'), 1)
            self.assertEqual(second.count('android.permission.DETECT_SCREEN_CAPTURE'), 1)
            self.assertIn('android.permission.RECEIVE_BOOT_COMPLETED', second)
            self.assertIn('android.permission.ACCESS_NETWORK_STATE', second)
            self.assertIn('android.permission.BLUETOOTH_CONNECT', second)
            self.assertEqual(second.count('android.permission.BLUETOOTH_CONNECT'), 1)
            self.assertIn('android:allowBackup="false"', second)
            self.assertIn('android:usesCleartextTraffic="false"', second)
            self.assertIn('android:networkSecurityConfig="@xml/network_security_config"', second)
            self.assertIn('МЭШап', second)

    def test_network_policy_only_trusts_system_roots(self):
        config = ElementTree.parse(Path(__file__).parent / 'res/xml/network_security_config.xml')
        base = config.find('base-config')
        self.assertIsNotNone(base)
        self.assertEqual(base.get('cleartextTrafficPermitted'), 'false')
        self.assertEqual([c.get('src') for c in config.findall('.//certificates')], ['system'])
        self.assertFalse(config.findall(".//*[@cleartextTrafficPermitted='true']"))

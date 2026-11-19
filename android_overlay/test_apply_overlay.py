"""Exercise CI-only Gradle settings without an Android SDK or a real tag."""
import importlib.util
import os
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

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

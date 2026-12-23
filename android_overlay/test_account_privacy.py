"""Run the actual Java cache and consent implementation, not a model of it."""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).parent

class AccountPrivacyTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which('javac') and shutil.which('java'), 'JDK required')
    def test_scoped_consent_and_private_file_lifecycle(self):
        with tempfile.TemporaryDirectory() as d:
            check = Path(d, 'Check.java')
            check.write_text('''package ru.meshup.meshup_app;
import java.io.*; import java.nio.file.*; import java.util.*;
public class Check {
  public static void main(String[] args) throws Exception {
    WatchShareGate g = new WatchShareGate();
    assert g.ticket("demo") == -1; g.session("pupil-A");
    long a = g.ticket("pupil-A"); assert a >= 0;
    assert !g.refresh(a, "not yet allowed"); assert g.read(a,"watch-A") == null;
    assert !g.approve(a, "watch-A", "watch-B", "wrong target");
    assert g.approve(a, "watch-A", "watch-A", "schedule-A");
    assert g.read(a, "watch-B") == null; assert g.refresh(a,"fresh");
    assert "fresh".equals(g.read(a,"watch-A")); g.session("pupil-A");
    assert "fresh".equals(g.read(a,"watch-A")); g.session("pupil-B");
    assert g.read(a,"watch-A")==null; assert !g.approve(a,"watch-A","watch-A","late");
    g.session(null); g.session("pupil-A"); assert !g.refresh(a,"old");
    long b=g.ticket("pupil-A"); assert b!=a; assert g.read(b,"watch-A")==null;
    assert g.approve(b,"watch-A","watch-A","current"); g.stop(); assert !g.current(b);
    assert new WatchShareGate().ticket("pupil-A")==-1;
    File root = new File(args[0]); PrivatePinCache cache=new PrivatePinCache(root);
    String id="../unused/../pupil"; byte[] bytes={3,4,5};
    File unrelated=new File(root,"unrelated"); Files.write(unrelated.toPath(),bytes);
    cache.save(id,bytes); File f=cache.file(id);
    assert f.getCanonicalFile().getParentFile().equals(new File(root,"meshup_pins_v2").getCanonicalFile());
    assert Arrays.equals(Files.readAllBytes(f.toPath()),bytes);
    cache.remove(id); assert !f.exists(); cache.save(id,bytes); cache.save("second",new byte[]{7});
    cache.clear(); cache.clear(); assert !f.getParentFile().exists() && unrelated.isFile();
  }
}''')
            subprocess.run(['javac', '-d', d, str(HERE/'PrivatePinCache.java'), str(HERE/'WatchShareGate.java'), str(check)], check=True)
            subprocess.run(['java', '-ea', '-cp', d, 'ru.meshup.meshup_app.Check', d], check=True)

    def test_no_persistent_watch_payload_and_scoped_file_provider(self):
        bridge = (HERE / 'WatchSyncBridge.kt').read_text()
        self.assertNotIn('putString(', bridge)
        self.assertNotIn('getString(KEY_PAYLOAD', bridge)
        self.assertIn('gate.read(ticket, nodeId)', bridge)
        main = (HERE / 'MainActivity.kt').read_text()
        self.assertIn('check(WatchSyncBridge.eraseLegacy(this))',main)
        self.assertIn('WatchSyncBridge.session(null)',main)
        overlay=(HERE / 'apply_overlay.py').read_text()
        self.assertIn('name="pins" path="meshup_pins_v2/"',overlay)
        for fname in ('backup_rules.xml', 'data_extraction_rules.xml'):
            self.assertIn('meshup_watch_sync.xml', (HERE/'res'/'xml'/fname).read_text())

    def test_branch_build_has_no_publishing_permissions(self):
        flow = (HERE.parent/'.github/workflows/build-apk.yml').read_text()
        release, ordinary = flow.split('  build-branch:')
        self.assertIn("if: startsWith(github.ref, 'refs/tags/v')",release.split('  build-apk:')[1])
        self.assertIn('contents: read',ordinary)
        for field in ('contents: write','id-token: write','attestations: write','secrets.', 'action-gh-release'):
            self.assertNotIn(field,ordinary)

if __name__ == '__main__': unittest.main()

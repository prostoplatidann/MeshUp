"""Host JVM exercises actual bounded archive code with ordinary sample books."""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).parent

class LocalReaderTest(unittest.TestCase):
    @unittest.skipUnless(shutil.which('javac') and shutil.which('java'), 'JDK required')
    def test_epub_container_and_small_limits(self):
        with tempfile.TemporaryDirectory() as d:
            check = Path(d, 'Check.java')
            check.write_text('''package ru.meshup.meshup_app;
import java.io.*; import java.util.*; import java.util.zip.*; import java.nio.charset.*;
public class Check {
  static void put(ZipOutputStream zip,String n,String s) throws Exception {
    zip.putNextEntry(new ZipEntry(n)); zip.write(s.getBytes(StandardCharsets.UTF_8)); zip.closeEntry();
  }
  static byte[] fixture() throws Exception {
    ByteArrayOutputStream raw=new ByteArrayOutputStream();
    try(ZipOutputStream zip=new ZipOutputStream(raw)) {
      put(zip,"mimetype","application/epub+zip");
      put(zip,"META-INF/container.xml","<container/>");
      put(zip,"OPS/book.opf","<package/>");
      put(zip,"OPS/ch.xhtml","<html><body>sample</body></html>");
      put(zip,"OPS/image.png","fixture image bytes");
    }
    return raw.toByteArray();
  }
  static void rejects(byte[] f,int expanded,int xml,int entries) throws Exception {
    try {
      ReaderArchive.epub(f,expanded,xml,entries); throw new AssertionError();
    } catch(IOException expected) {}
  }
  public static void main(String[] args) throws Exception {
    byte[] f=fixture();
    Map<String,byte[]> m=ReaderArchive.epub(f);
    assert m.size()==4 && !m.containsKey("OPS/image.png");
    assert new String(m.get("OPS/ch.xhtml"), StandardCharsets.UTF_8).contains("sample");
    rejects(f, 16, 512, 10);
    rejects(f, 512, 8, 10);
    rejects(f, 512, 512, 2);
    rejects(new byte[]{1,2,3},512,512,10);
    try {
      ReaderArchive.bounded(new ByteArrayInputStream(new byte[]{1,2,3}),2);
      throw new AssertionError();
    } catch(IOException expected) {}
  }
}''')
            subprocess.run(['javac','-d',d,str(HERE/'ReaderArchive.java'),str(check)],check=True)
            subprocess.run(['java','-ea','-cp',d,'ru.meshup.meshup_app.Check'],check=True)

    def test_local_only_no_backup_and_account_gate_wiring(self):
        bridge=(HERE/'LocalReaderBridge.kt').read_text()
        self.assertIn('activity.noBackupFilesDir',bridge)
        self.assertIn('owner == currentOwner()',bridge)
        self.assertIn('Intent.EXTRA_LOCAL_ONLY, true',bridge)
        self.assertNotIn('takePersistableUriPermission(',bridge)
        self.assertIn('shelfRoot.deleteRecursively()',bridge)
        self.assertIn('AtomicFile(file)',bridge)
        activity=(HERE/'MainActivity.kt').read_text()
        self.assertIn('localReader.register(flutterEngine)',activity)
        self.assertIn('localReader.onActivityResult(resultCode, data)',activity)
        overlay=(HERE/'apply_overlay.py').read_text()
        self.assertIn('"ReaderArchive.java"',overlay)
        self.assertIn('"LocalReaderBridge.kt"',overlay)
        self.assertIn('"android:allowBackup", "false"',overlay)
        cleanup=(HERE.parent/'lib/core/services/settings_service.dart').read_text()
        self.assertLess(cleanup.index('await ReaderStore.eraseAccount();'),cleanup.index('await NativeBridge.clearAppPin();', cleanup.index('await ReaderStore.eraseAccount();')))

if __name__ == '__main__': unittest.main()

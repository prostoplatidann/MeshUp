import io, json, struct, tempfile, unittest, zipfile
from pathlib import Path
from tool.verify_frog_apk_payload import verify, ABIS
class FrogPayload(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory();self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name);self.assets=Path(__file__).resolve().parents[1]/"assets";self.manifest=self.assets/"frog-models-v1.json"
    def payload(self,abis,extra=None,wrong=False,tamper_terms=False,missing_fd=False):
        z=self.root/'fixture.zip'
        with zipfile.ZipFile(z,'w')as f:
            f.writestr('assets/flutter_assets/assets/frog-models-v1.json', self.manifest.read_bytes())
            f.writestr('assets/flutter_assets/assets/LLAMA-LICENSE.txt',b'Permission is hereby granted')
            for name in ('GEMMA-TERMS-2026-04-01.txt','GEMMA-PROHIBITED-USE.txt','GEMMA-DISTRIBUTION-LICENSE.txt','GEMMA-NOTICE.txt'):
                f.writestr('assets/flutter_assets/assets/'+name, b'tampered' if tamper_terms and name=='GEMMA-TERMS-2026-04-01.txt' else (self.assets/name).read_bytes())
            for abi in abis:
                cls,cpu=ABIS[abi];hdr=bytearray(64);hdr[:6]=b'\x7fELF'+bytes([cls,1]);struct.pack_into('<H',hdr,18,3 if wrong else cpu)
                if abi=='armeabi-v7a':hdr.extend(b'meshup_frog_unsupported_abi\0')
                elif not missing_fd:hdr.extend(b'verified model descriptor does not support split GGUFs\0')
                for entry in ('answer','cancel','ticket','status','release'):hdr.extend(('Java_ru_meshup_meshup_1app_FrogNative_'+entry).encode()+b'\0')
                f.writestr('lib/'+abi+'/libmeshup_frog.so',hdr)
            if extra:f.writestr(extra,b'unwanted data')
        return z
    def test_correct_cpu_and_no_undisclosed_assets(self):
        self.assertEqual(verify(self.payload(ABIS),ABIS,self.manifest),sorted(ABIS))
    def test_refuse_wrong_abi_missing_or_bundled_weights(self):
        for z, abis in [(lambda:self.payload(ABIS,wrong=True),ABIS),(lambda:self.payload(['arm64-v8a']),ABIS),(lambda:self.payload(ABIS,'assets/unexpected.gguf'),ABIS),(lambda:self.payload(ABIS,'assets/flutter_assets/assets/books/new.txt'),ABIS)]:
            with self.assertRaises(ValueError):verify(z(),abis,self.manifest)

    def test_refuse_substituted_gemma_terms_or_legacy_reactivation(self):
        with self.assertRaises(ValueError):verify(self.payload(ABIS,tamper_terms=True),ABIS,self.manifest)
        with self.assertRaises(ValueError):verify(self.payload(ABIS,missing_fd=True),ABIS,self.manifest)
        changed=json.loads(self.manifest.read_bytes());changed['models']=[changed['legacy'][0]]
        self.manifest=self.root/'wrong-catalog.json';self.manifest.write_text(json.dumps(changed))
        with self.assertRaises(ValueError):verify(self.payload(ABIS),ABIS,self.manifest)

"""Pure Kotlin production policy tests (no Android runtime claim)."""
import os,pathlib,shutil,subprocess,tempfile,unittest
ROOT=pathlib.Path(__file__).parent
class FrogRuntimePolicyTest(unittest.TestCase):
 def test_file_lease_owner_phase_memory_policy(self):
  compiler=os.getenv('MESHUP_KOTLINC') or shutil.which('kotlinc');java=shutil.which('java')
  if not compiler or not java:self.skipTest('Kotlin compiler and Java required')
  with tempfile.TemporaryDirectory()as d:
   jar=pathlib.Path(d)/'truth.jar';paths=[ROOT/'FrogRuntimePolicy.kt',ROOT/'frog_runtime_policy_truth.kt'];subprocess.run([compiler,'-jvm-target','17',*map(str,paths),'-include-runtime','-d',str(jar)],check=True,timeout=120)
   output=subprocess.check_output([java,'-jar',str(jar)],text=True,timeout=30);self.assertIn('FROG_RUNTIME_POLICY_PASS: 19 groups',output)

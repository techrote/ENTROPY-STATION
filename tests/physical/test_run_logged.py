"""Process-lifecycle checks for fatal scripts versus retained scientific failures."""
import sys
import tempfile
import unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"tools/physical"))
from run_lab import run_logged

class LoggedProcessTests(unittest.TestCase):
    def run_child(self,source,**kwargs):
        with tempfile.TemporaryDirectory(prefix="entropy-log-test-") as temporary:
            path=Path(temporary)/"child.log"
            result=run_logged([sys.executable,"-c",source],path,**kwargs)
            return result,path.read_text(encoding="utf-8")

    def test_fatal_script_is_retained_and_terminated(self):
        result,log=self.run_child('import time; print("SCRIPT ERROR: invalid member",flush=True); time.sleep(10)',
            timeout=5,abort_on_script_error=True)
        self.assertEqual(result["returncode"],125)
        self.assertTrue(result["aborted_script_error"])
        self.assertFalse(result["timed_out"])
        self.assertIn("invalid member",log)

    def test_failed_scientific_cohort_finishes(self):
        source='import time; print("ERROR: retained physical discrepancy",flush=True); time.sleep(0.2); print("FULL_COHORT_RETAINED",flush=True); raise SystemExit(4)'
        result,log=self.run_child(source,timeout=5,abort_on_script_error=True)
        self.assertEqual(result["returncode"],4)
        self.assertFalse(result["aborted_script_error"])
        self.assertIn("FULL_COHORT_RETAINED",log)
        self.assertEqual(len(result["script_errors"]),1)

    def test_timeout_is_separate_from_script_failure(self):
        result,_=self.run_child('import time; time.sleep(10)',timeout=0.25,abort_on_script_error=True)
        self.assertEqual(result["returncode"],124)
        self.assertTrue(result["timed_out"])
        self.assertFalse(result["aborted_script_error"])

if __name__=="__main__":
    unittest.main()

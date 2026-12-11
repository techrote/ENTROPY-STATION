"""Portable launcher process-boundary fixtures; no engine or native claims."""
from __future__ import annotations
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock
import zipfile

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"tools/expedition"))
spec=importlib.util.spec_from_file_location("portable_launcher_evaluation",ROOT/"tools/expedition/evaluate.py")
EVALUATOR=importlib.util.module_from_spec(spec)
spec.loader.exec_module(EVALUATOR)


class PortableLauncherProcessTests(unittest.TestCase):
    def setUp(self):
        temporary=tempfile.TemporaryDirectory(prefix="portable launcher fixture ")
        self.addCleanup(temporary.cleanup)
        self.directory=Path(temporary.name)
        self.archive=self.directory/"fixture.zip"
        files={"000PLAY.bat":b"fixture only; never executed", "project/marker.txt":b"fixture project"}
        manifest={"files":{path:hashlib.sha256(data).hexdigest() for path,data in files.items()}}
        with zipfile.ZipFile(self.archive,"w") as archive:
            for path,data in files.items(): archive.writestr("EntropyStation/"+path,data)
            archive.writestr("EntropyStation/MANIFEST.json",json.dumps(manifest))
        self.real_extract=EVALUATOR.extract_archive

    def verify(self,output,*,timed_out,returncode):
        output.mkdir()
        state={}
        def extract(archive,destination):
            self.real_extract(archive,destination)
            state["project"]=destination/"EntropyStation/project"
        def run(command,log,*,timeout,cwd,abort_on_script_error):
            self.assertIsInstance(command,str)
            self.assertIn(' /d /s /c ""',command)
            self.assertIn('000PLAY.bat" --portable-smoke "--launcher-witness=argument with spaces""',command)
            self.assertEqual(timeout,180)
            self.assertTrue(abort_on_script_error)
            self.assertNotEqual(cwd,state["project"])
            self.assertIn(" ",str(cwd))
            smoke={"checks":9,"failures":[],"source_scene":EVALUATOR.SCENE,
                "project_root":str(state["project"]),
                "user_arguments":["--portable-smoke","--launcher-witness=argument with spaces"]}
            log.write_text("STDOUT_WITNESS\nSTDERR_WITNESS\n"+EVALUATOR.MARKER+json.dumps(smoke)+"\n")
            return {"command":command,"working_directory":str(cwd),"returncode":returncode,
                "process_returncode":0,"elapsed_s":180.1 if timed_out else 0.1,
                "timed_out":timed_out,"aborted_script_error":False,"script_errors":[],"log":log.name}
        with mock.patch.object(EVALUATOR.platform,"system",return_value="Windows"), \
             mock.patch.object(EVALUATOR,"extract_archive",side_effect=extract), \
             mock.patch.object(EVALUATOR,"run_logged",side_effect=run):
            return EVALUATOR.verify_archive(self.archive,output)

    def test_timeout_cannot_pass_even_with_success_marker_or_zero_process_code(self):
        for returncode in (124,0):
            with self.subTest(returncode=returncode):
                output=self.directory/("timeout-"+str(returncode))
                with self.assertRaisesRegex(RuntimeError,"Shipped launcher failed"):
                    self.verify(output,timed_out=True,returncode=returncode)
                self.assertFalse((output/"fresh-extraction.json").exists())
                process=json.loads((output/"fresh-launch-process.json").read_text())
                self.assertTrue(process["timed_out"])
                self.assertEqual(process["timeout_s"],180)
                self.assertIn("STDOUT_WITNESS\nSTDERR_WITNESS",(output/"fresh-launch.log").read_text())

    def test_completed_launcher_still_requires_original_smoke_arguments_and_directory(self):
        output=self.directory/"completed"
        receipt=self.verify(output,timed_out=False,returncode=0)
        self.assertEqual(receipt["status"],"PASS")
        self.assertEqual(receipt["smoke"]["checks"],9)
        self.assertTrue(receipt["project_directory_identity"]["same_directory"])
        self.assertEqual(receipt["process"]["timeout_s"],180)
        self.assertFalse(receipt["hardware_acceptance"])
        self.assertEqual(receipt["ordinary_rendered_gameplay"],"NOT_MEASURED_BY_HEADLESS_PROBE")


if __name__=="__main__": unittest.main()

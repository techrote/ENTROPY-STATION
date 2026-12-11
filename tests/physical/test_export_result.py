"""Regress the real exported main marker rejected by the old CLI/API comparison."""
from pathlib import Path
import json
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"tools/physical"))
from package_evaluator import valid_exported_result

class ExportedResultTests(unittest.TestCase):
    def setUp(self):
        self.actual=json.loads((Path(__file__).parent/"fixtures/exported-main-472.json").read_text(encoding="utf-8"))

    def test_actual_linux_exported_api_marker(self):
        self.assertTrue(valid_exported_result(self.actual,"4.7.2-stable"))

    def test_wrong_release_or_nonofficial_build_rejected(self):
        for value in ("4.7.20-stable (official)","4.8-stable (official)","4.7.2-stable (custom_build)","4.7.2.stable.official"):
            with self.subTest(value=value):
                changed=dict(self.actual,engine=value)
                self.assertFalse(valid_exported_result(changed,"4.7.2-stable"))

    def test_runtime_or_backend_failure_rejected(self):
        for key,value in (("backend_2d","GodotPhysicsServer2D"),("backend_3d","GodotPhysicsServer3D"),
                          ("is_exported",False),("failures",1),("scene_initialized",False),
                          ("physical_dock",False),("actor_authorities",2)):
            with self.subTest(key=key):
                self.assertFalse(valid_exported_result(dict(self.actual,**{key:value}),"4.7.2-stable"))

    def test_malformed_marker_rejected(self):
        for key,value in (("checks",True),("checks",5),("failures",False),("actor_authorities",True),
                          ("source_scene","res://scenes/foundation.tscn")):
            with self.subTest(key=key):
                self.assertFalse(valid_exported_result(dict(self.actual,**{key:value}),"4.7.2-stable"))
        self.assertFalse(valid_exported_result({},"4.7.2-stable"))

if __name__=="__main__":
    unittest.main()

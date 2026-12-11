"""Scientific adverse output must stay distinguishable from a broken process."""
from pathlib import Path
import json
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"tools/physical"))
from native_support_qualify_005 import inspect_support_observation


class SupportObservationTests(unittest.TestCase):
    def setUp(self):
        self.result={"suite":"actors_support_momentum","checks":6,"failures":2,
            "backend_2d":"RapierPhysicsServer2D","backend_3d":"RapierPhysicsServer3D",
            "retained_failures":["planar support motor closes force and torque couple within 2 kg m2/s",
                                 "volumetric support motor closes force and torque couple within 2 kg m2/s"]}
        self.row={"returncode":1,"timed_out":False,
            "script_errors":["ERROR: ACTORS: "+m for m in self.result["retained_failures"]]}

    def inspect(self,row=None,result=None,required=False):
        return inspect_support_observation(row or self.row,"ES_PHYSICAL_RESULT "+json.dumps(result or self.result),
            "actors_support_momentum",6,required)

    def test_retained_adverse_control_is_complete_but_never_required_pass(self):
        self.assertEqual(self.inspect()["failures"],2)
        with self.assertRaises(ValueError):self.inspect(required=True)

    def test_foreign_script_error_cannot_hide_behind_scientific_failures(self):
        row={**self.row,"script_errors":self.row["script_errors"]+["SCRIPT ERROR: Invalid access"]}
        with self.assertRaises(ValueError):self.inspect(row=row)

    def test_missing_assertion_exit_or_truncated_process_is_rejected(self):
        for change in ({"script_errors":self.row["script_errors"][:1]},
                       {"returncode":0},{"returncode":124,"timed_out":True}):
            with self.subTest(change=change),self.assertRaises(ValueError):self.inspect(row={**self.row,**change})
        with self.assertRaises(ValueError):self.inspect(result={**self.result,"retained_failures":[]})


if __name__=="__main__":unittest.main()

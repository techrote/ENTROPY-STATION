"""Bounded generated configuration; actual settings are also checked in Godot."""
from __future__ import annotations
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/expedition'))
spec=importlib.util.spec_from_file_location('worker_profile_evaluation',ROOT/'tools/expedition/evaluate.py')
EVALUATOR=importlib.util.module_from_spec(spec)
spec.loader.exec_module(EVALUATOR)


class NativeWorkerProfileTests(unittest.TestCase):
    def fixture(self,body):
        temporary=tempfile.TemporaryDirectory(prefix='native worker fixture ')
        self.addCleanup(temporary.cleanup)
        stage=Path(temporary.name)
        (stage/'override.cfg').write_bytes(body)
        return stage

    def test_default_two_preserves_all_override_bytes(self):
        for eol in (b'\n',b'\r\n'):
            body=eol.join((b'; fixture',b'[physics]',b'rapier/solver/num_threads=2',b'common/physics_ticks_per_second=60',b''))
            stage=self.fixture(body)
            receipt=EVALUATOR.configure_native_workers(stage,2)
            self.assertEqual((stage/'override.cfg').read_bytes(),body)
            self.assertFalse(receipt['only_setting_changed'])
            self.assertEqual(receipt['installed_override_sha256'],hashlib.sha256(body).hexdigest())

    def test_one_changes_only_supported_value_and_preserves_eol(self):
        for eol in (b'\n',b'\r\n'):
            body=eol.join((b'[physics]',b'rapier/solver/num_threads=2',b'common/physics_ticks_per_second=60',b''))
            stage=self.fixture(body)
            receipt=EVALUATOR.configure_native_workers(stage,1)
            changed=(stage/'override.cfg').read_bytes()
            self.assertEqual(changed,body.replace(b'num_threads=2',b'num_threads=1'))
            self.assertTrue(receipt['only_setting_changed'])
            self.assertEqual(receipt['requested_threads'],1)
            self.assertEqual(receipt['configured_override_before_scene_sha256'],hashlib.sha256(changed).hexdigest())

    def test_unsupported_requests_refuse_without_mutation(self):
        body=b'[physics]\nrapier/solver/num_threads=2\n'
        for requested in (0,3,True,'1',1.5):
            stage=self.fixture(body)
            with self.assertRaises(ValueError):EVALUATOR.configure_native_workers(stage,requested)
            self.assertEqual((stage/'override.cfg').read_bytes(),body)

    def test_unknown_missing_or_duplicate_installed_setting_refuses(self):
        for body in (b'[physics]\n',b'[physics]\nrapier/solver/num_threads=1\n',
                     b'[application]\nrapier/solver/num_threads=2\n',
                     b'[physics]\nrapier/solver/num_threads=2\nrapier/solver/num_threads=2\n'):
            stage=self.fixture(body)
            with self.assertRaises(ValueError):EVALUATOR.configure_native_workers(stage,1)
            self.assertEqual((stage/'override.cfg').read_bytes(),body)

    def test_python_receipt_requires_actual_matching_godot_observation(self):
        stage=self.fixture(b'[physics]\nrapier/solver/num_threads=2\n')
        log=stage/'observation.log'
        profile={'id':'rapier-workers-1','requested_threads':1,'source':{'commit':'selected'}}
        observed={'checks':23,'failures':[],'profile_id':'rapier-workers-1','requested_threads':1,
            'observed_threads':1,'source_commit':'selected','backend_2d':'RapierPhysicsServer2D',
            'backend_3d':'RapierPhysicsServer3D','physics_ticks_per_second':60}
        log.write_text(EVALUATOR.CONFIGURATION_MARKER+json.dumps(observed)+'\n')
        self.assertEqual(EVALUATOR.native_configuration(log,profile),observed)
        for key,value in (('checks',22),('observed_threads',2),('source_commit','another'),('backend_2d','GodotPhysicsServer2D'),
                          ('physics_ticks_per_second',30),('failures',['profile'])):
            log.write_text(EVALUATOR.CONFIGURATION_MARKER+json.dumps(dict(observed,**{key:value}))+'\n')
            with self.assertRaises(RuntimeError):EVALUATOR.native_configuration(log,profile)


if __name__=='__main__':unittest.main()

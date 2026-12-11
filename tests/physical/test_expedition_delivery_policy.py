"""Publication boundary tests; these are policy fixtures, not physics passes."""
from __future__ import annotations
import copy
import importlib.util
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[2]
spec=importlib.util.spec_from_file_location('expedition_delivery_policy',ROOT/'tools/expedition/delivery_policy.py')
policy=importlib.util.module_from_spec(spec)
spec.loader.exec_module(policy)


class ExpeditionDeliveryPolicy(unittest.TestCase):
    def complete(self):
        return {'source':{'dirty':False},'stage_integrity':{'accepted':True},
            'stage_integrity_after_tests':{'accepted':True},
            'native_worker_profile':{'requested_threads':2},
            'native_worker_configuration':{'requested_threads':2,'observed_threads':2,'failures':[]},
            'selected_assets_verified':True,'application_smoke':{'checks':9,'failures':[]},
            'results':[{'suite':name,'pass':True,'returncode':0,'timed_out':False,'script_errors':[]}
                for name in sorted(policy.CORE_SUITES|{policy.VESSEL_SUITE})]}

    def timed_out(self):
        report=self.complete()
        row=next(row for row in report['results'] if row['suite']==policy.VESSEL_SUITE)
        row.update({'pass':False,'returncode':124,'timed_out':True,'timeout_s':360,'elapsed_s':360.141})
        return report

    def test_complete_population_remains_experimental(self):
        result=policy.delivery_decision(self.complete())
        self.assertTrue(result['allowed'])
        self.assertEqual(result['qualification_status'],'PASS')
        self.assertFalse(result['hardware_acceptance'])

    def test_retained_timeout_requires_explicit_early_delivery(self):
        report=self.timed_out()
        original=copy.deepcopy(report)
        self.assertFalse(policy.delivery_decision(report)['allowed'])
        result=policy.delivery_decision(report,True)
        self.assertTrue(result['allowed'])
        self.assertEqual(result['qualification_status'],'FAIL')
        self.assertEqual(result['classification'],'EARLY_EVALUATOR_WITH_RETAINED_NATIVE_STALL')
        self.assertEqual(len(result['failed_gates']),1)
        self.assertEqual(report,original)

    def test_missing_actual_application_campaign_cannot_use_legacy_pass(self):
        report=self.timed_out()
        report['results']=[row for row in report['results'] if row['suite']!='tests/expedition/habitat_application_campaign.gd']
        self.assertFalse(policy.delivery_decision(report,True)['allowed'])

    def test_a_second_failed_population_prevents_delivery(self):
        report=self.timed_out()
        report['results'][0].update({'pass':False,'returncode':1})
        self.assertFalse(policy.delivery_decision(report,True)['allowed'])

    def test_vessel_assertion_or_script_errors_are_not_timeouts(self):
        for update in ({'timed_out':False,'returncode':1}, {'script_errors':['SCRIPT ERROR: broken assertion']}, {'aborted_script_error':True}):
            with self.subTest(update=update):
                report=self.timed_out()
                next(row for row in report['results'] if row['suite']==policy.VESSEL_SUITE).update(update)
                self.assertFalse(policy.delivery_decision(report,True)['allowed'])

    def test_integrity_and_smoke_cannot_be_waived(self):
        for key,value in (('source',{'dirty':True}),('stage_integrity',{'accepted':False}),
                          ('selected_assets_verified',False),('application_smoke',{'checks':9,'failures':['clock']})):
            with self.subTest(key=key):
                report=self.timed_out();report[key]=value
                self.assertFalse(policy.delivery_decision(report,True)['allowed'])

    def test_duplicate_population_is_not_complete(self):
        report=self.timed_out();report['results'].append(copy.deepcopy(report['results'][0]))
        self.assertFalse(policy.delivery_decision(report,True)['allowed'])

    def test_shortened_deadline_cannot_inherit_native_timeout_exception(self):
        for update in ({'timeout_s':1,'elapsed_s':1.1},{'timeout_s':360,'elapsed_s':1.1}):
            report=self.timed_out()
            next(row for row in report['results'] if row['suite']==policy.VESSEL_SUITE).update(update)
            self.assertFalse(policy.delivery_decision(report,True)['allowed'])

    def test_post_qualification_mutation_or_missing_recheck_prevents_publication(self):
        for after in (None,{'accepted':True,'source':'different'}, {'accepted':False}):
            report=self.timed_out();report['stage_integrity_after_tests']=after
            self.assertFalse(policy.delivery_decision(report,True)['allowed'])

    def test_actual_runtime_worker_observation_is_required(self):
        for observed in ({}, {'requested_threads':2,'observed_threads':1,'failures':[]},
                         {'requested_threads':2,'observed_threads':2,'failures':['backend']}):
            report=self.timed_out();report['native_worker_configuration']=observed
            self.assertFalse(policy.delivery_decision(report,True)['allowed'])


if __name__=='__main__': unittest.main()

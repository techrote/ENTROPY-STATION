"""Keep qualification failures distinct from a bounded early evaluator delivery.

The owner requested an early playable package without waiting for every native
research gate. This policy never changes a test result or a process exit code.
"""
from __future__ import annotations

CORE_SUITES = frozenset('tests/expedition/' + name + '.gd' for name in (
    'application_test', 'habitat_application_campaign', 'habitat_bridge_test',
    'habitat_native_campaign', 'physical_constraints_test', 'physical_route_test',
    'physical_state_test', 'physical_transaction_test', 'presentation_boundary',
    'presentation_scar_route', 'habitat_near_goal_navigation', 'native_configuration_test',
))
VESSEL_SUITE = 'tests/expedition/physical_vessels_test.gd'


def delivery_decision(report: dict, early_requested: bool = False) -> dict:
    """Admit complete qualification or the explicitly bounded native-stall case."""
    results = report.get('results', [])
    suites = [row.get('suite') for row in results if row.get('suite')]
    failures = [row for row in results if row.get('pass') is not True]
    decision = {'allowed': False, 'classification': 'BLOCKED',
        'qualification_status': 'FAIL' if failures else 'INCOMPLETE',
        'failed_gates': failures, 'hardware_acceptance': False}
    required = CORE_SUITES | {VESSEL_SUITE}
    if not required.issubset(set(suites)) or len(suites) != len(set(suites)):
        decision['reason'] = 'Complete unique cumulative population is required; partial selections cannot publish a product'
        return decision
    smoke = report.get('application_smoke', {})
    profile = report.get('native_worker_profile', {})
    observed = report.get('native_worker_configuration', {})
    if (report.get('source', {}).get('dirty') is not False
            or report.get('stage_integrity', {}).get('accepted') is not True
            or report.get('stage_integrity_after_tests') != report.get('stage_integrity')
            or report.get('selected_assets_verified') is not True
            or profile.get('requested_threads') not in (1,2)
            or observed.get('requested_threads') != profile.get('requested_threads')
            or observed.get('observed_threads') != profile.get('requested_threads')
            or observed.get('failures') != []
            or smoke.get('failures') != [] or smoke.get('checks', 0) < 9):
        decision['reason'] = 'Exact source, art, dependency integrity and actual application launch must all pass'
        return decision
    if not failures:
        decision.update(allowed=True, classification='QUALIFIED_EXPERIMENTAL_EVALUATOR',
            qualification_status='PASS', reason='Every executed gate passed; physical owner acceptance remains withheld')
        return decision
    if early_requested and all(
            row.get('suite') == VESSEL_SUITE and row.get('timed_out') is True
            and row.get('timeout_s') == 360 and row.get('elapsed_s', 0) >= 360
            and row.get('returncode') == 124 and not row.get('script_errors')
            and not row.get('aborted_script_error') for row in failures):
        decision.update(allowed=True, classification='EARLY_EVALUATOR_WITH_RETAINED_NATIVE_STALL',
            reason='Complete ordinary application and cross-authority expedition passed; only the unchanged five-vessel process timed out. Qualification and CI remain FAIL.')
        return decision
    decision['reason'] = 'Failed gates are not eligible for the explicitly bounded early evaluator'
    return decision

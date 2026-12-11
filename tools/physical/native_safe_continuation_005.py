"""Bounded last-separated continuation for an already admitted real native sweep."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once, FRAGMENTS

ROTATIONAL_SWEEPS_SHA256 = "0889e8dc52adfcc6376887c9baeac13a3478e36198dfea16b5ba5de07daf2811"


def apply_safe_continuation(source: Path, reports: Path):
    path = source / "src/dynamics/ccd/sweeps.rs"
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != ROTATIONAL_SWEEPS_SHA256:
        raise RuntimeError("Certified continuation requires exact independently inventoried rotational sweep")
    fragment = FRAGMENTS / "zero_gap_safe_continuation.rs.inc"
    marker = "/// Fake hook that simply detects if hooks are enabled during CCD."
    text = _replace_once(original.decode(), marker, fragment.read_text() + "\n" + marker)
    before = """        // Preserve stock solid-pair acceptance. Initial penetration remains the
        // contact solver's responsibility; no fake impulse or pose repair here.
        if 0.0 < hit.fraction && hit.fraction < limit {
            best = Some(hit.fraction);
            limit = hit.fraction;
        }"""
    after = """        // Keep every positive predecessor result. Only a zero-time proxy
        // result with a proven uninflated future impact may request a finite
        // last-separated continuation on the same native sweeps.
        let accepted_fraction = if hit.fraction == 0.0 {
            entropy_zero_gap_safe_fraction(
                dispatcher, fast.collider.shape.as_ref(), &sub.sweep,
                co2.shape.as_ref(), &sweep2, limit,
            ).unwrap_or(hit.fraction)
        } else { hit.fraction };
        if 0.0 < accepted_fraction && accepted_fraction < limit {
            best = Some(accepted_fraction);
            limit = accepted_fraction;
        }"""
    text = _replace_once(text, before, after)
    row = _record_patch(path, original, text.encode(), reports, "rapier3d-zero-gap-safe-continuation")
    row.update(fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),
               disposition="EXPERIMENTAL_HOLD_UNSELECTED", initial_overlap_unchanged=True,
               physical_shapes_changed=False, solver_parameters_changed=False,
               native_substep_limit_changed=False, maximum_queries_per_zero_time_candidate=96,
               admission="future uninflated intersection plus positive queried separated Sweep pose",
               adaptive_shell=False, progress="strictly increasing representable normalized fraction; finite loop")
    return row


def expose_safe_continuation_counts(source: Path, reports: Path):
    path = source / "src/dynamics/ccd/ccd_solver.rs"
    original = path.read_bytes()
    marker = "impl CCDSolver {\n"
    text = _replace_once(original.decode(), marker, marker + """    /// Debug-only finite continuation query counters; no simulation state.
    #[cfg(debug_assertions)]
    pub fn entropy_zero_gap_continuation_counts() -> [u64; 4] {
        super::sweeps::entropy_zero_gap_continuation_counts()
    }
""")
    return _record_patch(path, original, text.encode(), reports, "rapier3d-safe-continuation-observer")

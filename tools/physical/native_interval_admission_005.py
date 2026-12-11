"""Keep finite-budget admission uncertainty distinct from a certified no-hit."""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import _record_patch, _replace_once, FRAGMENTS

PREDECESSOR="4eda1f01ad7efb0d628b34739756d3bd3c8128895f0fedfb0ec3420f5fc6f14a"


def apply_interval_admission(source: Path,reports: Path):
    path=source/"src/dynamics/ccd/sweeps.rs";original=path.read_bytes()
    if hashlib.sha256(original).hexdigest()!=PREDECESSOR:raise RuntimeError("Interval admission requires exact rejected79 sweep source")
    text=original.decode();start=text.index("fn entropy_sweep_physical_hit(");end=text.index("\n// A positive proxy shell",start)
    fragment=FRAGMENTS/"interval_admission.rs.inc";text=text[:start]+fragment.read_text()+"\n"+text[end:]
    before="""            if physical_hit.is_none() { continue; }"""
    after="""            match physical_hit {
                EntropySweepAdmission::Separated | EntropySweepAdmission::InitialContact => continue,
                EntropySweepAdmission::Impact(_) => {},
                EntropySweepAdmission::Uncertain { certified_prefix } => {
                    // Exhaustion/unsupported admission is not permission for
                    // the rest of the step. This prefix consists only of
                    // contiguous intervals with a conservative plane proof.
                    if certified_prefix.is_finite() && certified_prefix>=0.0 && certified_prefix<limit {
                        best=Some(certified_prefix);limit=certified_prefix;
                    }
                    continue;
                }
            }"""
    text=_replace_once(text,before,after)
    before="""        let hit=entropy_sweep_physical_hit(&dispatcher,shape1,sweep1,shape2,sweep2);
        let prefix=hit.and_then(|_| entropy_zero_gap_safe_fraction(
            &dispatcher,shape1,sweep1,shape2,sweep2,limit,first_prefix));
        (hit,prefix)"""
    after="""        match entropy_sweep_physical_hit(&dispatcher,shape1,sweep1,shape2,sweep2) {
            EntropySweepAdmission::Impact(hit) => (Some(hit),entropy_zero_gap_safe_fraction(
                &dispatcher,shape1,sweep1,shape2,sweep2,limit,first_prefix)),
            EntropySweepAdmission::Uncertain{certified_prefix} => (None,Some(certified_prefix)),
            _ => (None,None),
        }"""
    text=_replace_once(text,before,after)
    row=_record_patch(path,original,text.encode(),reports,"rapier3d-interval-admission-uncertainty")
    row.update(disposition="EXPERIMENTAL_UNSELECTED",fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),
        maximum_admission_queries=96,maximum_separate_prefix_queries=96,native_substep_limit_changed=False,
        physical_shapes_or_tolerances_changed=False,initial_native_intersection_path_unchanged=True,
        exhaustion="Explicit uncertain result and contiguous certified prefix; never no-hit/full-step permission",
        interval_certificate="Positive-denominator rational-quaternion Bernstein support projection bounds; unchanged conservative native-f32 allowance",
        additional_native_geometry_coverage="Cuboid, capsule and ball support; unsupported interval geometry stays uncertain")
    return row

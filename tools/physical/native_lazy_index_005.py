"""Independent construction-timing experiment for the exact swept index.

The original eager index stays reproducible. No geometry, candidate ordering,
eligibility or numerical threshold changes in this alternative.
"""
from __future__ import annotations
import hashlib
from pathlib import Path
from native_collision_005 import FRAGMENTS, _record_patch, _replace_once

SOURCES={
    "sweeps.rs":"2d12706d01ad63921c2823c640e01eb99f218f05b1fa4768655f2208ae34d480",
    "ccd_solver.rs":"1bcd67ad1fff613b25444083d6f13b7fcf32a1951217bee409b369bbe13d5225",
}


def apply_lazy_swept_index_patch(source:Path,reports:Path,dimension:str):
    root=source/"src/dynamics/ccd"
    originals={name:(root/name).read_bytes() for name in SOURCES}
    for name,digest in SOURCES.items():
        if hashlib.sha256(originals[name]).hexdigest()!=digest:
            raise ValueError("Lazy discovery requires exact eager swept-index source: "+name)
    sweep=originals["sweeps.rs"].decode();ccd=originals["ccd_solver.rs"].decode()
    sweep=_replace_once(sweep,"    relative_targets: Option<&EntropySweptBoundsIndex>,",
        "    relative_targets: Option<&EntropyLazySweptTargets>,")
    sweep=_replace_once(sweep,"    relative_targets: &EntropySweptBoundsIndex,",
        "    relative_targets: &EntropyLazySweptTargets,")
    sweep=_replace_once(sweep,"    for ch2 in relative_targets.query(origin_bounds) {",
        "    for ch2 in relative_targets.get(bodies, colliders).query(origin_bounds) {")
    fragment=FRAGMENTS/"lazy_swept_targets.rs.inc"
    marker="/// Fake hook that simply detects if hooks are enabled during CCD."
    sweep=_replace_once(sweep,marker,fragment.read_text(encoding="utf-8")+"\n"+marker)
    ccd=_replace_once(ccd,
        "    is_bullet, map_bodies_parallel, sweep_fast_body, entropy_collect_relative_targets,",
        "    is_bullet, map_bodies_parallel, sweep_fast_body, EntropyLazySweptTargets,")
    ccd=_replace_once(ccd,
        "            entropy_collect_relative_targets(\n"
        "                bodies, colliders, dt, linear_slop, PseudoHitMode::Ignore,\n"
        "            )",
        "            EntropyLazySweptTargets::new(dt, linear_slop, PseudoHitMode::Ignore)")
    ccd=_replace_once(ccd,
        "            let relative_targets = entropy_collect_relative_targets(\n"
        "                bodies, colliders, dt, linear_slop, PseudoHitMode::Record,\n"
        "            );",
        "            let relative_targets = EntropyLazySweptTargets::new(\n"
        "                dt, linear_slop, PseudoHitMode::Record,\n"
        "            );")
    rows=[]
    for name,modified in (("sweeps.rs",sweep),("ccd_solver.rs",ccd)):
        rows.append(_record_patch(root/name,originals[name],modified.encode(),reports,
            "rapier"+dimension+"-lazy-swept-"+name.removesuffix(".rs")))
    return {"mode":"relative-swept-bvh-lazy-005","source_files":rows,
        "fragment_sha256":hashlib.sha256(fragment.read_bytes()).hexdigest(),
        "eligibility_or_geometry_changed":False,"candidate_order_changed":False,
        "initialization":"once per immutable CCD phase after the existing source eligibility gate",
        "disposition":"EXPERIMENTAL_HOLD"}

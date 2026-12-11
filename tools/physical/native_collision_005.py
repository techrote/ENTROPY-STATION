"""Source-authenticated, independently selectable ES-PHYSICAL-005 collision patches.

Nothing in this module installs or selects a backend in the game. Callers must
retain the returned source derivation alongside their own build and test receipts.
"""
from __future__ import annotations

import difflib
import hashlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FRAGMENTS = ROOT / "addons/rapier/experiments/collision-005"
CAPSULE_SOURCE = "src/query/contact_manifolds/contact_manifolds_capsule_capsule.rs"
CAPSULE_SHA256 = "0b04715a1315ec2b0aeedde5e0a5d5c6447d13f68ad5c50d9dbcf0e837a56915"
PARRY3D_ARCHIVE_SHA256 = "7b626edc0b497dba4bdf6e1e0797895294ed9f61dac2bd28cb5d34d37ad2ca7e"
HIT_GAP_SWEEPS_SHA256 = "1be25a13398bd432608b5eb4be3e775266c786a4d4165983dd93ef4ff27f3cae"
ALL_ENABLED_CCD_SHA256 = "648fc8687792542c3db09b6df1ba96e27845b45151cf46e01fbd0334f5c8ee0a"


def _record_patch(path: Path, original: bytes, modified: bytes, reports: Path, label: str):
    reports.mkdir(parents=True, exist_ok=True)
    (reports / (label + ".patch")).write_text("".join(difflib.unified_diff(
        original.decode().splitlines(True), modified.decode().splitlines(True),
        fromfile="stock/" + label, tofile="candidate/" + label)), encoding="utf-8")
    (reports / (label + ".original.rs")).write_bytes(original)
    (reports / (label + ".modified.rs")).write_bytes(modified)
    path.write_bytes(modified)
    return {"source": str(path), "original_sha256": hashlib.sha256(original).hexdigest(),
            "modified_sha256": hashlib.sha256(modified).hexdigest(),
            "patch_sha256": hashlib.sha256((reports / (label + ".patch")).read_bytes()).hexdigest()}


def apply_capsule_parallel_patch(parry_source: Path, reports: Path):
    """Patch only authenticated Parry3D 0.31.1 parallel capsule manifolds."""
    source = parry_source / CAPSULE_SOURCE
    original = source.read_bytes()
    if hashlib.sha256(original).hexdigest() != CAPSULE_SHA256:
        raise RuntimeError("Parry capsule manifold source identity mismatch")
    marker = b'/// Computes the contact manifold between two capsules.\n#[cfg(feature = "dim3")]'
    if original.count(marker) != 1:
        raise RuntimeError("Unexpected capsule manifold replacement boundary")
    fragment_path = FRAGMENTS / "capsule_parallel_manifold.rs.inc"
    fragment = fragment_path.read_bytes()
    modified = original[:original.index(marker)] + fragment
    row = _record_patch(source, original, modified, reports, "parry3d-capsule-parallel")
    row.update(policy="two endpoint contacts only for parallel lateral capsule axes",
               fragment_sha256=hashlib.sha256(fragment).hexdigest(),
               upstream_archive_sha256=PARRY3D_ARCHIVE_SHA256,
               upstream_commit="3383f51cbbe9af70565427e7a66c605e1557c1fc",
               disposition="EXPERIMENTAL_HOLD")
    return row


def _replace_once(text: str, before: str, after: str):
    if text.count(before) != 1:
        raise RuntimeError("Native collision005 patch site changed: " + before[:90])
    return text.replace(before, after, 1)


def apply_swept_index_patch(rapier_source: Path, reports: Path, dimension: str):
    """Replace only exhaustive hit-gap-all discovery with a phase-local BVH.

    Requires the exact authenticated predecessor pair and activation patches.
    Geometry, filters, cast predicates, tolerances and candidate order remain.
    """
    sweep_path = rapier_source / "src/dynamics/ccd/sweeps.rs"
    ccd_path = rapier_source / "src/dynamics/ccd/ccd_solver.rs"
    sweep_original, ccd_original = sweep_path.read_bytes(), ccd_path.read_bytes()
    if hashlib.sha256(sweep_original).hexdigest() != HIT_GAP_SWEEPS_SHA256:
        raise RuntimeError("Expected exact predecessor hit-gap sweep source")
    if hashlib.sha256(ccd_original).hexdigest() != ALL_ENABLED_CCD_SHA256:
        raise RuntimeError("Expected exact predecessor all-enabled CCD source")
    sweep = sweep_original.decode()
    ccd = ccd_original.decode()
    sweep = _replace_once(sweep,
        "    targets: CcdTargets,\n    dispatcher: &dyn QueryDispatcher,",
        "    targets: CcdTargets,\n    relative_targets: Option<&EntropySweptBoundsIndex>,\n    dispatcher: &dyn QueryDispatcher,")
    sweep = _replace_once(sweep,
        "        if let Some(hit_fraction) = entropy_relative_convex_bullet_fraction(\n"
        "            handle, *ch1, &fast, &start, &end, bodies, colliders, hooks, dispatcher,\n"
        "            dt, linear_slop, fraction, pseudo_mode,\n"
        "        ) {\n            fraction = hit_fraction;\n        }",
        "        if let Some(relative_targets) = relative_targets {\n"
        "            if let Some(hit_fraction) = entropy_relative_convex_bullet_fraction(\n"
        "                handle, *ch1, &fast, &start, &end, bodies, colliders, hooks, dispatcher,\n"
        "                dt, linear_slop, fraction, pseudo_mode, relative_targets,\n"
        "            ) {\n                fraction = hit_fraction;\n            }\n        }")
    sweep = _replace_once(sweep, "    mode: PseudoHitMode,\n) -> Option<Real> {",
        "    mode: PseudoHitMode,\n    relative_targets: &EntropySweptBoundsIndex,\n) -> Option<Real> {")
    sweep = _replace_once(sweep,
        "    // Deliberately local enumeration: no swept boxes are written to the shared\n"
        "    // broad phase. This is a bounded O(bullets * colliders) experiment.\n"
        "    for (ch2, co2) in colliders.iter_enabled() {",
        "    // Phase-local swept BVH, sorted in the original exhaustive order.\n"
        "    for ch2 in relative_targets.query(origin_bounds) {\n"
        "        let co2 = &colliders[ch2];")
    marker = "/// Fake hook that simply detects if hooks are enabled during CCD."
    fragments = [(FRAGMENTS / name).read_text(encoding="utf-8") for name in
                 ("swept_bounds_index.rs.inc", "collect_swept_targets.rs.inc")]
    sweep = _replace_once(sweep, marker, "\n".join(fragments) + "\n" + marker)
    ccd = _replace_once(ccd,
        "    is_bullet, map_bodies_parallel, sweep_fast_body,",
        "    is_bullet, map_bodies_parallel, sweep_fast_body, entropy_collect_relative_targets,")
    ccd = _replace_once(ccd,
        "        let fractions = map_bodies_parallel(&fast_bodies, hooks, |handle, hooks| {",
        "        let relative_targets = fast_bodies.iter().any(|h| is_bullet(&bodies[*h])).then(||\n"
        "            entropy_collect_relative_targets(\n"
        "                bodies, colliders, dt, linear_slop, PseudoHitMode::Ignore,\n"
        "            )\n"
        "        );\n"
        "        let fractions = map_bodies_parallel(&fast_bodies, hooks, |handle, hooks| {")
    ccd = _replace_once(ccd,
        "                CcdTargets::FullBvh(bvh),\n                dispatcher,",
        "                CcdTargets::FullBvh(bvh),\n                relative_targets.as_ref(),\n                dispatcher,")
    ccd = _replace_once(ccd,
        "                    targets,\n                    dispatcher,",
        "                    targets,\n                    None,\n                    dispatcher,")
    ccd = _replace_once(ccd,
        "        if !bullets.is_empty() {\n            let bullet_results = {",
        "        if !bullets.is_empty() {\n"
        "            let relative_targets = entropy_collect_relative_targets(\n"
        "                bodies, colliders, dt, linear_slop, PseudoHitMode::Record,\n"
        "            );\n            let bullet_results = {")
    ccd = _replace_once(ccd,
        "                        CcdTargets::FullBvh(bvh),\n                        dispatcher,",
        "                        CcdTargets::FullBvh(bvh),\n                        Some(&relative_targets),\n                        dispatcher,")
    rows = [_record_patch(sweep_path, sweep_original, sweep.encode(), reports, "rapier" + dimension + "-swept-index"),
            _record_patch(ccd_path, ccd_original, ccd.encode(), reports, "rapier" + dimension + "-swept-index-phase")]
    return {"mode": "relative-swept-bvh-005", "source_files": rows,
            "query_order": "original enabled-collider iteration order",
            "persistent_broadphase_mutation": False, "disposition": "EXPERIMENTAL_HOLD"}

"""Invalidate truly empty native contact caches after actual internal CCD truncation.

Experimental donor A. This changes no CCD query, motion fraction, solver tolerance,
body state, contact point, or impulse. A transient, generation-aware body list
connects the internal clamp to the next ordinary narrow-phase update. Active and
inactive-but-populated manifolds retain their existing cache and warm starts.
"""
from __future__ import annotations

import argparse
import difflib
import hashlib
import json
from pathlib import Path
import tomllib


INPUTS = {
    "src/dynamics/ccd/ccd_solver.rs": {
        "879c85434f817e0c6ac9edf42a8d1d282db6a6cd64b75cd573781c8d44e5d171": "D047 with authenticated d52 spin transport",
        "a350842c39aedc75513616b6ae329ea7b21cd91d1f2e97bdfdfa9cb14ed7e4c1": "Rejected79 diagnostic input with the identical d52 spin transport",
    },
    "src/pipeline/physics_pipeline/substep.rs": {
        "1a73b61361a8c7a3908bdee9b54669b156ea592e3a25dc7b2a01cbf216c06cc0": "Common authenticated D047/rejected79 pipeline",
    },
    "src/geometry/narrow_phase/queries.rs": {
        "a7ced84103efd197d6b7c97f849afd6d4de521e265e1c9dcd2992b37130e2b50": "Common authenticated D047/rejected79 narrow-phase accessors",
    },
}


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def replace_one(text: str, old: str, new: str) -> str:
    if text.count(old) != 1:
        raise ValueError("Native CCD empty-cache source anchor is not unique: " + old[:90])
    return text.replace(old, new, 1)


def patch_ccd(text: str) -> str:
    spin_start = text.index('                #[cfg(feature = "dim3")]\n', text.index("fn apply_clamps"))
    spin_end = text.index("                rb.pos.next_position = clamped_pose;", spin_start)
    spin_block = text[spin_start:spin_end]
    text = replace_one(text,
        "use crate::dynamics::{IntegrationParameters, IslandManager, RigidBodySet, SoftBodySet};",
        "use crate::dynamics::{IntegrationParameters, IslandManager, RigidBodyHandle, RigidBodySet, SoftBodySet};")
    text = replace_one(text,
        "    fixed_targets_cache: Option<FixedTargetsCache>,\n}",
        """    fixed_targets_cache: Option<FixedTargetsCache>,
    /// Actual internal truncations in the current solve only. Never serialized:
    /// the pipeline consumes these generation-bearing handles before advancement.
    #[cfg_attr(feature = "serde-serialize", serde(skip))]
    motion_clamped_bodies: Vec<RigidBodyHandle>,
}""")
    text = replace_one(text,
        "    /// Updates the set of bodies that needs CCD to be resolved.",
        """    /// Consume internal-clamp events exactly once, before the next contact update.
    pub(crate) fn take_motion_clamped_bodies(&mut self) -> Vec<RigidBodyHandle> {
        core::mem::take(&mut self.motion_clamped_bodies)
    }

    /// Updates the set of bodies that needs CCD to be resolved.""")
    text = replace_one(text,
        "    ) {\n        let dt = params.dt;\n        let linear_slop = params.allowed_linear_error();",
        "    ) {\n        self.motion_clamped_bodies.clear();\n        let dt = params.dt;\n        let linear_slop = params.allowed_linear_error();")
    text = replace_one(text, "        Self::apply_clamps(bodies, &all_results);",
        "        Self::apply_clamps(bodies, &all_results, &mut self.motion_clamped_bodies);")
    text = replace_one(text, "            Self::apply_clamps(bodies, &bullet_results);",
        "            Self::apply_clamps(bodies, &bullet_results, &mut self.motion_clamped_bodies);")
    text = replace_one(text,
        "    fn apply_clamps(bodies: &mut RigidBodySet, results: &[BodyContinuousResult]) {",
        """    fn apply_clamps(
        bodies: &mut RigidBodySet,
        results: &[BodyContinuousResult],
        motion_clamped_bodies: &mut Vec<RigidBodyHandle>,
    ) {""")
    text = replace_one(text,
        "                let clamped_pose = sweep.transform_at(result.fraction);",
        """                let clamped_pose = sweep.transform_at(result.fraction);
                // Compare against the unconstrained prediction, not the current
                // pose: a zero-fraction hold can leave the current pose unchanged
                // while invalidating an earlier empty-contact prediction.
                if rb.is_dynamic() && clamped_pose != rb.pos.next_position {
                    motion_clamped_bodies.push(result.handle);
                }""")
    if text.count(spin_block) != 1:
        raise ValueError("Authenticated retained-spin transport was altered")
    return text


def patch_pipeline(text: str) -> str:
    old = "        narrow_phase: &NarrowPhase,\n        ccd_solver: &mut CCDSolver,"
    text = replace_one(text, old,
        "        narrow_phase: &mut NarrowPhase,\n        ccd_solver: &mut CCDSolver,")
    return replace_one(text,
        "        self.counters.ccd.toi_computation_time.pause();",
        """        // The sweep's immutable query borrows are finished. Invalidate only
        // genuinely empty caches incident to this solve's actual pose clamps;
        // ordinary narrow-phase detection then regenerates contact geometry.
        let clamped_bodies = ccd_solver.take_motion_clamped_bodies();
        narrow_phase.invalidate_empty_caches_after_ccd(bodies, &clamped_bodies);
        self.counters.ccd.toi_computation_time.pause();""")


def patch_queries(text: str) -> str:
    text = replace_one(text,
        "//! Read-only accessors and iterators over the narrow-phase's contact and\n//! intersection pairs and their interaction graphs.",
        "//! Accessors, iterators and internal cache invalidation for the narrow-phase's\n//! contact and intersection pairs and their interaction graphs.")
    text = replace_one(text, "use super::NarrowPhase;",
        "use super::NarrowPhase;\nuse crate::alloc_prelude::*;\nuse crate::dynamics::{RigidBodyHandle, RigidBodySet};")
    return replace_one(text, "impl NarrowPhase {", """impl NarrowPhase {
    /// An internal CCD pose truncation can end inside the prediction shell of
    /// an earlier empty query. Reusing that empty query can prevent the normal
    /// narrow phase from admitting a contact while CCD repeatedly holds motion.
    /// This event invalidates only truly empty caches, never populated contacts.
    pub(crate) fn invalidate_empty_caches_after_ccd(
        &mut self,
        bodies: &RigidBodySet,
        clamped_bodies: &[RigidBodyHandle],
    ) {
        let mut pairs = Vec::new();
        for &handle in clamped_bodies {
            // Generation-aware lookup also fences retired/recycled body handles.
            let Some(body) = bodies.get(handle) else { continue };
            for &collider in body.colliders() {
                pairs.extend(self.contact_pairs_with(collider)
                    .map(|pair| (pair.collider1, pair.collider2)));
            }
        }
        pairs.sort_unstable_by_key(|(a, b)| (a.into_raw_parts(), b.into_raw_parts()));
        pairs.dedup();
        for (collider1, collider2) in pairs {
            let Some(pair) = self.contact_pair_mut(collider1, collider2) else { continue };
            let Some(rigid) = pair.rigid_mut() else { continue };
            if !rigid.has_any_active_contact()
                && rigid.manifolds.iter().all(|manifold| manifold.points.is_empty())
                && rigid.solver_manifolds().iter().all(|manifold| manifold.points.is_empty())
            {
                // Preserve manifolds/workspaces/anchors/colors and all impulses.
                // None requests a full ordinary pair update at the next detection.
                rigid.recycle_state = None;
            }
        }
    }
""")


def apply_ccd_empty_cache_invalidation(crate_root: Path, reports: Path | None = None) -> dict:
    crate_root = Path(crate_root).resolve()
    package = tomllib.loads((crate_root / "Cargo.toml").read_text())["package"]["name"]
    if package == "rapier2d":
        return {"correction": "internal-ccd-empty-cache-v1", "applied": False,
                "reason": "This independently scoped donor leaves all 2D source unchanged"}
    if package != "rapier3d":
        raise ValueError("Internal CCD empty-cache donor supports only the pinned Rapier crates")
    patchers = [patch_ccd, patch_pipeline, patch_queries]
    prepared = []
    for (relative, allowed), patcher in zip(INPUTS.items(), patchers):
        path = crate_root / relative
        before = path.read_bytes()
        before_sha = digest(before)
        if before_sha not in allowed:
            raise ValueError("Unreviewed CCD empty-cache input " + relative + ": " + before_sha)
        after = patcher(before.decode()).encode()
        patch = "".join(difflib.unified_diff(before.decode().splitlines(True), after.decode().splitlines(True),
                                            "a/" + relative, "b/" + relative)).encode()
        prepared.append((relative, path, before, after, patch, {
            "path": relative, "input": allowed[before_sha], "original_sha256": before_sha,
            "modified_sha256": digest(after), "patch_sha256": digest(patch)}))
    result = {
        "correction": "internal-ccd-empty-cache-v1", "applied": True,
        "status": "SOURCE_NOT_SELECTED_REQUIRES_NATIVE_AND_APPLICATION_QUALIFICATION",
        "tool_sha256": digest(Path(__file__).read_bytes()), "files": [item[5] for item in prepared],
        "trigger": "Dynamic body's actual internal CCD truncation relative to predicted next pose; includes a zero-fraction hold",
        "eligibility": "Incident rigid pair with no active solver contacts and zero geometric points in current raw and solver manifolds",
        "lifecycle": "Transient generation-bearing handles, cleared each solve, consumed before advancement, never serialized",
        "preserved": ["d52 retained-spin transport", "public solve_continuous API", "CCD queries/fractions/budget",
                      "body state and authored transforms", "all 2D sources", "active contacts", "inactive populated contacts",
                      "contact points, workspaces, anchors, colors and impulses", "ordinary non-clamped paths", "all thresholds and fixtures"],
    }
    # Validate every predecessor and transformation before changing any source.
    if reports is not None:
        reports = Path(reports)
        reports.mkdir(parents=True, exist_ok=True)
        for relative, _, before, after, patch, _ in prepared:
            stem = relative.replace("/", "__").removesuffix(".rs")
            (reports / (stem + ".original.rs")).write_bytes(before)
            (reports / (stem + ".modified.rs")).write_bytes(after)
            (reports / (stem + ".patch")).write_bytes(patch)
        (reports / "ccd-empty-cache-source.json").write_text(json.dumps(result, indent=2) + "\n")
    for _, path, _, after, _, _ in prepared:
        path.write_bytes(after)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--crate", required=True, type=Path)
    parser.add_argument("--reports", type=Path)
    arguments = parser.parse_args()
    print(json.dumps(apply_ccd_empty_cache_invalidation(arguments.crate, arguments.reports), indent=2))

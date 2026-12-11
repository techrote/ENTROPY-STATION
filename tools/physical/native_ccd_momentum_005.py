"""Authenticated, independently selectable retained-spin transport at native CCD clamps.

This experimental correction is dormant unless explicitly applied to an isolated
state-v1/state-v2 Rapier3D source. It never changes collision queries, thresholds,
authored transforms, principal mass/inertia, or any pair-wide conservation target.
"""
from __future__ import annotations

import argparse
import difflib
import hashlib
import json
from pathlib import Path
import tomllib


INPUTS = {
    "1bcd67ad1fff613b25444083d6f13b7fcf32a1951217bee409b369bbe13d5225": "D021 capsule-BVH CCD solver",
    "80fb68dbdda1aed1c1c8592014aa9fdd1897d058109cfdf397ca8c9fd43b51cb": "Authenticated continuation observer CCD solver",
}
ANCHOR = "                rb.pos.next_position = sweep.transform_at(result.fraction);"
TRANSPORT = '''                let clamped_pose = sweep.transform_at(result.fraction);
                #[cfg(feature = "dim3")]
                if let Some(mut state) = rb.angular_momentum {
                    // Internal post-solve CCD truncation changes the inertia
                    // frame without applying a torque. Retain this body's world
                    // spin momentum and publish omega at the clamped frame.
                    // Authored pose changes still follow normal invalidation.
                    if rb.is_dynamic() && rb.forces.gyroscopic_forces_enabled
                        && rb.is_rotation_locked() == [false; 3]
                        && state.principal.min_element() > 0.0
                        && clamped_pose.rotation != state.rotation
                        && state.rotation == rb.pos.next_position.rotation
                        && state.angular == rb.vels.angvel
                        && state.principal == rb.mprops.local_mprops.principal_inertia()
                        && state.frame == rb.mprops.local_mprops.principal_inertia_local_frame
                    {
                        use crate::dynamics::rigid_body::{angular_inertia_f64, angular_vector_real};
                        let inertia = angular_inertia_f64(clamped_pose.rotation * state.frame, state.principal);
                        if let Some(inverse) = inertia.try_inverse() {
                            rb.vels.angvel = angular_vector_real(inverse * state.world);
                            state.angular = rb.vels.angvel;
                            state.rotation = clamped_pose.rotation;
                            rb.angular_momentum = Some(state);
                        }
                    }
                }
                rb.pos.next_position = clamped_pose;'''


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def apply_ccd_momentum_transport(crate_root: Path, reports: Path | None = None) -> dict:
    crate_root = Path(crate_root).resolve()
    package = tomllib.loads((crate_root / "Cargo.toml").read_text())["package"]["name"]
    if package == "rapier2d":
        return {"correction": "internal-ccd-spin-transport-v1", "applied": False,
                "reason": "Planar inertia is independent of rotation; 2D source remains unchanged"}
    if package != "rapier3d":
        raise ValueError("Retained-spin CCD transport supports only the pinned Rapier crates")
    rigid = (crate_root / "src/dynamics/rigid_body.rs").read_text()
    if "pub(crate) angular_momentum: Option<AngularMomentumState>" not in rigid or "pub(crate) fn angular_inertia_f64" not in rigid:
        raise ValueError("CCD spin transport requires authenticated native angular-state support")
    path = crate_root / "src/dynamics/ccd/ccd_solver.rs"
    before = path.read_bytes()
    before_sha = digest(before)
    if before_sha not in INPUTS:
        raise ValueError("Unreviewed CCD input source for spin transport: " + before_sha)
    text = before.decode()
    if text.count(ANCHOR) != 1:
        raise ValueError("CCD pose clamp is not unique")
    text = text.replace(ANCHOR, TRANSPORT)
    replacements = {
        "/// and `next_position` is clamped to the earliest impact — velocities untouched, no re-solve; the":
            "/// and `next_position` is clamped to the earliest impact. Retained world spin is transported\n/// to the clamped inertia frame without a new impact impulse or re-solve; the",
        "    /// already clamped) body; velocities are never modified. Sensor":
            "    /// already clamped) body. Linear velocity is unchanged; retained spin momentum\n    /// is transported to the clamped orientation. Sensor",
        "    /// fraction. Pose only — velocities are preserved.":
            "    /// fraction. Preserve retained world spin across this internal inertia-frame change.",
    }
    for old, new in replacements.items():
        if text.count(old) != 1:
            raise ValueError("CCD contract documentation does not uniquely match")
        text = text.replace(old, new)
    after = text.encode()
    patch = "".join(difflib.unified_diff(before.decode().splitlines(True), text.splitlines(True),
                                       "a/src/dynamics/ccd/ccd_solver.rs", "b/src/dynamics/ccd/ccd_solver.rs")).encode()
    result = {"correction": "internal-ccd-spin-transport-v1", "applied": True,
              "source": "src/dynamics/ccd/ccd_solver.rs", "input": INPUTS[before_sha],
              "original_sha256": before_sha, "modified_sha256": digest(after), "patch_sha256": digest(patch),
              "tool_sha256": digest(Path(__file__).read_bytes()),
              "scope": "Internal dynamic changed-orientation CCD clamp only; validated per-body retained spin, no pair or orbital residual repair",
              "authored_state_semantics_changed": False, "linear_velocity_changed": False,
              "collision_fraction_or_queries_changed": False, "selected_backend_changed": False}
    if reports is not None:
        reports = Path(reports)
        reports.mkdir(parents=True, exist_ok=True)
        (reports / "rapier3d-ccd-spin-transport.original.rs").write_bytes(before)
        (reports / "rapier3d-ccd-spin-transport.modified.rs").write_bytes(after)
        (reports / "rapier3d-ccd-spin-transport.patch").write_bytes(patch)
        (reports / "ccd-spin-transport-source.json").write_text(json.dumps(result, indent=2) + "\n")
    path.write_bytes(after)
    return result


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--crate", type=Path, required=True)
    p.add_argument("--reports", type=Path)
    args = p.parse_args()
    print(json.dumps(apply_ccd_momentum_transport(args.crate, args.reports), indent=2))

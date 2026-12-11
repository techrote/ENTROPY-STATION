"""Independently selectable cooperative native deferred-BVH join correction."""
from __future__ import annotations
import hashlib
from pathlib import Path

from native_collision_005 import FRAGMENTS, ROOT, _record_patch, _replace_once

PIPELINE_SOURCE = "src/pipeline/physics_pipeline/mod.rs"
PIPELINE_SHA256 = "31e0c921654bb7b7156011e53af869aa3774bb003ce64cf638ba452da22b30a4"


def apply_cooperative_bvh_join(source: Path, reports: Path, dimension: str):
    path = source / PIPELINE_SOURCE
    original = path.read_bytes()
    if hashlib.sha256(original).hexdigest() != PIPELINE_SHA256:
        raise RuntimeError("Cooperative join requires exact Rapier 0.36.1 pipeline source")
    fragment = FRAGMENTS / "cooperative_bvh_join.rs.inc"
    modified = _replace_once(original.decode(),
        '            let task = rx.recv().expect("the deferred BVH optimization task died");\n',
        fragment.read_text(encoding="utf-8"))
    row = _record_patch(path, original, modified.encode(), reports, "rapier" + dimension + "-cooperative-bvh-join")
    row.update(fragment_sha256=hashlib.sha256(fragment.read_bytes()).hexdigest(),
        policy="execute queued Rayon work while awaiting the existing deferred optimizer at its original join point",
        optimization_disabled=False, physical_solver_changed=False, disposition="EXPERIMENTAL_HOLD")
    return row


def install_join_regression(source: Path, reports: Path, dimension: str):
    """Append only a cfg(test) module that calls the actual private native join."""
    path = source / PIPELINE_SOURCE
    original = path.read_bytes()
    addition = '\n#[cfg(all(test, feature = "parallel"))]\nmod entropy_bvh_join_005_test;\n'
    if "mod entropy_bvh_join_005_test;" in original.decode():
        raise RuntimeError("Join regression already installed")
    test_source = ROOT / "tools/physical/native_bvh_join_005_test.rs"
    destination = path.parent / "entropy_bvh_join_005_test.rs"
    destination.write_bytes(test_source.read_bytes())
    row = _record_patch(path, original, original + addition.encode(), reports,
        "rapier" + dimension + "-cooperative-join-test-install")
    row["test_source_sha256"] = hashlib.sha256(test_source.read_bytes()).hexdigest()
    row["production_behavior_changed"] = False
    (reports / ("rapier" + dimension + "-cooperative-join-test.rs")).write_bytes(test_source.read_bytes())
    return row

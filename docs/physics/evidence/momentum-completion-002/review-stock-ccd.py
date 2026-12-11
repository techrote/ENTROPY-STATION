"""Read-only causal comparison of the preserved, unchanged original native traces."""
from __future__ import annotations

import gzip
import hashlib
import json
import math
from pathlib import Path


ROOT = Path(__file__).resolve().parent
CASES = ("utility_60hz_head_on", "cutter_60hz_head_on", "cutter_240hz_head_on")


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def norm(value):
    return math.sqrt(sum(x * x for x in value)) if isinstance(value, list) else abs(value)


def read_control(name: str) -> tuple[dict, dict]:
    root = ROOT / name
    build = json.loads((root / "momentum-build.json").read_text())
    path = root / "trajectories.jsonl.gz"
    text = gzip.decompress(path.read_bytes()).decode()
    rows = [json.loads(line.split(" ", 1)[1]) for line in text.splitlines()
            if line.startswith("ES_NATIVE_MOMENTUM ")]
    assert len(rows) == 20
    result = {
        "build_receipt": {"path": name + "/momentum-build.json",
                          "sha256": digest(root / "momentum-build.json")},
        "raw_trace": {"path": name + "/trajectories.jsonl.gz", "sha256": digest(path)},
        "executable_sha256": build["executable_sha256"],
        "probe_source_sha256": build["original_probe_sha256"],
        "mode": build["mode"], "ccd_mode": build["ccd_mode"], "cases": [],
    }
    for name in CASES:
        case = next(row for row in rows if row["case"] == name)
        ts = case["trajectory"]
        assert len(ts) == case["samples"] and case["angular_momentum_limit_kg_m2_s"] == 0.001
        initial = ts[0]["angular_momentum_physical_f64_kg_m2_s"]
        active = [t for t in ts if t["contacts"].get("active")]
        bad = [t for t in ts if math.dist(t["angular_momentum_physical_f64_kg_m2_s"], initial) > 0.001]
        tail = [t for t in ts if t["tick"] > active[-1]["tick"]]
        result["cases"].append({
            "case": name, "samples": len(ts), "angular_limit_kg_m2_s": 0.001,
            "phases": sorted(set(t["sample_phase"] for t in ts)),
            "active_contact_tick_interval": [active[0]["tick"], active[-1]["tick"]],
            "first_physical_H_failure_tick": bad[0]["tick"] if bad else None,
            "ccd_active_at_first_failure": [bad[0][k]["ccd_active"] for k in ("a", "b")] if bad else None,
            "peak_native_pose_com_disagreement_m": max(norm(t[k]["native_pose_com_disagreement_m"])
                                                       for t in ts for k in ("a", "b")),
            "peak_pair_P_change_kg_m_s": max(math.dist(t["linear_momentum_kg_m_s"], ts[0]["linear_momentum_kg_m_s"]) for t in ts),
            "peak_physical_H_change_kg_m2_s": max(math.dist(t["angular_momentum_physical_f64_kg_m2_s"], initial) for t in ts),
            "peak_effective_H_change_kg_m2_s": max(math.dist(t["angular_momentum_native_effective_kg_m2_s"], ts[0]["angular_momentum_native_effective_kg_m2_s"]) for t in ts),
            "peak_H_projection_disagreement_kg_m2_s": max(norm(t["physical_native_angular_disagreement_kg_m2_s"]) for t in ts),
            "after_contact_physical_H_variation_kg_m2_s": max(math.dist(t["angular_momentum_physical_f64_kg_m2_s"], tail[0]["angular_momentum_physical_f64_kg_m2_s"]) for t in tail),
        })
    return build, result


def main() -> None:
    stock, stock_result = read_control("state-joints-v2-stock120")
    prior, prior_result = read_control("state-joints-v2-original120")
    changed = sorted(k for k in stock["native_source_files"].keys() | prior["native_source_files"].keys()
                     if stock["native_source_files"].get(k) != prior["native_source_files"].get(k))
    assert changed == ["src/dynamics/ccd/ccd_solver.rs", "src/dynamics/ccd/sweeps.rs",
                       "src/pipeline/physics_pipeline/substep.rs"]
    assert stock["probe_feature_union"] == prior["probe_feature_union"]
    assert stock["original_probe_sha256"] == prior["original_probe_sha256"]
    result = {
        "schema_version": 1,
        "scope": "Read-only analysis of already-published original native controls; no new application qualification",
        "source_comparison": {"only_native_source_differences": changed, "feature_unions_equal": True,
                              "immutable_probe_equal": True},
        "controls": [stock_result, prior_result],
        "observations": [
            "All compared samples are synchronized after a completed native pipeline step. Native COM and pose-reconstructed COM agree exactly in these three fixtures.",
            "The stock-CCD physical H breaches begin during active contacts with both CCD-active flags false, after contact begins one public step later than in the prior-CCD control. Pair P changes remain exactly zero in these fixtures.",
            "Both physical-inertia and native-effective-inertia H exceed the original bound in stock CCD. A native-effective accessor discrepancy alone cannot explain those failures.",
            "Post-contact H projection varies. These unchanged logs do not expose private momentum caches or per-substep lever arms and therefore do not distinguish all accumulation error from output projection/rounding.",
        ],
        "source_review": [
            "Finite unconstrained dynamic contacts refresh both impulse arms from one common world point and the same gathered solver poses in the unchanged contact momentum patch.",
            "State-v2 preserves separate per-body momentum coordinates; constraints and caps are folded from actual solver velocity increments. No pair-wide angular residual redistribution exists.",
            "Pose, velocity, mass or COM invalidation reconstructs each body's retained state. CCD-specific truncation is not established as the cause by these traces; a changed contact history is established.",
        ],
        "decision": "Retain all six unexpected stock checks as adverse. Qualify the final composed exact source with unchanged original populations; do not relax tolerances or normalize reported residuals.",
    }
    (ROOT / "stock-ccd-causal-review.json").write_text(json.dumps(result, indent=2) + "\n")


if __name__ == "__main__":
    main()

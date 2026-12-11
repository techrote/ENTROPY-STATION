"""Read exact native momentum artifacts; does not rebuild or step physics."""
from __future__ import annotations
import hashlib, io, json, math, os, zipfile
from pathlib import Path
from inspect_native_artifacts import download_artifact

ARTIFACT = 16481612344
DIGEST = "4a4aade4e206355023a9de2eb2d650f0d96683da3bac379924987f09f362d75c"
SOURCE = "c139cd8dafd453d363ff29e7ba10b030de8a3fa1"


def main():
    raw = download_artifact(ARTIFACT, DIGEST)
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        def read(name):
            candidates = [name] if name in archive.namelist() else [p for p in archive.namelist() if p.endswith("/" + name)]
            if len(candidates) != 1:
                raise RuntimeError("Missing/ambiguous evidence: " + name)
            info = archive.getinfo(candidates[0])
            if info.file_size > 16 * 1024 * 1024:
                raise RuntimeError("Oversized evidence member")
            content = archive.read(info)
            return json.loads(content), hashlib.sha256(content).hexdigest()
        build, build_digest = read("native-momentum-build.json")
        qualification, qualification_digest = read("native-momentum-qualification.json")
        if build["source"]["commit"] != SOURCE or build["status"] != "BUILT_NOT_PHYSICS_QUALIFIED":
            raise RuntimeError("Wrong native source/build")
        if qualification["status"] != "ADVERSE_FAIL" or qualification["run"]["returncode"] != 1:
            raise RuntimeError("Expected retained adverse disposition")
        result = {
            "schema_version": 1, "artifact_id": ARTIFACT, "artifact_sha256": DIGEST,
            "source": build["source"], "native_build_sha256": build_digest,
            "qualification_sha256": qualification_digest,
            "build_receipt": {k: v for k, v in build.items() if k not in ("commands", "registry_packages")},
            "authenticated_registry_packages": build["registry_packages"],
            "status": qualification["status"], "checks": qualification["checks"],
            "failed_checks": qualification["failed_checks"],
            "failed_scenarios": qualification["failed_scenarios"], "scenarios": [],
        }
        for summary in qualification["scenarios"]:
            scenario, digest = read("scenarios/" + summary["case"] + ".json")
            samples = scenario["trajectory"]
            if len(samples) != scenario["samples"]:
                raise RuntimeError("Truncated trajectory")
            expected_gyro = not scenario["case"].endswith("_gyro_off")
            flags = sorted({s[body]["gyroscopic_forces_enabled"] for s in samples for body in ("a", "b")})
            if flags != [expected_gyro]:
                raise RuntimeError("Actual gyro flags do not match the declared scenario")
            peak = max(range(len(samples)), key=lambda i: math.dist(
                samples[i]["angular_momentum_physical_f64_kg_m2_s"],
                scenario["initial_physical_angular_momentum_kg_m2_s"]))
            indices = sorted({0, 1, 2, peak, len(samples)-1})
            body_keys = ("position_m", "orientation_basis_columns", "linear_velocity_m_s",
                         "angular_velocity_rad_s", "mass_kg", "com_world_m",
                         "com_world_reconstructed_from_pose_m", "com_local_m",
                         "principal_inertia_kg_m2", "gyroscopic_forces_enabled", "ccd_active")
            selected = []
            for i in indices:
                sample = samples[i]
                selected.append({**{k: v for k, v in sample.items() if k not in ("a", "b")},
                    "a": {k: sample["a"][k] for k in body_keys},
                    "b": {k: sample["b"][k] for k in body_keys}})
            result["scenarios"].append({
                "case": scenario["case"], "scenario_file_sha256": digest,
                "sample_count": len(samples), "observed_gyro_flags": flags,
                "maximum_pose_native_com_disagreement_m": max(
                    s[body]["native_pose_com_disagreement_m"] for s in samples for body in ("a", "b")),
                "maximum_physical_native_H_disagreement_kg_m2_s": max(
                    s["physical_native_angular_disagreement_kg_m2_s"] for s in samples),
                "peak_H_tick": samples[peak]["tick"], "selected_samples": selected,
            })
        output = Path(os.environ["RUNNER_TEMP"]) / "native-momentum-evidence"
        output.mkdir(parents=True, exist_ok=True)
        (output / "native-momentum-state-review.json").write_text(
            json.dumps(result, indent=2, allow_nan=False) + "\n", encoding="utf-8")
        print("ES_NATIVE_MOMENTUM_EVIDENCE " + json.dumps(result, separators=(",", ":"), allow_nan=False), flush=True)


if __name__ == "__main__":
    main()

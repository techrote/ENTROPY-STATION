"""Verify full-history ES006 frame ledgers and recompute distributions from raw samples."""
from __future__ import annotations
import argparse
import csv
import hashlib
import json
import math
from pathlib import Path
import statistics


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def distribution(values: list[float]) -> dict:
    if not values:
        return {"samples": 0, "available": False}
    ordered = sorted(values)
    def quantile(fraction):
        position = (len(ordered) - 1) * fraction
        left = math.floor(position)
        right = math.ceil(position)
        return ordered[left] + (ordered[right] - ordered[left]) * (position - left)
    return {"available": True, "samples": len(values), "mean_ms": statistics.fmean(values),
            "p50_ms": quantile(.5), "p95_ms": quantile(.95), "p99_ms": quantile(.99),
            "maximum_ms": max(values), "mean_fps_from_intervals": len(values) * 1000 / sum(values),
            "over_16_667_ms": sum(v > 1000 / 60 for v in values),
            "over_50_ms": sum(v > 50 for v in values), "over_100_ms": sum(v > 100 for v in values),
            "quantile_method": "linear interpolation over sorted complete raw samples"}


def analyze(index_path: Path) -> dict:
    index = json.loads(index_path.read_text(encoding="utf-8"))
    directory = index_path.parent
    errors = list(index.get("errors", []))
    rows = []
    seen_paths = set()
    serial = 0
    for chunk in index.get("chunks", []):
        name = chunk["path"]
        path = (directory / name).resolve()
        if not path.is_relative_to(directory.resolve()) or name in seen_paths:
            errors.append("Unsafe or repeated frame chunk")
            continue
        seen_paths.add(name)
        if not path.is_file() or digest(path) != chunk["sha256"]:
            errors.append("Frame chunk digest mismatch: " + name)
            continue
        payload = json.loads(path.read_text(encoding="utf-8"))
        if len(payload) != chunk["count"]:
            errors.append("Frame count mismatch: " + name)
        if payload and (payload[0]["serial"] != chunk["first_serial"] or payload[-1]["serial"] != chunk["last_serial"]):
            errors.append("Chunk boundary mismatch: " + name)
        for item in payload:
            if item.get("serial") != serial:
                errors.append(f"Frame continuity error at {serial}")
            serial += 1
            value = item.get("wall_frame_ms")
            if not isinstance(value, (int, float)) or not math.isfinite(value) or value <= 0:
                errors.append("Nonfinite or nonpositive frame interval")
            for key in ("gpu_ms", "render_cpu_plus_setup_ms"):
                optional = item.get(key)
                if optional is not None and (not isinstance(optional, (int, float)) or not math.isfinite(optional) or optional <= 0):
                    errors.append("Unavailable timings must be null, not zero/nonfinite")
            rows.append(item)
    if len(rows) != index.get("frames_recorded"):
        errors.append("Indexed frame total disagrees with retained full history")
    csv_path = directory / "frames.csv"
    if not csv_path.is_file() or digest(csv_path) != index.get("frame_csv_sha256"):
        errors.append("CSV digest mismatch")
    else:
        with csv_path.open(newline="", encoding="utf-8") as stream:
            csv_rows = list(csv.DictReader(stream))
        if len(csv_rows) != len(rows):
            errors.append("CSV and JSON frame counts disagree")
        for source, reference in zip(csv_rows, rows):
            if int(source["serial"]) != reference["serial"] or source["phase"] != reference["phase"] or source["environment_id"] != reference["environment_id"]:
                errors.append("CSV and JSON frame identity disagree")
                break
            if abs(float(source["wall_frame_ms"]) - reference["wall_frame_ms"]) > 1e-5:
                errors.append("CSV and JSON frame intervals disagree")
                break
    scenarios = []
    for number, scenario in enumerate(index.get("scenarios", [])):
        selected = [r for r in rows if r["scenario"] == number and r["phase"] == "sustained"]
        scenarios.append({"scenario": number, "environment_id": scenario["environment_id"], "quality": scenario["quality"],
                          "complete": scenario.get("completed", False), "wall_frame_ms": distribution([r["wall_frame_ms"] for r in selected]),
                          "viewport_gpu_ms": distribution([r["gpu_ms"] for r in selected if r["gpu_ms"] is not None]),
                          "viewport_render_cpu_plus_setup_ms": distribution([r["render_cpu_plus_setup_ms"] for r in selected if r["render_cpu_plus_setup_ms"] is not None])})
        if scenario.get("completed") and not selected:
            errors.append("Completed scenario has no actual sustained samples")
        capture = scenario.get("capture")
        if capture:
            path = directory / capture["path"]
            if not path.is_file() or digest(path) != capture["sha256"]:
                errors.append("Capture digest mismatch")
    if not index.get("complete"):
        errors.append("Observation has no completed/partial checkpoint closure")
    result = {"schema_version": 1, "integrity_status": "PASS" if not errors else "FAIL", "errors": errors,
              "renderer": index.get("renderer", {}), "source_identity": index.get("source_identity", {}),
              "full_history_frames": len(rows), "cancelled": index.get("cancelled", False), "scenarios": scenarios,
              "all_phases_wall_frame_ms": distribution([r["wall_frame_ms"] for r in rows]),
              "phases": {phase: distribution([r["wall_frame_ms"] for r in rows if r["phase"] == phase]) for phase in sorted({r["phase"] for r in rows})},
              "hardware_acceptance": "OPEN_OWNER_MEASUREMENT_REQUIRED",
              "notes": ["Distributions are recomputed from complete raw rows, never averaged chunk percentiles.",
                        "Wall intervals include pacing and scheduling; they are not shader execution time.",
                        "Viewport timestamps do not measure total GPU utilisation, VRAM residency, or memory bandwidth.",
                        "Software renderer observations do not establish the owner's hardware FPS."]}
    (directory / "analysis.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    lines = ["# ES-006 frame observation", "", f"Integrity: **{result['integrity_status']}**. Adapter: `{result['renderer'].get('adapter', 'unknown')}`.",
             "", "Hardware acceptance remains open. These are measured frame intervals from the stated adapter.", "",
             "| Location | Quality | Frames | p50 ms | p95 ms | p99 ms | Mean FPS |", "|---|---|---:|---:|---:|---:|---:|"]
    for scenario in scenarios:
        metric = scenario["wall_frame_ms"]
        if metric["samples"]:
            lines.append(f"| {scenario['environment_id']} | {scenario['quality']} | {metric['samples']} | {metric['p50_ms']:.3f} | {metric['p95_ms']:.3f} | {metric['p99_ms']:.3f} | {metric['mean_fps_from_intervals']:.2f} |")
    lines += ["", "Transition, warmup and capture costs remain in the full raw history and separate phase distributions.", ""]
    (directory / "ANALYSIS.md").write_text("\n".join(lines), encoding="utf-8")
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", type=Path)
    args = parser.parse_args()
    paths = [args.path] if args.path.is_file() else sorted(args.path.rglob("benchmark_index.json"))
    if not paths:
        raise SystemExit("No benchmark index found")
    results = [analyze(path) for path in paths]
    print(json.dumps([{"index": str(path), "integrity": result["integrity_status"], "frames": result["full_history_frames"], "errors": result["errors"]} for path, result in zip(paths, results)]))
    return 0 if all(result["integrity_status"] == "PASS" for result in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())

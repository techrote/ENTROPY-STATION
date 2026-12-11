#!/usr/bin/env python3
"""Run the real benchmark orchestration headlessly, without claiming rendered FPS.

The fixture subclass only supplies a second catalogue entry when a checkout has
one environment and injects cancellation during an actual asynchronous handoff.
All renderer/controller/streaming/telemetry code is the integrated exhibition.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import pathlib
import re
import shutil
import subprocess
import sys
import time


ERROR = re.compile(r"(?:SCRIPT ERROR|SHADER ERROR|^ERROR:)", re.MULTILINE)
CHECKS: list[str] = []


def check(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)
    CHECKS.append(message)


def sha256(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def godot_path(path: pathlib.Path, project: pathlib.Path | None = None) -> str:
    """Use Godot resource paths in-project and portable forward slashes elsewhere."""
    resolved = path.resolve()
    if project is not None:
        try:
            return "res://" + resolved.relative_to(project.resolve()).as_posix()
        except ValueError:
            pass
    return resolved.as_posix()


def source_identity(project: pathlib.Path) -> dict:
    result = {"project": str(project)}
    for name, command in (
        ("source_commit", ["git", "rev-parse", "HEAD"]),
        ("source_tree", ["git", "rev-parse", "HEAD^{tree}"]),
        ("working_tree_status", ["git", "status", "--short", "--untracked-files=no"]),
    ):
        proc = subprocess.run(command, cwd=project, capture_output=True, text=True)
        result[name] = proc.stdout.strip() if proc.returncode == 0 else "UNAVAILABLE"
    return result


def validate_report(case: dict, expect_cancelled: bool, expect_sweep: bool = True) -> dict:
    directory = pathlib.Path(case["result"]["output_directory"])
    report = json.loads((directory / "observations.json").read_text())
    index = json.loads((directory / "benchmark_index.json").read_text())
    check(index["status"] == "HEADLESS_ORCHESTRATION_ONLY", "headless status is explicit")
    check(report["renderer"]["classification"] == "headless_functional", "dummy renderer is not hardware evidence")
    check(index["automatic_target_acceptance"] is False, "no target acceptance is invented")
    check(index["cancelled"] is expect_cancelled, "cancellation state is retained")
    check(index["transition_drained"] is True, "pending handoff is drained")
    check(index["actual_readback_size"] == [0, 0] and not index["readback_performed"], "headless has no rendered image dimensions")
    check(not list(directory.glob("*.png")), "headless exports no pretend screenshot")
    check(0 < report["retained_frames"] <= 36000, "retained sample memory is bounded")
    check(report["gpu_timestamp_samples"] == 0, "headless GPU timestamps are unavailable")
    samples = report["samples"]
    check(len(samples) == report["retained_frames"], "raw sample count matches summary")
    check(all(sample["gpu_ms"] is None for sample in samples), "missing GPU measurements remain null")
    check(all(sample["wall_frame_ms"] > 0 for sample in samples), "wall intervals are positive")
    check(all(a["sample_serial"] < b["sample_serial"] and a["timestamp_us"] < b["timestamp_us"]
              for a, b in zip(samples, samples[1:])), "sample serials and timestamps retain chronology")
    contexts = {entry["id"]: entry["context"] for entry in report["context_segments"]}
    check(all(sample["context_segment"] in contexts for sample in samples), "each frame retains its context")
    check(all(context.get("motion_source") == "benchmark_visual_fixture" for context in contexts.values()), "scripted actor stays labelled as a visual fixture")
    check(all(len(context.get("manifest_sha256", "")) == 64 for context in contexts.values()), "retained contexts identify exact manifests")
    with (directory / "frames.csv").open(newline="") as stream:
        rows = list(csv.DictReader(stream))
    check(len(rows) == len(samples), "CSV preserves every retained frame")
    check(all(row["gpu_ms"] == "" for row in rows), "CSV leaves unavailable GPU values empty")
    for segment in report["segments"]:
        values = sorted(sample["wall_frame_ms"] for sample in samples if sample["context_segment"] == segment["id"])
        check(len(values) == segment["frames"], "segment count matches raw membership")
        if values:
            for quantile, fraction in (("p50", .50), ("p95", .95), ("p99", .99)):
                expected = values[max(0, math.ceil(len(values) * fraction) - 1)]
                check(abs(segment["wall_frame_ms"][quantile] - expected) < 1e-9, "segment quantile matches raw nearest rank")
    archive_samples = []
    archive_contexts = []
    for chunk_entry in index["archive_chunks"]:
        chunk = json.loads((directory / chunk_entry["json"]).read_text())
        check(chunk_entry["write_succeeded"] and sha256(directory / chunk_entry["json"]) == chunk_entry["json_sha256"],
              "checkpoint JSON matches its recorded digest")
        check(sha256(directory / chunk_entry["csv"]) == chunk_entry["csv_sha256"], "checkpoint CSV matches its recorded digest")
        check(chunk["raw_range_complete"] and chunk["missing_frames"] == 0, "checkpoint retains its complete serial range")
        check(len(chunk["samples"]) <= 48, "test checkpoint stays within the reduced ring bound")
        archive_samples.extend(chunk["samples"])
        archive_contexts.extend(entry["context"] for entry in chunk["context_segments"])
    check(len(archive_samples) == report["samples_recorded"], "all raw history survives in archived chunks")
    check([sample["sample_serial"] for sample in archive_samples] == list(range(report["samples_recorded"])),
          "archive serial ranges have neither gaps nor duplicated frames")
    check(index["raw_history_complete_on_disk"] and index["archive_missing_frames"] == 0, "complete disk history is reported accurately")
    check(any(context.get("benchmark_phase") == "transition" for context in archive_contexts), "transition intervals survive the capture")
    check(any(context.get("benchmark_phase") == "capture_export" for context in archive_contexts), "checkpoint cost is retained and identified")
    check(any(context.get("benchmark_phase") == "initial_warmup" for context in archive_contexts), "warmup raw intervals remain explicitly attributed")
    check(any(context.get("benchmark_phase") == "capture_boundary" for context in archive_contexts), "capture boundary intervals remain explicitly attributed")
    if not expect_cancelled:
        check(any(context.get("benchmark_phase") == "transition_boundary" for context in archive_contexts), "quality and scene boundary intervals remain attributed")
    check(index["warmup_observation"]["observed_rendered_frames"] == 0, "headless warmup never claims rendered frames")
    check(all(item["observed_rendered_frames"] == 0 for item in index["boundary_observations"]), "headless boundaries never claim rendered frames")
    check(sum(item["frames"] for item in index["archive_phase_totals"].values()) == len(archive_samples), "phase totals cover every archived raw frame")

    streamer_samples = [index["streamer_shutdown_observation"]["after_transition_drain"]]
    for scene in index["scenario_receipts"]:
        streamer_samples.extend((scene["streamer_before"], scene["streamer_after"]))
        check(scene["streamer_before"]["observed_us"] <= scene["streamer_after"]["observed_us"],
              "streamer observations retain before/after order")
    for observed in streamer_samples:
        check(observed["available"] is True, "real exhibition streamer status is available")
        status = observed["status"]
        check(status["idle"] and not status["queued_latest"] and status["active_ticket"] == -1,
              "settled streamer has no active or queued environment")
        check(status["inflight_texture_requests"] == 0 and status["prepared_textures"] == 0 and
              status["prepared_rgba8_estimate_bytes"] == 0,
              "settled streamer releases prepared texture references and pending requests")
        check(0 <= status["high_water_requests"] <= status["max_concurrent_requests"] <= 8,
              "streamer observed high-water requests stay within the explicit concurrency bound")
    check(index["streamer_shutdown_observation"]["before_transition_drain"]["available"] is True,
          "shutdown records status before draining the transition")

    qualities = {context.get("quality") for context in archive_contexts}
    if not expect_cancelled:
        expected_qualities = {"full", "balanced", "performance"} if expect_sweep else {"balanced"}
        check(qualities == expected_qualities, "requested quality plan is recorded accurately")
        check(len(index["scenario_receipts"]) == len(index["scenarios"]), "all planned scenarios complete")
        check(all(scene["actual_dwell_s"] >= scene["scenario"]["dwell_s"] for scene in index["scenario_receipts"]),
              "checkpoint work does not shorten requested sustained dwell")
        check(report["ring_overwritten"] > 0, "fixture actually exercised cumulative ring overwrite")
        check(all(not scene["no_sustained_samples"] for scene in index["scenario_archive_coverage"]),
              "earlier scene coverage survives cumulative tail overwrite")
    else:
        check(len(index["scenario_receipts"]) < len(index["scenarios"]), "cancellation stops remaining dwell")
        check(index["source_identity"].get("fixture_cancelled_during_transition") is True,
              "cancellation was injected while a real handoff was pending")
    return {"output": str(directory), "frames": len(samples), "segments": len(report["segments"]),
            "scenarios": len(index["scenarios"]), "cancelled": index["cancelled"]}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=pathlib.Path, default=pathlib.Path(__file__).resolve().parents[2])
    parser.add_argument("--runner", type=pathlib.Path)
    parser.add_argument("--godot", default=shutil.which("godot") or "godot")
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    project = args.project.resolve()
    runner = (args.runner or project / "presentation/telemetry/exhibition_benchmark.gd").resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    check(runner.is_file(), "benchmark source exists")
    check((project / "scenes/laboratories/visual/exhibition.tscn").is_file(), "integrated exhibition exists")
    receipt = {"schema_version": 1, "evidence_kind": "headless_orchestration_only",
               "hardware_performance_acceptance": "NOT_CLAIMED", "source": source_identity(project),
               "runner_sha256": sha256(runner), "cases": [], "checks": CHECKS}
    try:
        for name, cancelled, sweep in (("complete", False, True), ("single_quality", False, False),
                                       ("cancel_during_handoff", True, True)):
            fixture = output / (name + "_fixture.gd")
            script = "extends " + json.dumps(godot_path(runner, project)) + "\n\n"
            script += '''func _build_plan() -> String:
\t_source_identity["evidence_kind"] = "headless_orchestration_fixture"
\t_archive_sample_target = 16
\t_capture_capacity = 48
\tif _stage.catalogue.size() == 1:
\t\t_stage.catalogue.append(_stage.catalogue[0].duplicate(true))
\t\t_stage.get("_environment_selector").add_item("Repeated manifest for handoff fixture")
\t\t_source_identity["fixture_repeated_manifest"] = true
\treturn super._build_plan()
'''
            if cancelled:
                script += '''\nfunc _poll_cancel() -> void:
\tsuper._poll_cancel()
\tif _scenario_index > 0 and is_instance_valid(_stage) and bool(_stage.get("_transition_busy")):
\t\t_source_identity["fixture_cancelled_during_transition"] = true
\t\t_cancelled = true
'''
            fixture.write_text(script)
            case_output = output / name
            case_output.mkdir(exist_ok=True)
            # A rerun must preserve existing evidence rather than replacing it.
            sentinel = case_output / "observations.json"
            sentinel.write_text('{"preserve_prior_observation":true}\n')
            command = [args.godot, "--headless", "--audio-driver", "Dummy", "--path", godot_path(project),
                       "--script", godot_path(fixture, project), "--", "--headless-smoke", "--seconds=0.6", "--warmup=0.02",
                       "--output=" + godot_path(case_output)]
            if sweep:
                command.append("--sweep-quality")
            started = time.monotonic()
            timed_out = False
            try:
                proc = subprocess.run(command, capture_output=True, text=True, timeout=90)
                code, log = proc.returncode, proc.stdout + proc.stderr
            except subprocess.TimeoutExpired as exc:
                timed_out = True
                stdout, stderr = exc.stdout or "", exc.stderr or ""
                if isinstance(stdout, bytes):
                    stdout = stdout.decode("utf-8", errors="replace")
                if isinstance(stderr, bytes):
                    stderr = stderr.decode("utf-8", errors="replace")
                code, log = -1, stdout + stderr
            (output / (name + ".log")).write_text(log, encoding="utf-8")
            case = {"name": name, "command": command, "exit_code": code, "timed_out": timed_out,
                    "elapsed_wall_s": time.monotonic() - started, "fixture_sha256": sha256(fixture),
                    "child_log_excerpt": log[-16000:], "child_log": name + ".log",
                    "engine_error_count": len(ERROR.findall(log))}
            receipt["cases"].append(case)
            check(code == 0, name + " exits cleanly")
            check(ERROR.search(log) is None, name + " has no runtime/shader/resource errors")
            marker = next(line.split("=", 1)[1] for line in log.splitlines() if line.startswith("ES_VISUAL_BENCHMARK="))
            case["result"] = json.loads(marker)
            check(json.loads(sentinel.read_text()).get("preserve_prior_observation") is True, "prior evidence is preserved")
            case["validated"] = validate_report(case, cancelled, sweep)
        command = [args.godot, "--headless", "--audio-driver", "Dummy", "--path", godot_path(project), "--script", godot_path(runner, project)]
        proc = subprocess.run(command, capture_output=True, text=True, timeout=20)
        check(proc.returncode == 2 and "requires --headless-smoke" in proc.stdout + proc.stderr,
              "unlabelled headless benchmark is refused")
        empty_fixture = output / "empty_plan_fixture.gd"
        empty_fixture.write_text("extends " + json.dumps(godot_path(runner, project)) +
                                 "\nfunc _build_plan() -> String:\n\treturn \"\"\n")
        command = [args.godot, "--headless", "--audio-driver", "Dummy", "--path", godot_path(project),
                   "--script", godot_path(empty_fixture, project), "--", "--headless-smoke",
                   "--output=" + godot_path(output / "empty_plan")]
        proc = subprocess.run(command, capture_output=True, text=True, timeout=20)
        empty_log = proc.stdout + proc.stderr
        (output / "empty_plan.log").write_text(empty_log)
        check(proc.returncode == 1 and "Benchmark plan is empty" in empty_log and "Out of bounds" not in empty_log,
              "empty benchmark plan exits clearly before any scenario indexing")
        check("ES_VISUAL_BENCHMARK=" in empty_log and '"status":"FAILED"' in empty_log,
              "empty plan writes an explicit failed receipt without hanging")
        receipt["status"] = "PASSED_HEADLESS_ORCHESTRATION_ONLY"
    except (AssertionError, StopIteration, OSError, ValueError, subprocess.SubprocessError) as exc:
        receipt["status"] = "FAILED"
        receipt["failure"] = str(exc)
        if receipt["cases"]:
            child_output = receipt["cases"][-1].get("child_log_excerpt", "")
            if child_output:
                print("Child process output (tail):\n" + child_output, file=sys.stderr)
    receipt["check_count"] = len(CHECKS)
    (output / "fx_benchmark_check.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps({key: receipt[key] for key in ("status", "check_count", "evidence_kind")}, indent=2))
    if "failure" in receipt:
        print(receipt["failure"], file=sys.stderr)
    return 0 if receipt["status"].startswith("PASSED") else 1


if __name__ == "__main__":
    raise SystemExit(main())

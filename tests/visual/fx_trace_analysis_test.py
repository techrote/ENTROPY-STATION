#!/usr/bin/env python3
"""Synthetic integrity regressions for the standard-library trace analyzer.

These fixtures are not renderer or hardware measurements. Real CI archives are
analyzed separately after the integrity tests pass.
"""
from __future__ import annotations

from collections import Counter
from contextlib import redirect_stdout
from copy import deepcopy
import csv
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("es_benchmark_analysis",
                                             ROOT / "presentation/telemetry/analyze_benchmark.py")
analysis = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = analysis
spec.loader.exec_module(analysis)


def encoded(value):
    return (json.dumps(value, indent=2, allow_nan=False) + "\n").encode("utf-8")


def digest(data):
    return hashlib.sha256(data).hexdigest()


class Capture:
    def __init__(self, root: Path, kind: str = "software_rendered"):
        self.root = root
        (root / "chunks").mkdir(parents=True)
        self.source = {"source_commit": "a" * 40, "source_tree": "b" * 40,
                       "benchmark_runner_sha256": "c" * 64,
                       "entry_script_sha256": "c" * 64,
                       "evidence_kind": "synthetic_unit_test"}
        self.renderer = {"classification": kind, "adapter": "llvmpipe synthetic fixture",
                         "display_server": "X11", "device_type": 4,
                         "rendering_method": "forward_plus", "hardware_acceptance_claimed": False}
        if kind == "headless_functional":
            self.renderer.update(adapter="", display_server="headless")
        elif kind == "hardware_adapter_reported":
            self.renderer.update(adapter="Synthetic discrete GPU identity", device_type=2)
        self.scenarios = [
            {"environment_index": 0, "environment_id": "test:old_engine", "quality": "full",
             "manifest": "res://content/old_engine/environment.json", "manifest_sha256": "d" * 64, "dwell_s": .10},
            {"environment_index": 1, "environment_id": "test:habitat", "quality": "balanced",
             "manifest": "res://content/habitat/environment.json", "manifest_sha256": "e" * 64, "dwell_s": .05}]
        contexts = {}
        for segment, scenario_index, phase in ((1, 0, "sustained_motion"),
                                                (2, 1, "transition"),
                                                (3, 1, "sustained_motion")):
            scenario = self.scenarios[scenario_index]
            contexts[segment] = {
                "environment_id": scenario["environment_id"], "quality": scenario["quality"],
                "benchmark_phase": phase, "scenario_index": scenario_index,
                "manifest_path": scenario["manifest"], "manifest_sha256": scenario["manifest_sha256"],
                "source_identity": deepcopy(self.source), "evidence_kind": "synthetic_unit_test"}
        values = [(1, 1.0, 1.0, None), (1, 2.0, 2.0, None),
                  (1, 3.0, None, None), (1, 4.0, 4.0, None),
                  (1, 100.0, 100.0, None), (2, 5.0, None, 1.0),
                  (3, 20.0, None, 2.0), (3, 30.0, None, 3.0)]
        samples, timestamp = [], 1000000
        for serial, (segment, wall, gpu, cpu) in enumerate(values):
            timestamp += round(wall * 1000)
            samples.append({"sample_serial": serial, "context_segment": segment,
                            "timestamp_us": timestamp, "wall_frame_ms": wall,
                            "gpu_ms": None if kind == "headless_functional" else gpu,
                            "render_cpu_plus_setup_ms": None if kind == "headless_functional" else cpu})
        self.chunks = []
        for number, (first, end) in enumerate(((0, 4), (4, 8))):
            rows = samples[first:end]
            membership = Counter(row["context_segment"] for row in rows)
            self.chunks.append({
                "schema_version": 1, "chunk_index": number, "first_serial_requested": first,
                "end_serial_exclusive": end, "expected_frames": end - first, "frames": end - first,
                "missing_frames": 0, "raw_range_complete": True, "renderer": deepcopy(self.renderer),
                "source_identity": deepcopy(self.source), "automatic_target_acceptance": False,
                "context_segments": [{"id": key, "retained_frames": count, "context": deepcopy(contexts[key])}
                                     for key, count in sorted(membership.items())],
                "samples": rows,
                # Deliberately wrong summary: verified analysis must use raw rows.
                "segments": [{"wall_frame_ms": {"p95": 7777.0}}]})
        self.index = {
            "schema_version": 1, "status": "COMPLETED_OBSERVATION", "cancelled": False,
            "errors": [], "transition_drained": True, "automatic_target_acceptance": False,
            "renderer": deepcopy(self.renderer), "renderer_classification": kind,
            "source_identity": deepcopy(self.source), "raw_history_complete_on_disk": True,
            "archive_missing_frames": 0, "archive_write_failures": 0, "archived_frame_count": 8,
            "sample_capacity": 48, "scenarios": deepcopy(self.scenarios),
            "scenario_receipts": [
                {"scenario": deepcopy(self.scenarios[0]), "actual_dwell_s": .110, "cancelled": False},
                {"scenario": deepcopy(self.scenarios[1]), "actual_dwell_s": .050, "cancelled": False}],
            "archive_chunks": [], "requested_dwell_s": .15, "single_initial_warmup_s": 0,
            "capture_wall_duration_s": .165, "actual_readback_size": [1920, 1080],
            "logical_viewport_size": [1920, 1080], "requested_readback_size": [1920, 1080],
            "readback_performed": kind != "headless_functional", "frame_cap": 0,
            "vsync_mode": 0, "output_directory": str(root)}
        if kind == "headless_functional":
            self.index.update(status="HEADLESS_ORCHESTRATION_ONLY", actual_readback_size=[0, 0])
        self.save()

    @property
    def path(self):
        return self.root / "benchmark_index.json"

    def save(self):
        entries = []
        for number, chunk in enumerate(self.chunks):
            json_name = f"chunks/chunk_{number:05d}.json"
            csv_name = f"chunks/chunk_{number:05d}.csv"
            data = encoded(chunk)
            (self.root / json_name).write_bytes(data)
            stream = io.StringIO(newline="")
            writer = csv.DictWriter(stream, fieldnames=["sample_serial", "context_segment",
                                                       "timestamp_us", "wall_frame_ms", "gpu_ms",
                                                       "render_cpu_plus_setup_ms"])
            writer.writeheader()
            writer.writerows(chunk["samples"])
            csv_data = stream.getvalue().encode("utf-8")
            (self.root / csv_name).write_bytes(csv_data)
            entries.append({
                **{key: chunk[key] for key in ("chunk_index", "first_serial_requested",
                    "end_serial_exclusive", "expected_frames", "frames", "missing_frames", "raw_range_complete")},
                "json": json_name, "csv": csv_name, "json_sha256": digest(data),
                "csv_sha256": digest(csv_data), "write_succeeded": True})
        self.index["archive_chunks"] = entries
        self.path.write_bytes(encoded(self.index))

    def save_index(self):
        self.path.write_bytes(encoded(self.index))


class TraceAnalysisTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="es-trace-analysis-")
        self.root = Path(self.temp.name)
        self.capture = Capture(self.root / "capture")

    def tearDown(self):
        self.temp.cleanup()

    def result(self):
        return analysis.analyze(self.capture.path)

    def test_exact_raw_pooling_not_quantile_averages_or_retained_tail(self):
        (self.capture.root / "observations.json").write_text('{"wall_frame_ms":{"p95":-100}}')
        result = self.result()
        old = next(row for row in result["summaries"]["by_environment_quality_phase"]
                   if row["environment_id"] == "test:old_engine")
        self.assertEqual(old["wall_frame_ms"]["count"], 5)
        self.assertEqual(old["wall_frame_ms"]["p95"], 100)
        self.assertNotEqual(old["wall_frame_ms"]["p95"], (4 + 100) / 2)
        self.assertEqual(result["integrity"]["verified_frames"], 8)
        self.assertEqual(result["integrity"]["verified_chunks"], 2)
        self.assertEqual(result["summaries"]["overall"][0]["wall_frame_ms"]["sum"], 165)

    def test_unavailable_values_and_exact_budget_counts(self):
        result = self.result()
        old = next(row for row in result["summaries"]["by_environment"] if row["environment_id"] == "test:old_engine")
        self.assertEqual(old["unavailable_gpu_samples"], 1)
        self.assertIsNone(old["render_cpu_plus_setup_ms"]["p50"])
        self.assertFalse(old["render_cpu_plus_setup_ms"]["available"])
        total = result["summaries"]["overall"][0]
        self.assertEqual(total["frames_over_16_667_ms"], 3)
        self.assertEqual(total["hitches_over_50_ms"], 1)
        self.assertEqual(total["hitches_over_100_ms"], 0)

    def test_warmup_and_boundary_phases_remain_separate_populations(self):
        first = self.capture.chunks[0]
        first["context_segments"][0]["id"] = 4
        first["context_segments"][0]["context"]["benchmark_phase"] = "initial_warmup"
        for sample in first["samples"]:
            sample["context_segment"] = 4
        second = self.capture.chunks[1]
        second["context_segments"][1]["context"]["benchmark_phase"] = "capture_boundary"
        self.capture.index["warmup_observation"] = {"observed_rendered_frames": 8}
        self.capture.index["boundary_observations"] = [{"phase": "capture_boundary"}]
        self.capture.save()
        result = self.result()
        populations = {row["phase"]: row for row in result["summaries"]["by_phase"]}
        self.assertEqual(populations["initial_warmup"]["frames"], 4)
        self.assertEqual(populations["capture_boundary"]["frames"], 1)
        self.assertEqual(populations["sustained_motion"]["frames"], 3)
        self.assertEqual(result["integrity"]["verified_frames"], 8)
        self.assertEqual(result["observation"]["warmup_observation"]["observed_rendered_frames"], 8)

    def test_missing_chunk_is_rejected(self):
        (self.capture.root / "chunks/chunk_00001.json").unlink()
        with self.assertRaisesRegex(analysis.TraceError, "Missing evidence"):
            self.result()

    def test_corrupted_json_hash_is_rejected(self):
        path = self.capture.root / "chunks/chunk_00000.json"
        path.write_bytes(path.read_bytes() + b" ")
        with self.assertRaisesRegex(analysis.TraceError, "SHA256 mismatch"):
            self.result()

    def test_corrupted_csv_hash_is_rejected(self):
        path = self.capture.root / "chunks/chunk_00000.csv"
        path.write_bytes(path.read_bytes() + b"corrupt")
        with self.assertRaisesRegex(analysis.TraceError, "SHA256 mismatch"):
            self.result()

    def test_hash_binding_cannot_be_omitted(self):
        del self.capture.index["archive_chunks"][0]["json_sha256"]
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "SHA256 binding"):
            self.result()

    def test_rehashed_duplicate_raw_serial_is_rejected(self):
        self.capture.chunks[1]["samples"][-1]["sample_serial"] = 6
        self.capture.save()
        with self.assertRaisesRegex(analysis.TraceError, "sample serial"):
            self.result()

    def test_chunk_range_overlap_is_rejected(self):
        self.capture.index["archive_chunks"][1]["first_serial_requested"] = 3
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "gap, overlap or duplicate"):
            self.result()

    def test_wall_timestamp_discontinuity_is_rejected(self):
        self.capture.chunks[1]["samples"][-1]["timestamp_us"] += 1000000
        self.capture.save()
        with self.assertRaisesRegex(analysis.TraceError, "reconcile"):
            self.result()

    def test_context_relabel_is_rejected(self):
        self.capture.chunks[1]["context_segments"][0]["context"]["extra"] = "changed"
        self.capture.save()
        with self.assertRaisesRegex(analysis.TraceError, "relabelled"):
            self.result()

    def test_context_source_change_is_rejected(self):
        self.capture.chunks[1]["context_segments"][0]["context"]["source_identity"]["source_commit"] = "f" * 40
        self.capture.save()
        with self.assertRaisesRegex(analysis.TraceError, "Source identity changed"):
            self.result()

    def test_manifest_identity_change_is_rejected(self):
        self.capture.chunks[1]["context_segments"][0]["context"]["manifest_sha256"] = "f" * 64
        self.capture.save()
        with self.assertRaisesRegex(analysis.TraceError, "manifest identity"):
            self.result()

    def test_sustained_scenario_cannot_be_relabelled(self):
        self.capture.chunks[0]["context_segments"][0]["context"]["scenario_index"] = 1
        self.capture.save()
        with self.assertRaisesRegex(analysis.TraceError, "scenario identity disagrees"):
            self.result()

    def test_unknown_status_is_rejected_without_type_crash(self):
        self.capture.index["status"] = []
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "Unknown observation status"):
            self.result()

    def test_missing_gpu_field_is_not_invented_as_null(self):
        del self.capture.chunks[0]["samples"][0]["gpu_ms"]
        self.capture.save()
        with self.assertRaisesRegex(analysis.TraceError, "silently replaced"):
            self.result()

    def test_zero_gpu_time_is_not_invented_as_available(self):
        self.capture.chunks[0]["samples"][0]["gpu_ms"] = 0
        self.capture.save()
        with self.assertRaisesRegex(analysis.TraceError, "positive finite"):
            self.result()

    def test_declared_missing_history_is_rejected(self):
        self.capture.index["raw_history_complete_on_disk"] = False
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "incomplete raw history"):
            self.result()

    def test_source_status_cannot_invent_completed_scenarios(self):
        self.capture.index["scenario_receipts"].pop()
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "finish its scenario plan"):
            self.result()

    def test_completed_scenario_must_meet_its_dwell(self):
        self.capture.index["scenario_receipts"][0]["actual_dwell_s"] = .01
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "requested dwell"):
            self.result()

    def test_cancelled_capture_stays_partial_despite_complete_raw_history(self):
        self.capture.index.update(status="CANCELLED_PARTIAL_OBSERVATION", cancelled=True)
        self.capture.index["scenario_receipts"].pop()
        self.capture.save_index()
        result = self.result()
        self.assertEqual(result["analysis_status"], "VERIFIED_CANCELLED_PARTIAL_OBSERVATION")
        self.assertTrue(result["integrity"]["raw_history_complete"])
        self.assertIsNone(result["scenario_coverage"][1]["receipt"])
        self.assertFalse(result["automatic_target_acceptance"])

    def test_headless_has_unavailable_render_measurements(self):
        self.capture = Capture(self.root / "headless", "headless_functional")
        result = self.result()
        self.assertEqual(result["analysis_status"], "VERIFIED_HEADLESS_ORCHESTRATION_ONLY")
        self.assertFalse(result["summaries"]["overall"][0]["viewport_gpu_ms"]["available"])

    def test_reported_hardware_does_not_grant_acceptance(self):
        self.capture = Capture(self.root / "hardware_identity", "hardware_adapter_reported")
        result = self.result()
        self.assertEqual(result["renderer_classification"], "hardware_adapter_reported")
        self.assertEqual(result["hardware_performance_acceptance"], "NOT_CLAIMED")

    def test_renderer_cannot_hide_software_identity(self):
        self.capture.index["renderer"]["classification"] = "hardware_adapter_reported"
        self.capture.index["renderer_classification"] = "hardware_adapter_reported"
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "Renderer classification contradicts"):
            self.result()

    def test_path_traversal_is_rejected_before_reading(self):
        self.capture.index["archive_chunks"][0]["json"] = "../outside.json"
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "relative POSIX"):
            self.result()

    def test_duplicate_chunk_file_is_rejected(self):
        self.capture.index["archive_chunks"][1]["json"] = self.capture.index["archive_chunks"][0]["json"]
        self.capture.save_index()
        with self.assertRaisesRegex(analysis.TraceError, "Repeated archive"):
            self.result()

    def test_sample_and_byte_bounds_are_enforced(self):
        with self.assertRaises(analysis.TraceError):
            analysis.analyze(self.capture.path, analysis.Limits(max_samples=7))
        with self.assertRaises(analysis.TraceError):
            analysis.analyze(self.capture.path, analysis.Limits(max_input_bytes=20))
        with self.assertRaises(analysis.TraceError):
            analysis.analyze(self.capture.path, analysis.Limits(max_file_bytes=20))

    def test_duplicate_json_keys_are_rejected(self):
        with self.assertRaisesRegex(analysis.TraceError, "Duplicate JSON key"):
            analysis.parse_json(b'{"schema_version":1,"schema_version":1}', "fixture")

    def test_json_nonfinite_constants_and_boolean_counters_are_rejected(self):
        with self.assertRaises(analysis.TraceError):
            analysis.parse_json(b'{"value":NaN}', "fixture")
        self.capture.chunks[0]["samples"][0]["sample_serial"] = False
        self.capture.save()
        with self.assertRaises(analysis.TraceError):
            self.result()

    def test_matching_qualification_preserves_exact_source(self):
        path = self.root / "qualification.json"
        path.write_bytes(encoded({"source_commit": "a" * 40, "source_tree": "b" * 40,
                                  "status": "PASS", "source_dirty": False}))
        result = analysis.analyze(self.capture.path, qualification_path=path)
        self.assertEqual(result["source_qualification"]["binding"], "MATCHED_EMBEDDED_SOURCE_IDENTITY")
        path.write_bytes(encoded({"source_commit": "f" * 40, "source_tree": "b" * 40, "status": "PASS"}))
        with self.assertRaisesRegex(analysis.TraceError, "identity disagrees"):
            analysis.analyze(self.capture.path, qualification_path=path)

    def test_reports_keep_nulls_and_preserve_prior_output(self):
        result = self.result()
        directory = analysis.write_reports(result, self.root / "report")
        with (directory / "metrics.csv").open(newline="", encoding="utf-8") as stream:
            rows = list(csv.DictReader(stream))
        old = next(row for row in rows if row["scope"] == "by_environment" and row["environment_id"] == "test:old_engine")
        self.assertEqual(old["render_cpu_p95"], "")
        self.assertIn("synthetic_unit_test", (directory / "summary.md").read_text(encoding="utf-8"))
        second = analysis.write_reports(result, directory)
        self.assertNotEqual(directory, second)
        self.assertTrue((directory / "analysis.json").is_file())

    def test_cli_rejects_missing_history_without_emitting_metrics(self):
        (self.capture.root / "chunks/chunk_00001.json").unlink()
        target = self.root / "rejected"
        with redirect_stdout(io.StringIO()):
            code = analysis.main([str(self.capture.path), "--output", str(target)])
        self.assertEqual(code, 2)
        result = json.loads((target / "analysis.json").read_text())
        self.assertEqual(result["analysis_status"], "REJECTED_INTEGRITY")
        self.assertNotIn("summaries", result)
        self.assertIn("No whole-campaign metrics were accepted", (target / "summary.md").read_text())


if __name__ == "__main__":
    unittest.main()

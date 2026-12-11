#!/usr/bin/env python3
"""Verify archived benchmark traces and compute exact whole-campaign statistics.

Python 3.10+, standard library only. Reads SHA256-bound raw chunks, never averaged
chunk quantiles or the cumulative retained tail. Rendering observations do not
automatically qualify a hardware performance target.
"""
from __future__ import annotations

import argparse
from array import array
from collections import defaultdict
from dataclasses import dataclass
from datetime import datetime, timezone
import csv
import hashlib
import itertools
import json
import math
from pathlib import Path, PurePosixPath
import re
import sys
from typing import Any

SCHEMA_VERSION = 1
MAX_EXACT_COUNTER = 9007199254740991
MAX_FRAME_MS = 86400000.0
SHA256 = re.compile(r"^[0-9a-fA-F]{64}$")
CORE_SOURCE_KEYS = ("source_commit", "source_tree", "benchmark_runner_sha256",
                    "entry_script_sha256", "identity_file_sha256")
KNOWN_STATUS = {"COMPLETED_OBSERVATION", "CANCELLED_PARTIAL_OBSERVATION",
                "HEADLESS_ORCHESTRATION_ONLY", "FAILED"}


class TraceError(ValueError):
    """Evidence cannot support a verified whole-campaign analysis."""


@dataclass(frozen=True)
class Limits:
    max_chunks: int = 4096
    max_samples: int = 2000000
    max_input_bytes: int = 2 * 1024**3
    max_file_bytes: int = 32 * 1024**2
    max_index_bytes: int = 16 * 1024**2
    max_contexts: int = 32768
    max_groups: int = 4096


def require(condition: bool, message: str) -> None:
    if not condition:
        raise TraceError(message)


def integer(value: Any, label: str, minimum: int = 0, maximum: int = MAX_EXACT_COUNTER) -> int:
    require(type(value) is int and minimum <= value <= maximum,
            f"{label} must be an integral counter in [{minimum}, {maximum}]")
    return value


def label(value: Any, name: str, maximum: int = 256) -> str:
    require(isinstance(value, str) and 0 < len(value) <= maximum and
            "\x00" not in value and "\r" not in value and "\n" not in value,
            f"{name} must be a nonempty bounded single-line string")
    return value


def milliseconds(value: Any, name: str, optional: bool = False) -> float | None:
    if optional and value is None:
        return None
    require(type(value) in (int, float) and math.isfinite(value) and 0 < value <= MAX_FRAME_MS,
            f"{name} must be positive finite milliseconds, or null when unavailable")
    return float(value)


def _json_pairs(pairs: list[tuple[str, Any]]) -> dict:
    result = {}
    for key, value in pairs:
        require(key not in result, f"Duplicate JSON key: {key}")
        result[key] = value
    return result


def _json_int(value: str) -> int:
    require(len(value.lstrip("-")) <= 20, "JSON integer exceeds reviewed width")
    return int(value)


def _json_float(value: str) -> float:
    result = float(value)
    require(math.isfinite(result), "JSON contains a nonfinite number")
    return result


def parse_json(data: bytes, name: str) -> dict:
    try:
        def reject_constant(value: str) -> None:
            raise TraceError("JSON contains nonfinite constant: " + value)
        result = json.loads(data.decode("utf-8"), object_pairs_hook=_json_pairs,
                            parse_int=_json_int, parse_float=_json_float,
                            parse_constant=reject_constant)
    except (UnicodeError, ValueError, RecursionError) as exc:
        raise TraceError(f"Cannot read {name}: {exc}") from exc
    require(isinstance(result, dict), f"{name} must contain a JSON object")
    return result


class Reader:
    def __init__(self, root: Path, limits: Limits):
        self.root, self.limits = root.resolve(), limits
        self.bytes_read = 0
        self.seen_paths: set[Path] = set()
        self.files: list[dict] = []

    def path(self, relative: Any) -> Path:
        name = label(relative, "archive path", 1024)
        require("\\" not in name and ":" not in name and
                all(part not in ("", ".", "..") for part in name.split("/")),
                "Archive paths must be canonical relative POSIX paths: " + name)
        require(not PurePosixPath(name).is_absolute(), "Absolute archive path is forbidden")
        candidate = (self.root / name).resolve()
        require(candidate.is_relative_to(self.root), "Archive path escapes capture directory")
        require(candidate not in self.seen_paths, "Repeated archive file: " + name)
        self.seen_paths.add(candidate)
        return candidate

    def read(self, path: Path, maximum: int, expected_sha256: str | None = None,
             role: str = "input") -> bytes:
        require(path.is_file(), "Missing evidence file: " + str(path))
        size = path.stat().st_size
        require(size <= maximum, f"{role} exceeds its {maximum}-byte bound")
        require(self.bytes_read + size <= self.limits.max_input_bytes,
                "Evidence exceeds total input-byte bound")
        data = path.read_bytes()
        require(len(data) == size, "Evidence changed while reading: " + str(path))
        self.bytes_read += size
        digest = hashlib.sha256(data).hexdigest()
        if expected_sha256 is not None:
            require(isinstance(expected_sha256, str) and bool(SHA256.fullmatch(expected_sha256)),
                    "Missing or malformed SHA256 binding for " + str(path))
            require(digest == expected_sha256.lower(), "SHA256 mismatch: " + str(path))
        self.files.append({"path": str(path), "bytes": size, "sha256": digest, "role": role})
        return data


def renderer_classification(renderer: dict) -> str:
    display = str(renderer.get("display_server", "")).lower()
    adapter = str(renderer.get("adapter", "")).lower()
    if display == "headless":
        return "headless_functional"
    if renderer.get("device_type") == 4 or any(marker in adapter for marker in
            ("llvmpipe", "lavapipe", "swiftshader", "software", "basic render", "softpipe")):
        return "software_rendered"
    return "hardware_adapter_reported" if adapter else "renderer_unknown"


class Population:
    """Store each observed metric once, in compact arrays, within a joint group."""
    def __init__(self):
        self.wall = array("d")
        self.gpu = array("d")
        self.cpu = array("d")

    def add(self, wall: float, gpu: float | None, cpu: float | None) -> None:
        self.wall.append(wall)
        if gpu is not None:
            self.gpu.append(gpu)
        if cpu is not None:
            self.cpu.append(cpu)


def distribution(parts: list[Population], attribute: str) -> dict:
    # Sorting raw samples, not combining or averaging already-computed quantiles.
    values = sorted(itertools.chain.from_iterable(getattr(part, attribute) for part in parts))
    count = len(values)
    if not count:
        return {"available": False, "count": 0, "p50": None, "p95": None, "p99": None,
                "max": None, "mean": None, "sum": 0.0}
    def percentile(fraction: float) -> float:
        return values[max(0, math.ceil(count * fraction) - 1)]
    total = math.fsum(values)
    return {"available": True, "count": count, "p50": percentile(.50), "p95": percentile(.95),
            "p99": percentile(.99), "max": values[-1], "mean": total / count, "sum": total}


def summarize(parts: list[Population], scope: dict) -> dict:
    wall, gpu, cpu = (distribution(parts, attribute) for attribute in ("wall", "gpu", "cpu"))
    frames = wall["count"]
    over_60 = sum(value > 1000.0 / 60.0 for part in parts for value in part.wall)
    over_120 = sum(value > 1000.0 / 120.0 for part in parts for value in part.wall)
    return {
        **scope, "frames": frames, "wall_frame_ms": wall, "viewport_gpu_ms": gpu,
        "render_cpu_plus_setup_ms": cpu, "sampled_wall_duration_s": wall["sum"] / 1000.0,
        "mean_fps_from_wall_intervals": frames * 1000.0 / wall["sum"] if wall["sum"] else None,
        "unavailable_gpu_samples": frames - gpu["count"],
        "unavailable_render_cpu_samples": frames - cpu["count"],
        "frames_over_16_667_ms": over_60, "frames_over_8_333_ms": over_120,
        "over_60_hz_budget_fraction": over_60 / frames if frames else None,
        "over_120_hz_budget_fraction": over_120 / frames if frames else None,
        "hitches_over_50_ms": sum(value > 50.0 for part in parts for value in part.wall),
        "hitches_over_100_ms": sum(value > 100.0 for part in parts for value in part.wall),
        "hardware_performance_acceptance": "NOT_CLAIMED"
    }


def same_source(candidate: Any, expected: dict, identities: dict[str, dict]) -> None:
    require(isinstance(candidate, dict), "Missing source identity")
    for key in CORE_SOURCE_KEYS:
        if key in expected:
            require(candidate.get(key) == expected[key], "Source identity changed within capture: " + key)
    encoded = json.dumps(candidate, sort_keys=True, separators=(",", ":"), allow_nan=False)
    require(len(encoded) <= 131072, "Source identity exceeds metadata bound")
    if encoded not in identities:
        require(len(identities) < 32, "Too many source identity variants")
        identities[encoded] = candidate


def validate_qualification(path: Path, reader: Reader, index: dict) -> dict:
    qualification = parse_json(reader.read(path.resolve(), reader.limits.max_index_bytes,
                                           role="qualification"), str(path))
    source = index.get("source_identity", {})
    commit, tree = source.get("source_commit"), source.get("source_tree")
    if isinstance(commit, str) and re.fullmatch(r"[0-9a-f]{40}", commit):
        require(qualification.get("source_commit") == commit and
                qualification.get("source_tree") == tree, "Qualification source identity disagrees")
        binding = "MATCHED_EMBEDDED_SOURCE_IDENTITY"
    else:
        target = str(index.get("output_directory", "")).replace("\\", "/").rstrip("/")
        matched = []
        for test in qualification.get("tests", []):
            if not isinstance(test, dict):
                continue
            for argument in test.get("command", []):
                if isinstance(argument, str) and argument.startswith("--output="):
                    if argument[9:].replace("\\", "/").rstrip("/") == target and target:
                        matched.append(test.get("name", "unspecified"))
        require(bool(matched), "External qualification cannot be bound to this capture's source or output")
        binding = "MATCHED_WRAPPER_OUTPUT_DIRECTORY"
    return {"binding": binding, "source_commit": qualification.get("source_commit"),
            "source_tree": qualification.get("source_tree"), "status": qualification.get("status"),
            "source_dirty": qualification.get("source_dirty"),
            "file_sha256": reader.files[-1]["sha256"], "path": str(path.resolve())}


def analyze(index_path: Path, limits: Limits = Limits(), qualification_path: Path | None = None) -> dict:
    index_path = index_path.resolve()
    reader = Reader(index_path.parent, limits)
    index_bytes = reader.read(index_path, limits.max_index_bytes, role="campaign_index")
    index = parse_json(index_bytes, index_path.name)
    require(type(index.get("schema_version")) is int and index["schema_version"] == SCHEMA_VERSION,
            "Unsupported benchmark index schema")
    require(isinstance(index.get("status"), str) and index["status"] in KNOWN_STATUS,
            "Unknown observation status")
    require(index.get("automatic_target_acceptance") is False, "Input must not claim automatic acceptance")
    require(index.get("raw_history_complete_on_disk") is True, "Index declares incomplete raw history")
    require(integer(index.get("archive_missing_frames"), "archive_missing_frames") == 0,
            "Index declares missing frames")
    require(integer(index.get("archive_write_failures"), "archive_write_failures") == 0,
            "Index declares failed checkpoint writes")
    integer(index.get("sample_capacity"), "sample_capacity", 1, 36000)
    expected_frames = integer(index.get("archived_frame_count"), "archived_frame_count",
                              0, limits.max_samples)
    renderer = index.get("renderer")
    require(isinstance(renderer, dict), "Missing renderer identity")
    classification = renderer_classification(renderer)
    require(renderer.get("classification") == classification and
            index.get("renderer_classification") == classification,
            "Renderer classification contradicts its recorded identity")
    require(renderer.get("hardware_acceptance_claimed", False) is False,
            "Adapter identity is not hardware acceptance")
    source = index.get("source_identity")
    require(isinstance(source, dict), "Missing campaign source identity")
    identities: dict[str, dict] = {}
    same_source(source, source, identities)
    chunks = index.get("archive_chunks")
    require(isinstance(chunks, list) and len(chunks) <= limits.max_chunks,
            "Missing or excessive archive chunk list")
    scenarios = index.get("scenarios")
    require(isinstance(scenarios, list) and len(scenarios) <= limits.max_groups,
            "Missing or excessive scenario plan")
    planned_sources = {}
    for scenario in scenarios:
        require(isinstance(scenario, dict), "Scenario must be an object")
        environment = label(scenario.get("environment_id"), "planned environment")
        label(scenario.get("quality"), "planned quality", 64)
        manifest = label(scenario.get("manifest"), "planned manifest", 1024)
        manifest_sha = scenario.get("manifest_sha256")
        require(isinstance(manifest_sha, str) and bool(SHA256.fullmatch(manifest_sha)),
                "Planned manifest lacks a SHA256 identity")
        identity = (manifest, manifest_sha.lower())
        if environment in planned_sources:
            require(planned_sources[environment] == identity, "Planned environment changed source identity")
        planned_sources[environment] = identity
    groups: dict[tuple[str, str, str], Population] = {}
    contexts: dict[int, str] = {}
    scenario_counts: dict[int, dict[str, int]] = defaultdict(lambda: defaultdict(int))
    next_serial, last_timestamp, first_timestamp = 0, None, None
    first_sample = None
    chunk_receipts = []
    for ordinal, entry in enumerate(chunks):
        require(isinstance(entry, dict), "Chunk index entry must be an object")
        require(integer(entry.get("chunk_index"), "chunk_index") == ordinal,
                "Chunk indices are duplicated or out of order")
        require(integer(entry.get("first_serial_requested"), "chunk first serial") == next_serial,
                "Archive ranges have a gap, overlap or duplicate")
        end_serial = integer(entry.get("end_serial_exclusive"), "chunk end serial",
                             next_serial + 1, limits.max_samples)
        require(entry.get("write_succeeded") is True and entry.get("raw_range_complete") is True,
                "Chunk was not completely written")
        require(integer(entry.get("missing_frames"), "chunk missing_frames") == 0,
                "Chunk declares missing frames")
        expected = end_serial - next_serial
        require(integer(entry.get("expected_frames"), "expected_frames") == expected and
                integer(entry.get("frames"), "frames") == expected,
                "Chunk index frame counts disagree with its serial range")
        for field in ("json_sha256", "csv_sha256"):
            require(isinstance(entry.get(field), str) and bool(SHA256.fullmatch(entry[field])),
                    "Raw chunk is missing its SHA256 binding: " + field)
        chunk_path = reader.path(entry.get("json"))
        raw = reader.read(chunk_path, limits.max_file_bytes, entry.get("json_sha256"), "raw_json_chunk")
        chunk = parse_json(raw, str(chunk_path))
        csv_path = reader.path(entry.get("csv"))
        reader.read(csv_path, limits.max_file_bytes, entry.get("csv_sha256"), "raw_csv_chunk")
        for key in ("chunk_index", "first_serial_requested", "end_serial_exclusive",
                    "expected_frames", "frames", "missing_frames", "raw_range_complete"):
            require(chunk.get(key) == entry.get(key), "Raw chunk disagrees with index: " + key)
        for field in ("chunk_index", "first_serial_requested", "end_serial_exclusive",
                      "expected_frames", "frames", "missing_frames"):
            integer(chunk.get(field), "raw chunk " + field)
        require(type(chunk.get("schema_version")) is int and chunk["schema_version"] == SCHEMA_VERSION,
                "Unsupported raw chunk schema")
        require(chunk.get("automatic_target_acceptance") is False, "Chunk claims automatic acceptance")
        require(chunk.get("renderer") == renderer, "Renderer changed within capture")
        same_source(chunk.get("source_identity"), source, identities)
        raw_contexts, samples = chunk.get("context_segments"), chunk.get("samples")
        require(isinstance(raw_contexts, list) and len(raw_contexts) <= 256,
                "Chunk context table exceeds live metadata bounds")
        require(isinstance(samples, list) and len(samples) == expected and len(samples) <= 36000,
                "Raw chunk sample count is invalid")
        local_contexts = {}
        for segment in raw_contexts:
            require(isinstance(segment, dict), "Context segment must be an object")
            segment_id = integer(segment.get("id"), "context segment ID")
            require(segment_id not in local_contexts, "Duplicate context segment ID in one chunk")
            context = segment.get("context")
            require(isinstance(context, dict), "Context metadata is missing")
            label(context.get("environment_id"), "environment_id")
            label(context.get("quality"), "quality", 64)
            label(context.get("benchmark_phase"), "benchmark_phase", 64)
            integer(context.get("scenario_index"), "scenario_index", 0, len(scenarios) - 1)
            if context["benchmark_phase"] == "sustained_motion":
                plan = scenarios[context["scenario_index"]]
                require(context["environment_id"] == plan["environment_id"] and
                        context["quality"] == plan["quality"],
                        "Sustained frame scenario identity disagrees with the plan")
            require(context["environment_id"] in planned_sources, "Frame refers to an unplanned environment")
            expected_manifest = planned_sources[context["environment_id"]]
            require((context.get("manifest_path"), context.get("manifest_sha256")) == expected_manifest,
                    "Frame manifest identity disagrees with the plan")
            same_source(context.get("source_identity"), source, identities)
            context_bytes = json.dumps(context, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("utf-8")
            require(len(context_bytes) <= 262144, "One context exceeds its metadata bound")
            fingerprint = hashlib.sha256(context_bytes).hexdigest()
            if segment_id in contexts:
                require(contexts[segment_id] == fingerprint, "A retained context ID was relabelled")
            else:
                require(len(contexts) < limits.max_contexts, "Context history exceeds analysis bounds")
                contexts[segment_id] = fingerprint
            local_contexts[segment_id] = segment
        membership: dict[int, int] = defaultdict(int)
        for sample in samples:
            require(isinstance(sample, dict), "Raw sample must be an object")
            require(integer(sample.get("sample_serial"), "sample serial") == next_serial,
                    "Missing, duplicated or reordered raw sample serial")
            segment_id = integer(sample.get("context_segment"), "sample context ID")
            require(segment_id in local_contexts, "Sample has no matching context metadata")
            context = local_contexts[segment_id]["context"]
            timestamp = integer(sample.get("timestamp_us"), "sample timestamp", 1)
            wall = milliseconds(sample.get("wall_frame_ms"), "wall_frame_ms")
            require("gpu_ms" in sample and "render_cpu_plus_setup_ms" in sample,
                    "Missing render-timestamp field must not be silently replaced with null")
            gpu = milliseconds(sample.get("gpu_ms"), "gpu_ms", True)
            cpu = milliseconds(sample.get("render_cpu_plus_setup_ms"),
                               "render_cpu_plus_setup_ms", True)
            if last_timestamp is not None:
                require(timestamp > last_timestamp, "Raw timestamps are not strictly chronological")
                require(abs((timestamp - last_timestamp) / 1000.0 - wall) <= .0015,
                        "Adjacent wall intervals do not reconcile with timestamp history")
            if classification == "headless_functional":
                require(gpu is None and cpu is None, "Headless trace contains pretend render timestamps")
            if first_timestamp is None:
                first_timestamp, first_sample = timestamp, dict(sample)
            last_timestamp = timestamp
            key = (context["environment_id"], context["quality"], context["benchmark_phase"])
            if key not in groups:
                require(len(groups) < limits.max_groups, "Metric group count exceeds analysis bound")
                groups[key] = Population()
            groups[key].add(wall, gpu, cpu)
            membership[segment_id] += 1
            scenario_counts[context["scenario_index"]][context["benchmark_phase"]] += 1
            next_serial += 1
        for segment_id, segment in local_contexts.items():
            require(integer(segment.get("retained_frames"), "context frame count") == membership[segment_id],
                    "Context membership count disagrees with raw samples")
        chunk_receipts.append({"chunk_index": ordinal, "json": entry["json"], "csv": entry["csv"],
                               "first_serial": entry["first_serial_requested"],
                               "end_serial_exclusive": end_serial, "frames": expected,
                               "json_sha256": entry["json_sha256"], "csv_sha256": entry["csv_sha256"]})
    require(next_serial == expected_frames, "Campaign archived-frame count disagrees with verified rows")
    if index["status"] == "COMPLETED_OBSERVATION":
        require(next_serial > 0 and index.get("cancelled") is False,
                "Completed observation has no frames or is cancelled")
        require(index.get("errors") == [] and index.get("transition_drained") is True,
                "Completed observation retains errors or an undrained handoff")
    receipts = index.get("scenario_receipts", [])
    require(isinstance(receipts, list), "Scenario receipts must be an array")
    if index["status"] == "COMPLETED_OBSERVATION":
        require(len(receipts) == len(scenarios), "Completed observation did not finish its scenario plan")
        for number, scenario in enumerate(scenarios):
            require(scenario_counts[number].get("sustained_motion", 0) > 0,
                    "Completed scenario has no sustained-motion samples")
            require(isinstance(receipts[number], dict) and receipts[number].get("scenario") == scenario,
                    "Scenario receipt does not match the plan")
            planned, observed = scenario.get("dwell_s"), receipts[number].get("actual_dwell_s")
            require(type(planned) in (int, float) and math.isfinite(planned) and planned > 0 and
                    type(observed) in (int, float) and math.isfinite(observed) and observed + 1e-9 >= planned,
                    "Completed scenario did not provide its requested dwell")
            require(receipts[number].get("cancelled") is False, "Completed scenario receipt is cancelled")
    coverage = [{"scenario_index": number, "scenario": scenario,
                 "recorded_frames": sum(scenario_counts[number].values()),
                 "frames_by_phase": dict(sorted(scenario_counts[number].items())),
                 "has_sustained_motion": scenario_counts[number].get("sustained_motion", 0) > 0,
                 "receipt": receipts[number] if number < len(receipts) else None}
                for number, scenario in enumerate(scenarios)]
    summaries = {"overall": [summarize(list(groups.values()), {"scope": "whole_campaign"})]}
    for axis, position in (("by_environment", 0), ("by_quality", 1), ("by_phase", 2)):
        selections: dict[str, list[Population]] = defaultdict(list)
        for key, population in groups.items():
            selections[key[position]].append(population)
        field = ("environment_id", "quality", "phase")[position]
        summaries[axis] = [summarize(parts, {"scope": axis, field: value})
                           for value, parts in sorted(selections.items())]
    summaries["by_environment_quality_phase"] = [
        summarize([population], {"scope": "by_environment_quality_phase",
                                  "environment_id": key[0], "quality": key[1], "phase": key[2]})
        for key, population in sorted(groups.items())]
    qualification = validate_qualification(qualification_path, reader, index) if qualification_path else None
    analysis_status = {
        "COMPLETED_OBSERVATION": "VERIFIED_COMPLETE_OBSERVATION",
        "CANCELLED_PARTIAL_OBSERVATION": "VERIFIED_CANCELLED_PARTIAL_OBSERVATION",
        "HEADLESS_ORCHESTRATION_ONLY": "VERIFIED_HEADLESS_ORCHESTRATION_ONLY",
        "FAILED": "VERIFIED_FAILED_OBSERVATION"
    }[index["status"]]
    return {
        "schema_version": SCHEMA_VERSION, "analysis_status": analysis_status,
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "analyzer_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "input_index": str(index_path), "input_index_sha256": hashlib.sha256(index_bytes).hexdigest(),
        "integrity": {"status": "VERIFIED", "raw_history_complete": True,
                      "verified_frames": next_serial, "serial_range": [0, next_serial],
                      "verified_chunks": len(chunks), "verified_input_bytes": reader.bytes_read,
                      "context_count": len(contexts), "wall_intervals_reconciled": True,
                      "files": reader.files, "chunks": chunk_receipts},
        "renderer": renderer, "renderer_classification": classification,
        "evidence_kind": source.get("evidence_kind", "recorded_benchmark_trace"),
        "source_identities": list(identities.values()), "source_qualification": qualification,
        "observation": {key: index.get(key) for key in (
            "status", "cancelled", "errors", "requested_dwell_s", "single_initial_warmup_s",
            "warmup_observation", "boundary_observations", "archive_phase_totals", "render_timestamp_alignment",
            "streamer_shutdown_observation",
            "capture_wall_duration_s", "actual_readback_size", "logical_viewport_size",
            "requested_readback_size", "readback_performed", "requested_rendering_method",
            "frame_cap", "vsync_mode", "transition_drained", "duration_semantics")},
        "scenario_coverage": coverage, "summaries": summaries,
        "timestamp_span_s": (last_timestamp - first_timestamp) / 1000000.0 if next_serial else None,
        "first_observed_sample": first_sample,
        "limits": vars(limits), "automatic_target_acceptance": False,
        "hardware_performance_acceptance": "NOT_CLAIMED",
        "notes": [
            "Every distribution is recomputed from verified raw samples across all indexed chunks.",
            "Hash checks bind raw bytes to the supplied index; they are not a signature authenticating the acquisition.",
            "Chunk quantiles and the cumulative retained-tail summary are never averaged or used as raw data.",
            "Exact percentiles use nearest rank: sorted[ceil(p * n) - 1].",
            "Wall intervals include scheduling and pacing; they are not GPU time.",
            "Viewport GPU and render-CPU timestamps can lag the wall interval and cannot be causally aligned per row.",
            "Null GPU/CPU values remain unavailable; no zero-cost timestamps are invented.",
            "Compare sustained_motion separately from initial_warmup, capture_boundary, transition, transition_boundary and capture_export work.",
            "First/last capture boundaries are retained as recorded; no fast frames, outliers or hitches are silently removed.",
            "Completed acquisition and verified archives do not imply a passed hardware performance target.",
            "A reported hardware adapter remains an observation, not independent owner hardware qualification."
        ]
    }


def _cell(value: Any) -> str:
    if value is None:
        return "unavailable"
    return str(value).replace("|", "\\|").replace("\r", " ").replace("\n", " ")


def _number(value: Any) -> str:
    return "unavailable" if value is None else f"{value:.3f}"


def markdown_report(report: dict) -> str:
    lines = ["# ENTROPY STATION — whole-campaign visual observations", "",
             "**Analysis:** " + _cell(report["analysis_status"]), "",
             "**Hardware performance acceptance:** NOT CLAIMED.", ""]
    if report["analysis_status"] == "REJECTED_INTEGRITY":
        return "\n".join(lines + ["No whole-campaign metrics were accepted.", "",
                                 "**Reason:** " + _cell(report["error"]), ""])
    integrity, observation = report["integrity"], report["observation"]
    lines += [
        "**Evidence kind:** " + _cell(report["evidence_kind"]) + ".", "",
        "**Renderer:** " + _cell(report["renderer_classification"]) + " — " +
        _cell(report["renderer"].get("adapter", "")) + ".",
        "", f"Verified {integrity['verified_frames']:,} raw frames in {integrity['verified_chunks']:,} "
        "SHA256-bound chunks. Earlier scenes remain included after live-ring overwrite.",
        "", "**Acquisition status:** " + _cell(observation["status"]) + ". "
        "The acquisition status and performance target are separate findings.",
        "", "**Actual image size:** " + _cell(observation["actual_readback_size"]) +
        "; **requested dwell:** " + _cell(observation["requested_dwell_s"]) +
        " seconds; **capture wall duration:** " + _number(observation["capture_wall_duration_s"]) + " seconds.",
        "", "## Source identity", ""]
    for source in report["source_identities"]:
        lines.append("- Commit: " + _cell(source.get("source_commit", "unrecorded")) +
                     "; tree: " + _cell(source.get("source_tree", "unrecorded")) +
                     "; runner SHA256: " + _cell(source.get("benchmark_runner_sha256", "unrecorded")) + ".")
    if report.get("source_qualification"):
        q = report["source_qualification"]
        lines.append("- External qualification: " + _cell(q.get("source_commit")) +
                     "; binding: " + _cell(q["binding"]) + "; status: " + _cell(q["status"]) + ".")
    lines += ["", "## Sustained motion by environment and quality", "",
              "| Environment | Quality | Frames | Wall p50 / p95 / p99 ms | GPU p50 / p95 / p99 ms | CPU p50 / p95 / p99 ms | >16.667 ms | >100 ms |",
              "| --- | --- | ---: | --- | --- | --- | ---: | ---: |"]
    for group in report["summaries"]["by_environment_quality_phase"]:
        if group["phase"] != "sustained_motion":
            continue
        metric = lambda key: " / ".join(_number(group[key][p]) for p in ("p50", "p95", "p99"))
        lines.append("| " + " | ".join((
            _cell(group["environment_id"]), _cell(group["quality"]), str(group["frames"]),
            metric("wall_frame_ms"), metric("viewport_gpu_ms"), metric("render_cpu_plus_setup_ms"),
            str(group["frames_over_16_667_ms"]), str(group["hitches_over_100_ms"]))) + " |")
    lines += ["", "## Whole-campaign phase populations", "",
              "| Phase | Frames | Wall p50 ms | p95 ms | p99 ms | Max ms | GPU samples | Missing GPU |",
              "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    for group in report["summaries"]["by_phase"]:
        wall = group["wall_frame_ms"]
        lines.append("| " + " | ".join((_cell(group["phase"]), str(group["frames"]),
            _number(wall["p50"]), _number(wall["p95"]), _number(wall["p99"]), _number(wall["max"]),
            str(group["viewport_gpu_ms"]["count"]), str(group["unavailable_gpu_samples"]))) + " |")
    lines += ["", "## Scenario coverage", "",
              "| Index | Environment | Quality | Recorded frames | Sustained samples |",
              "| ---: | --- | --- | ---: | ---: |"]
    for row in report["scenario_coverage"]:
        scenario = row["scenario"]
        lines.append("| " + " | ".join((str(row["scenario_index"]), _cell(scenario.get("environment_id")),
            _cell(scenario.get("quality")), str(row["recorded_frames"]),
            str(row["frames_by_phase"].get("sustained_motion", 0)))) + " |")
    lines += ["", "## Interpretation", ""] + ["- " + note for note in report["notes"]] + [""]
    return "\n".join(lines)


def write_reports(report: dict, directory: Path) -> Path:
    directory = directory.resolve()
    if (directory / "analysis.json").exists():
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        base, suffix = directory / ("analysis-" + stamp), 0
        directory = base
        while directory.exists():
            suffix += 1
            directory = Path(str(base) + "-" + str(suffix))
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "analysis.json").write_text(json.dumps(report, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    (directory / "summary.md").write_text(markdown_report(report), encoding="utf-8")
    fields = ["scope", "environment_id", "quality", "phase", "frames", "sampled_wall_duration_s",
              "mean_fps_from_wall_intervals", "unavailable_gpu_samples", "unavailable_render_cpu_samples",
              "frames_over_16_667_ms", "frames_over_8_333_ms", "hitches_over_50_ms", "hitches_over_100_ms"]
    metric_fields = [f"{name}_{field}" for name in ("wall", "gpu", "render_cpu")
                     for field in ("count", "p50", "p95", "p99", "max", "mean")]
    with (directory / "metrics.csv").open("w", newline="", encoding="utf-8") as stream:
        writer = csv.DictWriter(stream, fieldnames=fields + metric_fields)
        writer.writeheader()
        for rows in report.get("summaries", {}).values():
            for group in rows:
                row = {key: group.get(key) for key in fields}
                for short, key in (("wall", "wall_frame_ms"), ("gpu", "viewport_gpu_ms"),
                                   ("render_cpu", "render_cpu_plus_setup_ms")):
                    for field in ("count", "p50", "p95", "p99", "max", "mean"):
                        row[f"{short}_{field}"] = group[key][field]
                writer.writerow(row)
    return directory


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("index", type=Path, help="benchmark_index.json from the complete capture directory")
    parser.add_argument("--output", type=Path, help="Report directory; defaults to capture/analysis")
    parser.add_argument("--qualification", type=Path, help="Optional matching wrapper or native source qualification JSON")
    parser.add_argument("--max-samples", type=int, default=Limits.max_samples,
                        help="Lower the reviewed sample bound; maximum 2,000,000")
    args = parser.parse_args(argv)
    try:
        require(0 < args.max_samples <= Limits.max_samples, "--max-samples must be in [1, 2000000]")
        report = analyze(args.index, Limits(max_samples=args.max_samples), args.qualification)
        code = 0
    except (TraceError, OSError, RecursionError, OverflowError) as exc:
        report = {"schema_version": SCHEMA_VERSION, "analysis_status": "REJECTED_INTEGRITY",
                  "input_index": str(args.index.resolve()), "error": str(exc),
                  "automatic_target_acceptance": False, "hardware_performance_acceptance": "NOT_CLAIMED"}
        code = 2
    directory = write_reports(report, args.output or args.index.parent / "analysis")
    print(json.dumps({"analysis_status": report["analysis_status"], "output_directory": str(directory),
                      "hardware_performance_acceptance": "NOT_CLAIMED"}))
    return code


if __name__ == "__main__":
    raise SystemExit(main())

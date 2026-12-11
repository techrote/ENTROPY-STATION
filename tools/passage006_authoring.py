"""Retained authored passage calibration shared by the two asset generators.

This module copies explicitly qualified metadata. It never reads image pixels to
construct runtime collision and never updates calibration after an artwork edit.
Such edits must be requalified by the independent validator and native probes.
"""
from __future__ import annotations

import copy
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def profiles(root: Path = ROOT) -> dict:
    document = json.loads((root / "art_source/006_passage_clearance.json").read_text())
    if document.get("schema_version") != 1 or not isinstance(document.get("mechanisms"), dict):
        raise ValueError("Unsupported passage calibration authoring document")
    return document["mechanisms"]


def clearance_for(machine_id: str, root: Path = ROOT) -> dict | None:
    record = profiles(root).get(machine_id)
    if record is None:
        return None
    clearance = record.get("passage_clearance")
    if not isinstance(clearance, dict) or clearance.get("schema_version") != 1:
        raise ValueError("Invalid retained passage calibration: " + machine_id)
    return copy.deepcopy(clearance)

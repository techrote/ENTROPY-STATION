#!/usr/bin/env python3
"""Verify an ordering-only operational binding correction on completed artifacts.

No native source, binary, oracle, inventory bytes or qualification result changes.
The emitted patch is restricted to the exact frozen D047 operational driver.
"""
from __future__ import annotations

import argparse
import ast
import copy
import difflib
import gzip
import hashlib
import json
from pathlib import Path

from native_momentum_binding_005 import authenticate_binding, canonical_rows, source_rows

FROZEN_DRIVER_GIT_BLOB = "b4bccce7c97d6e69f951619aebe3d3c06237b328"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--candidate", action="append", required=True, help="label=completed/native-candidate.json")
    p.add_argument("--source-work", action="append", required=True, help="label=archived-source-work")
    p.add_argument("--frozen-driver", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    a = p.parse_args()
    candidates = dict(v.split("=", 1) for v in a.candidate)
    source_work = dict(v.split("=", 1) for v in a.source_work)
    if len(candidates) != len(a.candidate) or len(source_work) != len(a.source_work) or candidates.keys() != source_work.keys():
        raise ValueError("Unique matching candidate/source-work labels are required")
    before = a.frozen_driver.read_bytes()
    if git_blob(before) != FROZEN_DRIVER_GIT_BLOB:
        raise ValueError("Operational driver is not the exact frozen D047 input")
    text = before.decode()
    replacements = (
        ("from native_momentum_binding_005 import authenticate_binding, overlay_bound_crate, source_rows",
         "from native_momentum_binding_005 import authenticate_binding, overlay_bound_crate, source_rows, canonical_rows"),
        ('if source_rows(root) != binding["inventory"][name]:',
         'if source_rows(root) != canonical_rows(binding["inventory"][name]):'),
    )
    for old, new in replacements:
        if text.count(old) != 1:
            raise ValueError("Expected unique provenance-comparison site missing")
        text = text.replace(old, new, 1)
    after = text.encode()
    ast.parse(before)
    ast.parse(after)
    a.output.mkdir(parents=True, exist_ok=True)
    records = []
    for label, candidate in sorted(candidates.items()):
        binding = authenticate_binding(Path(candidate), Path(source_work[label]))
        rows = []
        for crate, expected in binding["inventory"].items():
            if crate == "godot-rapier-wrapper":
                continue
            actual = source_rows(binding["roots"][crate])
            indices = [i for i, (x, y) in enumerate(zip(actual, expected)) if x != y]
            if actual != canonical_rows(expected):
                raise ValueError("File identities changed, not merely their order")
            corrupted = copy.deepcopy(expected)
            corrupted[0]["sha256"] = "0" * 64
            if actual == canonical_rows(corrupted):
                raise ValueError("Changed source hash was accepted")
            try:
                canonical_rows(expected + [copy.deepcopy(expected[0])])
            except ValueError:
                duplicate_rejected = True
            else:
                raise ValueError("Duplicate inventory path was accepted")
            rows.append({"crate": crate, "files": len(actual), "direct_comparison_equal": actual == expected,
                         "canonical_comparison_equal": True, "order_mismatch_positions": len(indices),
                         "first_order_mismatch": None if not indices else {"index": indices[0], "actual": actual[indices[0]]["path"], "inventory": expected[indices[0]]["path"]},
                         "changed_hash_rejected": True, "duplicate_path_rejected": duplicate_rejected})
        if authenticate_binding(Path(candidate), Path(source_work[label]))["receipt"] != binding["receipt"]:
            raise ValueError("Authenticated inputs changed during metadata review")
        receipt = binding["receipt"]
        records.append({"label": label, "candidate_id": receipt["candidate_id"], "manifest_sha256": receipt["manifest_sha256"],
                        "build_receipt_sha256": receipt["build_receipt_sha256"], "source_inventory_sha256": receipt["source_inventory_sha256"],
                        "four_library_sha256": [x["sha256"] for x in receipt["built_libraries"]], "crates": rows})
    patch = "".join(difflib.unified_diff(before.decode().splitlines(True), after.decode().splitlines(True),
                                        fromfile="a/tools/physical/native_collision_operational_005.py",
                                        tofile="b/tools/physical/native_collision_operational_005.py"))
    for name, payload in (("frozen-operational-driver.py", before), ("corrected-operational-driver.py", after)):
        (a.output / (name + ".gz")).write_bytes(gzip.compress(payload, mtime=0))
    (a.output / "operational-canonical-order.patch").write_bytes(patch.encode())
    result = {"schema_version": 1, "status": "METADATA_ORDERING_CORRECTION_VALIDATED_NO_NEW_PHYSICS_RUN",
              "physical_source": "acad51dde37f5440f823df06dad2811389b353e2", "frozen_workflow": "66acdfbf22240e1f3ab88556cea5fd73db5d6397",
              "tool_sha256": sha(Path(__file__).read_bytes()), "before_driver_git_blob": git_blob(before), "before_driver_sha256": sha(before),
              "after_driver_git_blob": git_blob(after), "after_driver_sha256": sha(after), "patch_sha256": sha(patch.encode()),
              "original_inventory_bytes_unchanged": True, "actual_library_source_oracle_changed": False,
              "new_physical_qualification": False, "artifacts": records}
    (a.output / "operational-inventory-order-review.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({"status": result["status"], "artifacts": len(records),
                      "mismatched_direct_comparisons": sum(not r["direct_comparison_equal"] for x in records for r in x["crates"])}))


if __name__ == "__main__":
    main()

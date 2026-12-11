"""Authenticated ES005 native momentum alternatives; experimental, never selected.

The patch API is independent of wrapper, CCD and Parry corrections. It accepts
only the authenticated Rapier 0.36.1 source files and returns complete input,
patch and output identities. No executable or production addon is installed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PATCH_ROOT = ROOT / "addons/rapier/experiments/momentum-005"
MODES = ("stock", "contacts", "transport", "coupled")
CONTACT_PREFIX = "src/dynamics/solver/contact_constraint/"


def digest(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def apply_unified_patch(original: str, patch: str) -> str:
    """Apply reviewed LF unified hunks with exact context, never fuzzy matching."""
    source = original.splitlines(keepends=True)
    lines = patch.splitlines(keepends=True)
    if len(lines) < 3 or not lines[0].startswith("--- a/") or not lines[1].startswith("+++ b/"):
        raise ValueError("Expected one reviewed native source diff")
    output: list[str] = []
    consumed = 0
    index = 2
    while index < len(lines):
        header = re.fullmatch(r"@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@[^\n]*\n", lines[index])
        if header is None:
            raise ValueError("Unexpected native patch hunk header")
        old_count = int(header[2] or 1)
        new_count = int(header[4] or 1)
        old_start = int(header[1]) - int(old_count != 0)
        new_start = int(header[3]) - int(new_count != 0)
        if old_start < consumed:
            raise ValueError("Native patch hunks overlap")
        output.extend(source[consumed:old_start])
        if len(output) != new_start:
            raise ValueError("Native patch output position mismatch")
        consumed = old_start
        index += 1
        old_seen = new_seen = 0
        while index < len(lines) and not lines[index].startswith("@@ "):
            line = lines[index]
            if line[:1] not in (" ", "+", "-"):
                raise ValueError("Unsupported native patch line")
            content = line[1:]
            if line[0] in " -":
                if consumed >= len(source) or source[consumed] != content:
                    raise ValueError("Exact native patch context mismatch")
                consumed += 1
                old_seen += 1
            if line[0] in " +":
                output.append(content)
                new_seen += 1
            index += 1
        if (old_seen, new_seen) != (old_count, new_count):
            raise ValueError("Native patch hunk length mismatch")
    output.extend(source[consumed:])
    return "".join(output)


def apply_momentum_patch(crate_root: Path, mode: str = "coupled", reports: Path | None = None) -> dict:
    """Apply one independently selectable native alternative to an isolated crate.

    contacts: refresh finite-pair common-point Jacobians at every solve phase.
    transport: integrate free world angular momentum with a Lie midpoint step,
      refresh world inverse inertia and apply torque at the current orientation.
    coupled: both; required for conservation of interacting anisotropic bodies.
    stock: no changes. Native Real remains the selected crate's f32 or f64.

    All selected files are authenticated and all outputs prepared before any
    file changes. Hash mismatch never falls back to fuzzy patching. The function
    deliberately leaves CCD, collision geometry and all wrapper files alone.
    """
    if mode not in MODES:
        raise ValueError("Unknown momentum alternative: " + mode)
    crate_root = Path(crate_root).resolve()
    source_index = json.loads((PATCH_ROOT / "source-index.json").read_text(encoding="utf-8"))
    changes = []
    prepared = []
    for relative, spec in source_index["sources"].items():
        is_contact = relative.startswith(CONTACT_PREFIX)
        if mode == "stock" or (mode == "contacts" and not is_contact) or (mode == "transport" and is_contact):
            continue
        path = crate_root / relative
        original = path.read_bytes()
        if digest(original) != spec["original_sha256"]:
            raise ValueError("Exact Rapier 0.36.1 momentum source mismatch: " + relative)
        patch = (PATCH_ROOT / spec["patch"]).read_bytes()
        if digest(patch) != spec["patch_sha256"]:
            raise ValueError("Native momentum patch identity mismatch: " + spec["patch"])
        modified = apply_unified_patch(original.decode("utf-8"), patch.decode("utf-8")).encode("utf-8")
        if digest(modified) != spec["modified_sha256"]:
            raise ValueError("Native momentum output identity mismatch: " + relative)
        prepared.append((path, modified))
        changes.append({"path": relative, **spec})
    for path, modified in prepared:
        path.write_bytes(modified)
    receipt = {
        "schema_version": 1, "experiment": "native-momentum-005", "mode": mode,
        "disposition": "EXPERIMENTAL_DRAFT_HOLD", "native_real_changed": False,
        "source_index_sha256": digest((PATCH_ROOT / "source-index.json").read_bytes()),
        "changes": changes,
        "scope": "Native integration and finite-pair contact Jacobians; no script state projection",
        "limitations": [
            "Original f32 0.001 kg m2/s gates retain failures; no global selection",
            "f64 is a separately labelled precision control, not a Godot migration",
            "Multibody and locked/static/kinematic conservation require separate external reaction ledgers",
            "Gyro-disabled bodies deliberately retain the original negative-control behavior",
        ],
    }
    if reports is not None:
        reports = Path(reports)
        reports.mkdir(parents=True, exist_ok=True)
        for row in changes:
            (reports / row["patch"]).write_bytes((PATCH_ROOT / row["patch"]).read_bytes())
        (reports / "momentum-patch.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    return receipt


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("patch",))
    parser.add_argument("--crate", type=Path, required=True)
    parser.add_argument("--mode", choices=MODES, default="coupled")
    parser.add_argument("--reports", type=Path)
    args = parser.parse_args()
    print(json.dumps(apply_momentum_patch(args.crate, args.mode, args.reports), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

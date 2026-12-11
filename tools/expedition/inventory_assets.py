"""Inventory the five selected visual packs without changing their source bytes.

The checked-in manifest is independent of the integration commit identifier:
each file is bound to its original selected-donor Git blob and SHA-256. The
portable source manifest separately identifies the complete product commit.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[2]
DONOR = "5bfd274c4b246b636493f83805b0adccfd10a3c1"
OUTPUT = ROOT / "docs/expedition/assets-selected.json"


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def git(*args: str) -> str:
    return subprocess.check_output(["git", "-C", str(ROOT), *args], text=True).strip()


def generate() -> dict:
    catalogue = json.loads((ROOT / "content/architecture/catalogue.json").read_text())
    records = {}
    for line in git("ls-tree", "-r", DONOR, "--", "content/architecture").splitlines():
        attributes, relative = line.split("\t", 1)
        mode, kind, blob = attributes.split()
        if kind != "blob" or relative.endswith(".import"):
            continue
        data = (ROOT / relative).read_bytes()
        actual_blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        if actual_blob != blob:
            raise RuntimeError("Selected artwork was modified: " + relative)
        item = {"bytes": len(data), "sha256": digest(data), "selected_git_blob": blob}
        if relative.endswith(".png"):
            if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
                raise RuntimeError("Invalid source PNG: " + relative)
            item["dimensions_px"] = list(struct.unpack(">II", data[16:24]))
            item["png_colour_type"] = data[25]
        records[relative] = item
    environments = []
    structural = 0
    radiance = 0
    for row in catalogue["environments"]:
        relative = row["manifest"].removeprefix("res://")
        manifest = json.loads((ROOT / relative).read_text())
        layers = []
        for layer in manifest["layers"]:
            albedo = layer["albedo"].removeprefix("res://")
            maps = {name: path.removeprefix("res://") for name, path in layer.get("maps", {}).items()}
            for path in [albedo, *maps.values()]:
                if path not in records:
                    raise RuntimeError("Unpinned selected layer resource: " + path)
            is_radiance = layer["id"] == "astral"
            radiance += int(is_radiance)
            structural += int(not is_radiance)
            if not is_radiance and records[albedo].get("png_colour_type") not in (4, 6):
                raise RuntimeError("Structural source lost its alpha channel: " + albedo)
            layers.append({"id": layer["id"], "source_kind": "AI radiance background" if is_radiance else "transparent Blender structural plate",
                           "albedo": albedo, "maps": maps, "depth_m": layer["depth_m"],
                           "dimensions_px": records[albedo].get("dimensions_px"), "alpha_mode": layer["alpha_mode"]})
        environments.append({"id": row["id"], "title": row["title"], "manifest": relative,
                             "projection": row["projection"], "layers": layers})
    if len(environments) != 5 or structural != 20 or radiance != 5:
        raise RuntimeError("Selected collection is incomplete")
    return {"schema_version": 1, "mission": "ES-EXPEDITION-CONVERGENCE-004", "selected_visual_commit": DONOR,
            "selected_visual_tree": git("rev-parse", DONOR + "^{tree}"),
            "scope": "Canonical authored architecture, auxiliary maps, source provenance and manifests. Platform-generated texture import remaps are covered separately by the staging ledger.",
            "preservation": "Every listed file exactly matches the selected donor Git blob. No resampling or artwork replacement.",
            "structural_plates": structural, "radiance_backgrounds": radiance,
            "environments": environments, "files": records}


def check() -> dict:
    record = json.loads(OUTPUT.read_text())
    for relative, expected in record["files"].items():
        path = ROOT / relative
        data = path.read_bytes()
        if len(data) != expected["bytes"] or digest(data) != expected["sha256"]:
            raise RuntimeError("Source asset manifest mismatch: " + relative)
    return {"status": "PASS", "assets": len(record["files"]), "structural_plates": record["structural_plates"],
            "radiance_backgrounds": record["radiance_backgrounds"], "manifest_sha256": digest(OUTPUT.read_bytes())}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="Regenerate from authenticated selected-donor Git objects")
    args = parser.parse_args()
    if args.write:
        OUTPUT.write_text(json.dumps(generate(), indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps(check(), indent=2))

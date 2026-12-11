"""Verify the immutable predecessor art plus actual ES006 native image inventory."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
BASELINE = "5bfd274c4b246b636493f83805b0adccfd10a3c1"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "out/environmental006/asset-preservation.json")
    args = parser.parse_args()
    checks = []
    def check(ok, reason, **detail):
        checks.append({"passed": bool(ok), "reason": reason, **detail})
    records = subprocess.check_output(["git", "ls-tree", "-rz", BASELINE, "content/architecture"], cwd=ROOT).split(b"\0")
    preserved = 0
    for record in records:
        if not record:
            continue
        prefix, name = record.split(b"\t", 1)
        mode, kind, expected = prefix.decode().split()
        name = name.decode()
        # Imported remaps can be OS-specific; the exact artwork/manifests are the preservation gate.
        if name.endswith(".import"):
            continue
        path = ROOT / name
        actual = subprocess.check_output(["git", "hash-object", "--", name], cwd=ROOT).decode().strip() if path.is_file() else "MISSING"
        check(actual == expected, "Predecessor file retains its canonical bytes", path=name, expected=expected, actual=actual)
        preserved += 1
    catalogue = json.loads((ROOT / "content/environments_006/catalogue.json").read_text(encoding="utf-8"))
    check(len(catalogue["environments"]) == 5, "Exactly five main expansion locations")
    human = [x for x in catalogue["environments"] if x.get("classification") == "human_scale_interior"]
    check(len(human) >= 2, "At least two explicitly human-scale interiors")
    check(any(x.get("classification") == "exterior_industrial" for x in catalogue["environments"]), "A distinct exterior industrial location is present")
    images = []
    for entry in catalogue["environments"]:
        root = ROOT / entry["manifest"].removeprefix("res://")
        manifest = json.loads(root.read_text(encoding="utf-8"))
        check(manifest["environment_id"] == entry["environment_id"], "Catalogue and environment identities agree", id=entry["id"])
        dims = tuple(entry["native_dimensions_px"])
        for key in ("machinery", "spatial"):
            check((ROOT / entry[key].removeprefix("res://")).is_file(), "Required authored sidecar exists", id=entry["id"], sidecar=key)
        source = root.parent / "source.png"
        with Image.open(source) as image:
            check(image.size == dims, "Original source dimensions are preserved", id=entry["id"], dimensions=list(image.size))
        for path in sorted(root.parent.glob("*.png")):
            with Image.open(path) as image:
                check(image.size == dims, "Full-frame layer retains native source coordinates", path=str(path.relative_to(ROOT)), dimensions=list(image.size))
                images.append({"path": str(path.relative_to(ROOT)), "width": image.width, "height": image.height,
                               "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "bytes": path.stat().st_size})
        for layer in manifest["layers"]:
            check("depth" not in layer.get("maps", {}), "Uncalibrated generated art has no asserted metric depth map", id=entry["id"], layer=layer["id"])
    receipt = {"schema_version": 1, "checks": checks, "preserved_predecessor_files": preserved,
               "images": images, "source_image_bytes": sum(x["bytes"] for x in images),
               "status": "PASS" if all(x["passed"] for x in checks) else "FAIL"}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"status": receipt["status"], "checks": len(checks), "preserved_predecessor_files": preserved}))
    return 0 if receipt["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())

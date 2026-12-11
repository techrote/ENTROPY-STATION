"""Inspect actual PNG bytes written by compositor-alpha-probe.py. Requires Pillow."""
from pathlib import Path
import hashlib
import json
import sys

from PIL import Image


root = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/es-alpha-probe").resolve()
report = json.loads((root / "recipe-receipt.json").read_text())
report["observations"] = []
for name in report["files"]:
    path = root / name
    image = Image.open(path).convert("RGBA")
    opaque = image.getpixel(tuple(report["opaque_pixel_xy_top_left"]))
    partial = image.getpixel(tuple(report["partial_pixel_xy_top_left"]))
    colour_matches = max(abs(opaque[channel] - partial[channel]) for channel in range(3)) <= 3
    coverage_matches = opaque[3] == 255 and 60 <= partial[3] <= 68
    source_matches = True
    if name.startswith("raw"):
        source_matches = max(
            abs(opaque[channel] - round(report["source_linear_rgba"][channel] * 255))
            for channel in range(3)
        ) <= 2
    report["observations"].append({
        "file": name,
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "size": list(image.size),
        "opaque_rgba": opaque,
        "partial_rgba": partial,
        "pass": colour_matches and coverage_matches and source_matches,
    })
report["pass"] = all(item["pass"] for item in report["observations"])
report["measurement_kind"] = "Blender CPU file-output alpha convention, not Godot or hardware performance"
report["recipe_sha256"] = hashlib.sha256(Path(__file__).with_name("compositor-alpha-probe.py").read_bytes()).hexdigest()
report["checker_sha256"] = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
(root / "alpha-file-witness.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps(report, indent=2))
raise SystemExit(0 if report["pass"] else 1)

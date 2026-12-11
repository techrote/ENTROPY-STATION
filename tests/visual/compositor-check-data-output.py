"""Independently check Blender data-output PNG bytes using Pillow, not Blender APIs."""
from pathlib import Path
import hashlib
import json
import sys

from PIL import Image


root = Path(sys.argv[1]).resolve()
recipe = json.loads((root / "recipe-receipt.json").read_text())
checks = []
for output in recipe["outputs"]:
    file = root / output["file"]
    image = Image.open(file).convert("RGB")
    expected = recipe["source_colour_rgba"] if file.name.startswith("colour") else [[v] * 3 for v in recipe["source_scalar"]]
    observed = [image.getpixel(tuple(point)) for point in recipe["opaque_pixel_xy_top_left"]]
    maximum_error = max(abs(actual - wanted * 255) for rgb, source in zip(observed, expected) for actual, wanted in zip(rgb, source[:3]))
    checks.append({
        "file": file.name, "pixels_rgb": observed,
        "maximum_error_code_values": maximum_error,
        "pass": maximum_error <= 1,
        "sha256": hashlib.sha256(file.read_bytes()).hexdigest(),
    })
report = {
    "probe": recipe["probe"], "blender_version": recipe["blender_version"],
    "recipe_sha256": recipe["recipe_sha256"],
    "checks": checks, "pass": all(check["pass"] for check in checks),
    "scope": "Raw colour/scalar file-output calibration; not Godot rendering or GPU performance.",
}
(root / "verified-pixels.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps(report))
sys.exit(0 if report["pass"] else 1)

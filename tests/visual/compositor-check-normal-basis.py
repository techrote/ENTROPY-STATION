"""Check known unit-normal bytes independently of Blender after oblique rendering."""
from pathlib import Path
import hashlib
import json
import math
import sys

from PIL import Image


root = Path(sys.argv[1]).resolve()
recipe = json.loads((root / "recipe-receipt.json").read_text())
path = root / recipe["normal_file"]
image = Image.open(path).convert("RGB")
checks = []
for expected in recipe["expected"]:
    rgb = image.getpixel(tuple(expected["pixel_xy_top_left"]))
    error = max(abs(actual - target * 255) for actual, target in zip(rgb, expected["encoded_linear_rgb"]))
    decoded = [channel / 255 * 2 - 1 for channel in rgb]
    length = math.sqrt(sum(value * value for value in decoded))
    checks.append({
        "world_normal": expected["world_normal"], "camera_normal": expected["camera_normal"],
        "pixel_rgb": rgb, "maximum_error_code_values": error, "decoded_length": length,
        "pass": error <= 1.0 and abs(length - 1.0) < 0.02,
    })
report = {
    "probe": recipe["probe"], "recipe_sha256": recipe["recipe_sha256"],
    "normal_png_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
    "checks": checks, "pass": all(check["pass"] for check in checks),
}
(root / "verified-pixels.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps(report))
sys.exit(0 if report["pass"] else 1)

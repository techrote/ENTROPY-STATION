#!/usr/bin/env python3
"""Bounded rendered quality observation; never a hardware acceptance gate."""
from __future__ import annotations

import argparse
import hashlib
import html
import json
import os
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "presentation/exhibition"))
from run_checks import run
from source_identity import snapshot_source


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("ES_GODOT", "godot"))
    parser.add_argument("--output", type=Path, default=ROOT / "out/quality-evidence")
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    receipt = {
        "schema_version": 1, "scope": "Actual software Vulkan quality observation",
        "representative_art_base_commit": "6b306695b6d14f1b36398491d625c2edb09b3386",
        "hardware_performance_acceptance": "NOT_CLAIMED", "tests": [],
        "source_verification_start": snapshot_source(ROOT)
    }
    initial = receipt["source_verification_start"]
    receipt.update(source_commit=initial["source_commit"], source_tree=initial["source_tree"],
                   source_dirty=not initial["canonical_source_clean"])
    tests = receipt["tests"]
    headless = [args.godot, "--headless", "--audio-driver", "Dummy", "--path", str(ROOT)]
    tests.append(run(headless + ["--editor", "--import"], "native-import", out, 360))
    base = [args.godot, "--audio-driver", "Dummy", "--path", str(ROOT),
            "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
            "--resolution", "1920x1080", "--disable-vsync"]
    benchmark = base + ["--script", "res://presentation/telemetry/exhibition_benchmark.gd",
                       "--", "--seconds=60", "--warmup=5", "--environment=0", "--sweep-quality",
                       "--output=" + str(out / "benchmark")]
    tests.append(run(benchmark, "quality-benchmark", out, 600))
    tests.append(run(base + ["--script", "res://tests/visual/fx_quality_views.gd", "--",
                            "--output=" + str(out / "views")],
                     "quality-matched-views", out, 300))
    # Analyze the exact whole population. The wrapper source identity is persisted
    # before analysis so the UNRECORDED checkout identity can be honestly bound.
    receipt["status"] = "IN_PROGRESS"
    qualification = out / "quality_qualification.json"
    qualification.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    tests.append(run([sys.executable, "presentation/telemetry/analyze_benchmark.py",
                      str(out / "benchmark/benchmark_index.json"), "--output", str(out / "analysis"),
                      "--qualification", str(qualification)], "quality-trace-analysis", out, 120))
    views = []
    try:
        record = json.loads((out / "views/quality_views.json").read_text(encoding="utf-8"))
        if record["status"] != "PASS":
            raise ValueError("Matched-view probe failed")
        views = record["views"]
        if [v["quality"] for v in views] != ["full", "balanced", "performance"]:
            raise ValueError("All three profiles must be present in order")
        preserved = ("environment_id", "layer_count", "unique_textures",
                     "logical_rgba8_texture_bytes", "full_resolution_layer_viewports")
        reference = {k: views[0]["compositor"][k] for k in preserved}
        for view in views:
            image = out / "views" / view["image"]
            data = image.read_bytes()
            if hashlib.sha256(data).hexdigest() != view["image_sha256"]:
                raise ValueError("Rendered image digest mismatch")
            if data[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", data[16:24]) != (1920, 1080):
                raise ValueError("Rendered PNG is not actual full HD")
            if {k: view["compositor"][k] for k in preserved} != reference:
                raise ValueError("Quality profile changed environmental artwork residency or layer count")
            fx = view["spatial_fx"]
            if not fx["enabled"] or fx["particle_capacity"] > fx["particle_budget"] or fx["light_capacity"] > fx["light_budget"]:
                raise ValueError("Effects disabled or capacity exceeds quality budget")
        tests.append({"name": "matched-view-artwork-and-capacity-invariants", "passed": True,
                      "profiles": len(views), "preserved_artwork": reference})
    except (OSError, ValueError, KeyError, TypeError, struct.error) as exc:
        tests.append({"name": "matched-view-artwork-and-capacity-invariants", "passed": False,
                      "error": str(exc)})
    final = snapshot_source(ROOT)
    receipt["source_verification_end"] = final
    unchanged = (initial["canonical_source_clean"] and final["canonical_source_clean"] and
                 initial["source_commit"] == final["source_commit"] and
                 initial["source_tree"] == final["source_tree"] and
                 initial["canonical_inventory_sha256"] == final["canonical_inventory_sha256"])
    tests.append({"name": "source-identity", "passed": unchanged})
    receipt["status"] = "PASS" if all(t["passed"] for t in tests) else "FAIL"
    qualification.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    # The report references the final, immutable qualification receipt. It is not
    # a rendering rerun and it never changes the already-acquired samples.
    if (out / "benchmark/benchmark_index.json").is_file():
        from importlib.util import spec_from_file_location, module_from_spec
        spec = spec_from_file_location("quality_campaign_analysis", ROOT / "presentation/telemetry/analyze_benchmark.py")
        module = module_from_spec(spec)
        sys.modules[spec.name] = module
        spec.loader.exec_module(module)
        try:
            analyzed = module.analyze(out / "benchmark/benchmark_index.json", qualification_path=qualification)
            module.write_reports(analyzed, out / "final-analysis")
        except (module.TraceError, OSError) as exc:
            receipt["analysis_final_error"] = str(exc)
            receipt["status"] = "FAIL"
            qualification.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    cards = []
    for view in views:
        fx = view["spatial_fx"]
        cards.append('<section><h2>' + html.escape(view["quality"]) + '</h2><img src="views/' +
                     html.escape(view["image"], quote=True) + '" alt="Ossuary matched profile view"><p>' +
                     str(fx["particle_capacity"]) + ' particle slots; ' + str(fx["light_capacity"]) +
                     ' local light slots; volumetric fog ' + str(view["volumetric_fog_enabled"]) +
                     '. All environmental source textures retained.</p></section>')
    page = """<!doctype html><meta charset="utf-8"><title>Entropy Station quality observations</title>
<style>body{margin:3rem;background:#10191c;color:#dfdfd5;font:18px system-ui}img{width:100%;height:auto}
main{display:grid;grid-template-columns:repeat(auto-fit,minmax(380px,1fr));gap:1.5rem}a{color:#a7dbd2}</style>
<h1>Ossuary Conduit — quality observations</h1><p>Actual software Vulkan images at 1920 × 1080.
Camera, actor and survey-light poses match. Particles advance independently. These separate images are
not benchmark frame captures. Software driver timings do not qualify the owner GPU target.</p>
<p><a href="final-analysis/summary.md">Exact whole-campaign metrics</a> ·
<a href="quality_qualification.json">Source and checks</a> ·
<a href="benchmark/benchmark_index.json">Raw trace index</a></p><main>""" + "".join(cards) + "</main>"
    (out / "index.html").write_text(page, encoding="utf-8")
    print(json.dumps({"status": receipt["status"], "source_commit": receipt["source_commit"],
                      "output": str(out), "hardware_performance_acceptance": "NOT_CLAIMED"}))
    return 0 if receipt["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())

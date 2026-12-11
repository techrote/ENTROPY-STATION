"""Build an offline evidence gallery from actual Godot PNGs and exact-source receipts.

No images are generated, resized, recoloured or substituted. Both successful and
adverse captures remain available. Run after run_checks.py --render.
"""
from __future__ import annotations
import argparse
import hashlib
import html
import json
from pathlib import Path
import struct
import shutil
from urllib.parse import quote

def read_json(path):
    if not path.is_file():
        return {}
    return json.loads(path.read_text(encoding="utf-8"))

def digest(path):
    value = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(chunk)
    return value.hexdigest()

def safe_image(root, path):
    resolved = path.resolve()
    if path.is_symlink() or not resolved.is_relative_to(root):
        raise ValueError("Evidence image leaves its root: " + str(path))
    with path.open("rb") as stream:
        header = stream.read(24)
    if len(header) != 24 or header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
        raise ValueError("Expected an actual PNG: " + str(path))
    width, height = struct.unpack(">II", header[16:24])
    if not 0 < width <= 16384 or not 0 < height <= 16384:
        raise ValueError("Evidence image dimensions exceed reviewed bounds")
    return width, height

def e(value):
    return html.escape(str(value), quote=True)

def image_url(relative):
    return "../" + quote(relative, safe="/-_.")  # index.html is in evidence/gallery/

def stage_art_comparisons(evidence_root):
    source_root = Path(__file__).resolve().parents[2]
    index = source_root / "art_source/evidence/refinement-selection/comparison-sources.json"
    if not index.is_file():
        return {}
    value = read_json(index)
    rows = value.get("images", [])
    if not isinstance(rows, list) or len(rows) > 16:
        raise ValueError("Invalid art comparison inventory")
    destination = evidence_root / "art-comparison"
    destination.mkdir(exist_ok=True)
    result = {}
    for row in rows:
        name = row["output"]
        if Path(name).name != name or not name.endswith(".png") or "\\" in name:
            raise ValueError("Unsafe art comparison output")
        source = source_root / row["source_path"]
        safe_image(source_root, source)
        if source.stat().st_size > 16 * 1024 * 1024:
            raise ValueError("Art comparison source exceeds 16 MiB")
        if "art-comparison/" + name in result:
            raise ValueError("Duplicate art comparison output")
        data = source.read_bytes()
        git_blob = hashlib.sha1(b"blob " + str(len(data)).encode("ascii") + bytes([0]) + data).hexdigest()
        if git_blob != row["git_blob"]:
            raise ValueError("Art comparison differs from its authenticated Git blob")
        shutil.copyfile(source, destination / name)
        result["art-comparison/" + name] = row
    (destination / "comparison-sources.json").write_text(json.dumps(value, indent=2) + chr(10), encoding="utf-8")
    return result

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--evidence", type=Path, required=True)
    args = parser.parse_args()
    root = args.evidence.resolve()
    art_sources = stage_art_comparisons(root)
    qualification = read_json(root / "qualification.json")
    analysis = read_json(root / "analysis/analysis.json")
    exhibition = read_json(root / "exhibition/exhibition-render.json")
    captions = {item["file"]: item for item in exhibition.get("images", [])}
    paths = sorted(path for group in ("exhibition", "compositor", "fx", "donor", "motion", "inspection", "tug", "tug-integration", "authoring", "benchmark", "art-comparison")
                   for path in (root / group).glob("*.png"))
    if not paths:
        raise RuntimeError("No actual rendered PNGs exist; refusing an empty evidence gallery")
    if len(paths) > 256 or sum(p.stat().st_size for p in paths) > 512 * 1024 * 1024:
        raise RuntimeError("Evidence gallery exceeds reviewed image count/size")
    images = []
    for path in paths:
        width, height = safe_image(root, path)
        relative = path.relative_to(root).as_posix()
        source = captions.get(path.name, {}) if relative.startswith("exhibition/") else art_sources.get(relative, {})
        images.append({"file": relative, "bytes": path.stat().st_size,
                       "sha256": digest(path), "width": width, "height": height,
                       "purpose": source.get("purpose", path.stem.replace("-", " ").replace("_", " ")),
                       "environment_id": source.get("environment_id"),
                       "quality": source.get("quality"),
                       "decoded_pixel_sha256": source.get("decoded_pixel_sha256"),
                       "historical_source": art_sources.get(relative)})
    by_file = {item["file"]: item for item in images}
    selected = [item for item in images if item["file"].startswith("exhibition/")
                and Path(item["file"]).name[:2].isdigit()]
    renderer = exhibition.get("renderer", {})
    status = qualification.get("status", "INCOMPLETE")
    source = qualification.get("source_commit", "unrecorded")
    tree = qualification.get("source_tree", "unrecorded")
    comparisons = [
        ("authoring/04-normal-former-filmic.png", "authoring/06-normal-actual-control.png",
         "Authoring dock map display", "Former Filmic response", "Actual neutral selector",
         "The real authoring control restores neutral display; the selected normal image matches an independent reference. These preview images retain their native dimensions."),
        ("tug/06-tug-near-layer-hidden.png", "tug/07-tug-behind-near-coupling.png",
         "Survey craft and foreground coverage", "Foreground layer hidden", "Foreground coupling restored",
         "The same original live hull passes behind an independently rendered docking coupling in the shared scene depth buffer."),
        ("tug-integration/02-exterior-effects-off.png", "tug-integration/03-exterior-without-tug-control.png",
         "Effects control retains the hull", "Effects off, hull retained", "Hull hidden control",
         "Actual exhibition controls stop exhaust and illumination while retaining the vessel. The separate hidden-hull control makes its remaining contribution visible."),
        ("art-comparison/exterior-before.png", "art-comparison/exterior-selected.png",
         "Exterior art refinement", "Prior repeated docking posts", "Selected fractured structure",
         "Matched camera, actor and light with effects disabled. The unchanged painted orbital vista is framed by sparse independently rendered docking structures."),
        ("art-comparison/habitat-before.png", "art-comparison/habitat-selected.png",
         "Habitat art refinement", "Prior full-HD art", "Selected refinement",
         "Unchanged painted vista; deliberately revised Blender geometry and lighting. Live particle phases are not locked."),
        ("art-comparison/vault-before.png", "art-comparison/vault-selected.png",
         "Vault art refinement", "Prior full-HD art", "Selected refinement",
         "The bright radial wheel and repeated lamps give way to asymmetric framing. Actual source revisions remain in the image inventory."),
        ("inspection/03-normal-presentation-contaminated.png", "inspection/04-normal-neutral-inspection.png",
         "Corrected map inspection", "Adverse presentation control", "Neutral data view",
         "The control deliberately enables cinematic tone mapping, fog and colour adjustment. The corrected image is byte-identical to an independent neutral reference."),
        ("exhibition/relight-left.png", "exhibition/relight-right.png",
         "Moving local illumination", "Survey light at left", "Survey light at right",
         "The source artwork and geometry are identical. Effects are disabled for the lighting comparison."),
        ("donor/03-intact-actors-behind.png", "donor/04-breached-actors-behind.png",
         "Independent donor: real alpha opening", "Intact bridge", "Breach reveals rear actor",
         "Unchanged donor pixels. Known ramp and terminal redraw differences remain; this is not a seamless damage-state asset."),
        ("donor/04-breached-actors-behind.png", "donor/05-breached-actors-front.png",
         "Independent donor: actor depth", "Actors behind bridge", "Actors in front",
         "Genuine 3D markers share the environment depth buffer."),
        ("donor/02-breached-no-actors.png", "donor/06-breached-blend-comparison.png",
         "Coverage alternatives", "Cutout coverage", "Blended coverage",
         "Different transparency policies using the same source PNG."),
    ]
    valid_comparisons = [pair for pair in comparisons if pair[0] in by_file and pair[1] in by_file]
    def card(item):
        return ('<figure class="capture"><a href="' + e(image_url(item["file"])) + '" target="_blank" rel="noopener">'
                '<img loading="lazy" src="' + e(image_url(item["file"])) + '" width="' + str(item["width"]) +
                '" height="' + str(item["height"]) + '" alt="' + e(item["purpose"]) + '"></a><figcaption><strong>' +
                e(item["environment_id"] or Path(item["file"]).stem.replace("-", " ")) + '</strong><p>' +
                e(item["purpose"]) + '</p><small>' + e(str(item["width"]) + " × " + str(item["height"])) +
                ' · ' + e(item["file"]) + '</small></figcaption></figure>')
    compare_html = []
    for first, second, title, left, right, note in valid_comparisons:
        a, b = by_file[first], by_file[second]
        if (a["width"], a["height"]) != (b["width"], b["height"]):
            raise ValueError("Matched comparison dimensions disagree")
        compare_html.append('<article class="comparison"><h3>' + e(title) + '</h3><div class="compare" style="--reveal:50%">'
            '<img src="' + e(image_url(first)) + '" width="' + str(a["width"]) + '" height="' + str(a["height"]) +
            '" alt="' + e(left) + '"><img class="after" src="' + e(image_url(second)) + '" alt="' + e(right) +
            '"><span class="divider"></span></div><label class="slider"><span>' + e(left) +
            '</span><input type="range" min="0" max="100" value="50" aria-label="' + e(title) +
            ' comparison boundary"><span>' + e(right) + '</span></label><p>' + e(note) + '</p></article>')
    records = []
    for group, title in (("exhibition", "Surface maps and presentation"),
                         ("compositor", "Projection, coverage and calibrated data"),
                         ("fx", "Spatial effects at actual depth"),
                         ("donor", "Independent donor and preserved adverse results"),
                         ("motion", "Fractional camera motion and actor coverage"),
                         ("inspection", "Neutral data inspection and preserved adverse control"),
                         ("tug", "Original survey tug and completed-pose integration"),
                         ("tug-integration", "Survey tug inside the shipped exhibition"),
                         ("authoring", "Actual authoring preview and editor controls"),
                         ("art-comparison", "Preserved art alternatives"),
                         ("benchmark", "Sustained benchmark captures")):
        subset = [item for item in images if item["file"].startswith(group + "/") and item not in selected]
        if subset:
            viewer = '<p><a href="../motion/motion-viewer.html">Open the paused, manual phase viewer</a></p>' if group == "motion" and (root / "motion/motion-viewer.html").is_file() else ""
            records.append('<details><summary>' + e(title) + ' <small>(' + str(len(subset)) +
                           ' images)</small></summary>' + viewer + '<div class="grid">' +
                           "".join(card(item) for item in subset) + '</div></details>')
    tests = "".join('<tr><td>' + e(test["name"]) + '</td><td>' +
                    ("PASS" if test.get("passed") else "FAIL") + '</td><td>' +
                    e(test.get("elapsed_s", "")) + '</td></tr>' for test in qualification.get("tests", []))
    analysis_link = ('<p><a href="../analysis/summary.md">Verified raw-frame analysis</a> · <a href="../analysis/analysis.json">Analysis JSON</a> · <span>' + e(analysis.get("analysis_status", "unrecorded")) + '</span></p>') if analysis else ""
    style = """
:root{color-scheme:dark;--bg:#0b1215;--panel:#132026;--line:#30434a;--ink:#e6e4d8;--muted:#b3bcb9;--accent:#8ec1b8}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.6 system-ui,sans-serif}
header,main,footer{max-width:1400px;margin:auto;padding:32px}header{padding-top:60px;border-bottom:1px solid var(--line)}
.kicker{color:var(--accent);letter-spacing:.14em;font-size:.8rem}h1{font-size:clamp(2rem,5vw,4rem);line-height:1.1;margin:.25em 0}
h2{font-size:1.8rem;margin:2em 0 .7em}h3{margin:.4em 0}.intro{max-width:900px;color:var(--muted)}
.chips{display:flex;flex-wrap:wrap;gap:8px}.chips span{border:1px solid var(--line);padding:6px 12px;border-radius:3px;font-size:.8rem}
a{color:var(--accent)}nav{display:flex;flex-wrap:wrap;gap:20px;margin-top:25px}.grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:24px}
.capture{margin:0;background:var(--panel);border:1px solid var(--line)}.capture img{display:block;width:100%;height:auto}
figcaption{padding:16px}figcaption p{font-size:.9rem;color:var(--muted);margin:.4em 0}small{color:var(--muted);overflow-wrap:anywhere}
.comparison{padding:20px;margin:24px 0;background:var(--panel);border:1px solid var(--line)}.comparison p{color:var(--muted)}
.compare{position:relative;overflow:hidden;background:#050708}.compare img{display:block;width:100%;height:auto}.compare .after{position:absolute;inset:0;clip-path:inset(0 0 0 var(--reveal))}
.divider{position:absolute;top:0;bottom:0;left:var(--reveal);width:2px;background:#e8d9a0;pointer-events:none}
.slider{display:flex;gap:16px;align-items:center;margin-top:14px;font-size:.85rem}.slider input{flex:1;min-width:80px;accent-color:var(--accent)}
details{border-top:1px solid var(--line);padding:20px 0}summary{cursor:pointer;font-size:1.1rem;margin-bottom:14px}
table{width:100%;border-collapse:collapse;font-size:.9rem}td,th{text-align:left;padding:8px;border-bottom:1px solid var(--line)}
code{font-size:.85rem;overflow-wrap:anywhere}footer{color:var(--muted);border-top:1px solid var(--line)}
@media(max-width:760px){header,main,footer{padding:24px}.grid{grid-template-columns:1fr}.slider{gap:8px;font-size:.75rem}}
"""
    page = """<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>ENTROPY STATION — rendered evidence</title><style>""" + style + """</style></head><body><header>
<div class="kicker">ES-LAYERED-VISUAL-RENAISSANCE-002 · DRAFT / HOLD</div>
<h1>The Sepulchral Anchorage</h1><p class="intro">Actual Godot captures and labelled comparison sheets for pre-rendered orbital architecture, live actors and spatial effects.
This offline gallery preserves the rendered pixels and their source receipts. It is a review surface, not a simulation or a performance certification.</p>
<div class="chips"><span>Qualification: """ + e(status) + "</span><span>" + e(renderer.get("classification", "unclassified renderer")) + \
        "</span><span>" + str(len(images)) + """ PNG evidence images</span><span>Hardware acceptance: pending</span></div>
<nav><a href="#collection">Five environments</a><a href="#comparisons">Matched comparisons</a><a href="#records">Diagnostic records</a><a href="#identity">Source and gates</a></nav>
</header><main><section id="collection"><h2>Five environments</h2><p>Open any image to inspect its unchanged native pixels.</p><div class="grid">""" + \
        "".join(card(item) for item in selected) + """</div></section><section id="comparisons"><h2>Matched comparisons</h2>
<p>Drag each boundary or use the keyboard on its slider. Source limitations are retained in the captions.</p>""" + \
        "".join(compare_html) + """</section><section id="records"><h2>Diagnostic records</h2>""" + "".join(records) + \
        """</section><section id="identity"><h2>Source and qualification</h2><p>Commit <code>""" + e(source) + \
        "</code><br>Tree <code>" + e(tree) + "</code><br>Adapter <code>" + e(renderer.get("adapter", "unrecorded")) + \
        """</code></p><p><a href="../qualification.json">Exact-source qualification receipt</a> · <a href="gallery-manifest.json">Image byte inventory</a> ·
<a href="../exhibition/exhibition-render.json">Exhibition capture record</a> · <a href="../benchmark/benchmark_index.json">Benchmark campaign index</a></p>
<table><thead><tr><th>Gate</th><th>Result</th><th>Elapsed seconds</th></tr></thead><tbody>""" + tests + \
        """</tbody></table>""" + analysis_link + """<p>Elapsed gate time is not gameplay frame time. Software-rendered and headless evidence never qualify the owner TITAN RTX target.</p>
</section></main><footer>All images remain original PNG files beside this gallery. No image generation, resampling, colour alteration or concealed replacement occurs here.
Baked environmental colour is relit artistically; geometry-derived auxiliary channels and unmeasured AI artwork have different provenance.</footer>
<script>document.querySelectorAll('.slider input').forEach(input=>input.addEventListener('input',()=>input.closest('.comparison').querySelector('.compare').style.setProperty('--reveal',input.value+'%')));</script>
</body></html>
"""
    output = root / "gallery"
    output.mkdir(exist_ok=True)
    (output / "index.html").write_text(page, encoding="utf-8")
    manifest = {"schema_version": 1, "source_commit": source, "source_tree": tree,
                "qualification_status": status, "renderer": renderer,
                "hardware_acceptance": False, "images": images,
                "trace_analysis_status": analysis.get("analysis_status", "NOT_RECORDED"),
                "comparison_count": len(valid_comparisons),
                "source_pixels_modified": False}
    (output / "gallery-manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"gallery": str(output / "index.html"), "images": len(images),
                      "comparisons": len(valid_comparisons), "source_commit": source}))

if __name__ == "__main__":
    main()

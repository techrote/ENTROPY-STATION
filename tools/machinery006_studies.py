#!/usr/bin/env python3
"""Copy two unchanged, explicitly unqualified atlas donors into isolated mechanism labs.

These are not new production environments. The neutral SVG stands are original
diagnostic geometry, and the original PNG pixels, framing and alpha are preserved.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
from PIL import Image
from passage006_authoring import clearance_for

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "content/environments_006/studies"

def write(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n")

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--atlas", type=Path, required=True)
    args = parser.parse_args()
    atlas = args.atlas.resolve()
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=atlas, text=True).strip()
    items = [
        ("pale_switchyard", "Pale Switchyard · Fixed-pivot study", "experiments/layer-separation/2026-12-11T0720Z-pale-second-mirror/second-mirror.rgba.png", "mirror.png", "pale_switchyard_mirror", "mirror"),
        ("breath_cistern", "Breath Cistern · State-interface study", "experiments/layer-separation/2026-12-11T0820Z-breath-cistern-membrane/torn-flap.rgba.png", "membrane.png", "breath_cistern_membrane", "membrane"),
    ]
    catalogue = {"schema_version": 1, "collection_id": "es:006_machinery_diagnostic_studies",
                 "title": "Unqualified Donors / Explicit State Laboratories", "production_locations": False, "environments": []}
    for slug, title, source_path, filename, machine_id, kind in items:
        folder = BASE / slug
        folder.mkdir(parents=True, exist_ok=True)
        source = atlas / source_path
        shutil.copyfile(source, folder / filename)
        im = Image.open(source)
        width, height = im.size
        extent = [width / 100, height / 100]
        env_id = f"es:{slug}_study"
        prefix = f"res://content/environments_006/studies/{slug}/"
        # Match the authored laboratory surface line in the spatial sidecars.
        # The former -160 artwork line sat 15px below the actual actor lane.
        floor = height - 175
        stand = f'<path d="M 866 408 L 866 {floor} M 800 {floor} L 932 {floor}" fill="none" stroke="#77828c" stroke-width="8"/><circle cx="866" cy="408" r="12" fill="#d9c5a2"/>' if kind == "mirror" else '<path d="M 618 606 L 948 628" fill="none" stroke="#b9a58a" stroke-width="7"/>'
        grid = "".join(f'<path d="M{x} 0V{height}" stroke="#293841" stroke-width="1"/>' for x in range(0, width, 80))
        grid += "".join(f'<path d="M0 {y}H{width}" stroke="#293841" stroke-width="1"/>' for y in range(0, height, 80))
        (folder / "neutral_stage.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}"><rect width="{width}" height="{height}" fill="#17242c"/>{grid}<path d="M0 {floor}H{width}" stroke="#8b9a9e" stroke-width="4"/>{stand}</svg>\n')
        limits = ["An isolated contract laboratory, not a playable atlas location or a qualified source-image separation.",
                  "Native PNG donor bytes are unchanged; no measured metric depth, optical transmission or physical mechanics is claimed."]
        if kind == "mirror":
            limits += ["The atlas leaf is a redraw with predominantly partial alpha. Its full-scene registration remains unqualified.",
                       "The image-plane pivot is explicit and mechanically fixed in this laboratory; the receiver gate is an authored angle demonstration, not ray-traced optics."]
        else:
            limits += ["The flap is a detached redraw with low-alpha contamination outside its main silhouette. It is not a registered replacement for the original canopy.",
                       "The logical fixture pressure boundary is distinct from this translucent card. Equalize unlocks its lab actuator; no gas flow or pressure load is simulated.",
                       "Retraction translates the separate carrier. It is not a qualified interpolated full-membrane endpoint.",
                       "Explicit laboratory staging lowers the unchanged carrier by 2.7 art-plane metres and raises it 2.2 metres over its travel; the fixed hanger is shifted by the matching 270 source pixels. This aligns visible obstruction and the authored actor lane, not a reconstructed source canopy."]
        manifest = {"schema_version": 2, "environment_id": env_id, "title": title,
                    "description": "Explicit laboratory stage around an isolated unqualified donor. " + " ".join(limits[2:]),
                    "projection": "side", "extent_m": extent,
                    "camera": {"position_m": [0, 0, 32], "target_m": [0, 0, 0], "up_xyz": [0, 1, 0],
                               "vertical_size_m": extent[1], "near_m": 0.05, "far_m": 200},
                    "layers": [{"id": "neutral_diagnostic_stand", "depth_m": 2.0, "order": 0,
                                "alpha_mode": "opaque", "albedo": prefix + "neutral_stage.svg", "parallax": 1.0,
                                "dimensions_px": [width, height], "color_space": "srgb", "surface_kind": "baked_lit_color",
                                "lit": False, "maps": {}, "map_color_spaces": {}}],
                    "colliders": [], "anchors": [], "lights": [], "fx_regions": [], "connections": [],
                    "provenance": {"type": "unqualified_atlas_donor_in_original_diagnostic_geometry", "rights": "Original owner artwork from techrote/entsta-maps; no third-party art.",
                                   "atlas_commit": revision, "source_path": source_path,
                                   "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
                                   "native_dimensions_px": [width, height], "alpha": "straight",
                                   "alpha_notes": "Retained donor as supplied; digital coverage, not a measured optical transmission model.",
                                   "camera_limits": {"minimum_zoom": 1.04, "pan_fraction_of_extent": [0.01, 0.01]},
                                   "auxiliary_truth": "No auxiliary maps, no metric depth; independent art-plane staging only.",
                                   "machinery_sidecar": prefix + "machinery.json",
                                   "spatial_sidecar": f"res://content/spatial_006/{slug}_study.json", "limits": limits}}
        write(folder / "environment.json", manifest)
        comp = {"id": kind + "_donor", "albedo": prefix + filename, "dimensions_px": [width, height],
                "extent_m": extent, "depth_m": 0.0, "parallax": 1.0, "alpha_mode": "blend",
                "surface_kind": "baked_lit_color", "baked_preserve": 0.9, "relight_strength": 0.15,
                "registration": "unqualified approximate atlas donor; explicit authored laboratory placement"}
        if kind == "mirror":
            comp.update(motion="rotation", field="angle_rad", pivot_px=[866, 408])
        else:
            comp.update(motion="translation", field="position_fraction", offset_m=[0, -2.7], translation_m=[0, 2.2, 0])
        mechanism = {"id": machine_id, "title": title, "description": " ".join(limits[2:]), "default_command": "toggle",
                     "binding": {"entity_id": "es006-fixture:" + machine_id, "sector_id": env_id, "source_kind": "laboratory_fixture"},
                     "commands": ["toggle", "toggle_power", "damage", "repair", "remove", "install"],
                     "fixture": {"kind": kind, "actuation_seconds": 1.5, "aligned_angle_rad": 0.28}, "components": [comp]}
        if kind == "mirror":
            mechanism["lights"] = [{"position_m": [3.5, -0.6, 0.3], "color_rgb": [0.4, 0.9, 1],
                                    "energy": 2.0, "range_m": 4.0, "field": "illumination_fraction", "show_marker": True}]
        else:
            mechanism["commands"].insert(1, "equalize")
            mechanism["fixture"]["initial_state"] = {"pressure_delta_pa": 20000.0, "pressure_boundary": "sealed"}
            mechanism["fixture"]["passage_clearance"] = clearance_for(machine_id)
            mechanism["lights"] = [{"position_m": [3.0, 0.1, 0.3], "color_rgb": [0.45, 0.9, 0.55],
                                    "energy": 1.0, "range_m": 2.0, "field": "illumination_fraction", "show_marker": True}]
        write(folder / "machinery.json", {"schema_version": 1, "environment_id": env_id,
                                         "classification": "unqualified_donor_contract_laboratory", "mechanisms": [mechanism], "limits": limits})
        # Study packages use the same authenticated inventory contract as the
        # production locations. Retained donor PNGs and authored diagnostic SVG
        # geometry must both be represented; an informal donor note is not an
        # inventory and cannot satisfy strict --verify-index admission.
        inventory = []
        for asset_name in [filename, "neutral_stage.svg"]:
            asset = folder / asset_name
            inventory.append({"path": asset_name, "sha256": hashlib.sha256(asset.read_bytes()).hexdigest(),
                              "bytes": asset.stat().st_size, "dimensions_px": [width, height],
                              "alpha": "straight" if asset.suffix == ".png" else "opaque",
                              "classification": "unchanged_original_donor" if asset.suffix == ".png" else "authored_diagnostic_geometry"})
        write(folder / "asset_index.json", {"schema_version": 1, "files": inventory})
        catalogue["environments"].append({"id": slug + "_study", "environment_id": env_id, "title": title,
                                          "manifest": prefix + "environment.json", "machinery": prefix + "machinery.json",
                                          "spatial": f"res://content/spatial_006/{slug}_study.json", "classification": "isolated_contract_laboratory",
                                          "native_dimensions_px": [width, height], "disposition": "Diagnostic / not a production location"})
    write(BASE / "catalogue.json", catalogue)
    print("Wrote two explicitly unqualified diagnostic study packages with unchanged source PNG bytes.")

if __name__ == "__main__":
    main()

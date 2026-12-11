#!/usr/bin/env python3
"""Optional exact-source AO/material-mask extraction for existing foundry packs.

Blender invocation:
  blender -b -t 4 --python art_source/extract_auxiliary.py -- \
    --project . --environments ossuary_conduit --samples 16

The recipe SHA must match the selected colour pack. AI radiance layers are skipped.
This adds optional channels without replacing colour, normal, depth or emissive files.
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
from types import SimpleNamespace
import sys
import time

import bpy

SCRIPT = Path(__file__).resolve()
RECIPE = SCRIPT.with_name("build_orbitals.py")
spec = importlib.util.spec_from_file_location("es_orbital_recipe", RECIPE)
recipe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(recipe)


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path("."))
    parser.add_argument("--environments", default="all")
    parser.add_argument("--samples", type=int, default=16)
    parser.add_argument("--ao-distance-m", type=float, default=.75)
    parser.add_argument("--receipt", type=Path, default=Path("/tmp/es-auxiliary-receipt.json"))
    values = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    args = parser.parse_args(values)
    if not 1 <= args.samples <= 256 or not .001 <= args.ao_distance_m <= 10:
        parser.error("samples must be 1..256 and AO distance .001..10 metres")
    args.project = args.project.resolve()
    return args


def attach_passes(distance):
    view = bpy.context.scene.view_layers[0]
    for name, kind in [("ES_AO", "VALUE"), ("ES_Material", "COLOR")]:
        aov = view.aovs.add()
        aov.name, aov.type = name, kind
    for material in bpy.data.materials:
        if not material.use_nodes:
            continue
        nodes, links = material.node_tree.nodes, material.node_tree.links
        ao = nodes.new("ShaderNodeAmbientOcclusion")
        ao.inputs["Distance"].default_value = distance
        ao.samples = 8
        output = nodes.new("ShaderNodeOutputAOV")
        output.name = "ES_AO"
        if hasattr(output, "aov_name"):
            output.aov_name = "ES_AO"
        links.new(ao.outputs["AO"], output.inputs["Value"])
        bsdf = nodes.get("Principled BSDF")
        metallic = float(bsdf.inputs["Metallic"].default_value) if bsdf else 0.0
        emission = float(bsdf.inputs["Emission Strength"].default_value) if bsdf else 0.0
        mask = nodes.new("ShaderNodeOutputAOV")
        mask.name = "ES_Material"
        if hasattr(mask, "aov_name"):
            mask.aov_name = "ES_Material"
        mask.inputs["Color"].default_value = (metallic, 1.0 if emission > 0 else 0.0,
                                              1.0 if "calcium" in material.name else 0.0, 1.0)


def output_passes(target, layer_id):
    scene = bpy.context.scene
    scene.use_nodes = True
    tree = scene.node_tree
    tree.nodes.clear()
    render = tree.nodes.new("CompositorNodeRLayers")
    for channel, source in [("ao", "ES_AO"), ("material", "ES_Material")]:
        node = recipe.file_node(tree, target / f"{layer_id}_{channel}.png", raw=True)
        tree.links.new(render.outputs[source], node.inputs[0])


def reindex(target, manifest):
    entries = []
    for path in sorted(target.glob("*")):
        if path.is_file() and path.name != "asset_index.json":
            entries.append({"path":path.name, "bytes":path.stat().st_size,
                            "sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
    dimensions = next(layer["dimensions_px"] for layer in manifest["layers"] if layer.get("maps"))
    index = {"schema_version":1, "environment_id":manifest["environment_id"], "files":entries,
             "total_bytes":sum(entry["bytes"] for entry in entries), "rendered":True,
             "resolution_px":dimensions}
    (target / "asset_index.json").write_text(json.dumps(index, indent=2) + "\n")


def main():
    args = parse_args()
    ids = list(recipe.SEEDS) if args.environments == "all" else args.environments.split(",")
    reports = []
    for environment_id in ids:
        if environment_id not in recipe.SEEDS:
            raise SystemExit("Unknown foundry environment: " + environment_id)
        target = args.project / "content" / "architecture" / environment_id
        path = target / "environment.json"
        manifest = json.loads(path.read_text())
        if manifest["provenance"]["recipe_sha256"] != recipe.RECIPE_SHA256:
            raise SystemExit("Refusing misregistered auxiliary maps: recipe SHA differs from selected colour pack")
        authored_layers = [layer for layer in manifest["layers"] if layer.get("maps")]
        if not authored_layers:
            raise SystemExit("No geometry-derived layers in pack")
        width, height = authored_layers[0]["dimensions_px"]
        if any(layer["dimensions_px"] != [width, height] for layer in authored_layers):
            raise SystemExit("Geometry-derived layers must share the source render dimensions")
        config = SimpleNamespace(resolution=width, samples=args.samples, no_denoise=False)
        recipe.setup(environment_id, config)
        recipe.BUILDERS[environment_id]()
        bpy.context.view_layer.update()
        attach_passes(args.ao_distance_m)
        started = time.monotonic()
        for layer in authored_layers:
            layer_id = layer["id"]
            if layer_id not in recipe.GROUPS:
                raise SystemExit("Layer has no source collection: " + layer_id)
            for name, group in recipe.GROUPS.items():
                group.hide_render = name != layer_id
            output_passes(target, layer_id)
            bpy.ops.render.render()
            for channel in ["ao", "material"]:
                produced = target / f"{layer_id}_{channel}_0001.png"
                final = target / f"{layer_id}_{channel}.png"
                if not produced.is_file():
                    raise RuntimeError("Missing auxiliary output: " + str(produced))
                produced.replace(final)
                layer.setdefault("maps", {})[channel] = f"res://content/architecture/{environment_id}/{final.name}"
                layer.setdefault("map_color_spaces", {})[channel] = "linear"
        manifest["provenance"]["additional_maps"] = {
            "tool":"res://art_source/extract_auxiliary.py",
            "tool_sha256":hashlib.sha256(SCRIPT.read_bytes()).hexdigest(),
            "samples":args.samples,
            "ao":"Blender Ambient Occlusion shader AOV within each independently rendered collection",
            "ao_distance_m":args.ao_distance_m,
            "material_mask_encoding":{"R":"authored shader metalness","G":"authored emissive surface flag","B":"authored calcium-alloy/ceramic flag"},
            "limitations":"AO excludes other hidden collections; mask flags describe authored materials, not measured chemical composition."
        }
        path.write_text(json.dumps(manifest, indent=2) + "\n")
        reindex(target, manifest)
        reports.append({"environment_id":environment_id,"layers":len(authored_layers),
                        "seconds":round(time.monotonic()-started,3),"recipe_sha256":recipe.RECIPE_SHA256})
    args.receipt.parent.mkdir(parents=True, exist_ok=True)
    args.receipt.write_text(json.dumps({"blender":bpy.app.version_string,"reports":reports}, indent=2) + "\n")
    print("ES_AUXILIARY_COMPLETE " + json.dumps(reports))


if __name__ == "__main__":
    main()

"""Independent Blender data-pass calibration using the exact foundry file_node.

blender -b -t 2 --python tests/visual/compositor-data-output-probe.py -- \
  /absolute/path/art_source/build_orbitals.py /tmp/es-data-output-probe

This diagnostic distinguishes export colour management from source AOV variation.
Both constant colour AOVs and a scalar value are sampled away from geometry edges.
"""
from pathlib import Path
import hashlib
import importlib.util
import json
import sys

import bpy


args = sys.argv[sys.argv.index("--") + 1:]
recipe_path = Path(args[0]).resolve()
recipe_sha256 = hashlib.sha256(recipe_path.read_bytes()).hexdigest()
output = Path(args[1]).resolve()
output.mkdir(parents=True, exist_ok=True)
spec = importlib.util.spec_from_file_location("exact_foundry_recipe", recipe_path)
recipe = importlib.util.module_from_spec(spec)
spec.loader.exec_module(recipe)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 4
scene.cycles.use_denoising = False
scene.render.film_transparent = True
scene.render.resolution_x = 64
scene.render.resolution_y = 64
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = -0.55
scene.view_settings.gamma = 1.0
scene.world = bpy.data.worlds.new("Black diagnostic world")
scene.world.use_nodes = True
scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.0
camera_data = bpy.data.cameras.new("Orthographic data witness")
camera_data.type = "ORTHO"
camera_data.ortho_scale = 2.0
camera = bpy.data.objects.new("Camera", camera_data)
scene.collection.objects.link(camera)
camera.location = (0.0, 0.0, 3.0)
scene.camera = camera
colour_aov = scene.view_layers[0].aovs.add()
colour_aov.name = "ES_Calibration"
colour_aov.type = "COLOR"
value_aov = scene.view_layers[0].aovs.add()
value_aov.name = "ES_Scalar"
value_aov.type = "VALUE"
values = [(0.5, 0.5, 1.0, 1.0), (0.65, 1.0, 0.0, 1.0)]
for x, value in zip((-0.5, 0.5), values):
    material = bpy.data.materials.new("Constant calibration %.2f" % x)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    aov = tree.nodes.new("ShaderNodeOutputAOV")
    aov.name = "ES_Calibration"
    aov.aov_name = "ES_Calibration"
    aov.inputs["Color"].default_value = value
    scalar = tree.nodes.new("ShaderNodeOutputAOV")
    scalar.name = "ES_Scalar"
    scalar.aov_name = "ES_Scalar"
    scalar.inputs["Value"].default_value = value[0]
    emission = tree.nodes.new("ShaderNodeEmission")
    emission.inputs["Color"].default_value = (0, 0, 0, 1)
    surface = tree.nodes.new("ShaderNodeOutputMaterial")
    tree.links.new(emission.outputs[0], surface.inputs["Surface"])
    bpy.ops.mesh.primitive_plane_add(size=2.0, location=(x, 0.0, 0.0))
    plane = bpy.context.object
    plane.scale.x = 0.5
    plane.data.materials.append(material)

scene.use_nodes = True
tree = scene.node_tree
tree.nodes.clear()
layers = tree.nodes.new("CompositorNodeRLayers")
settings = []
for pass_name, socket in [("colour", "ES_Calibration"), ("scalar", "ES_Scalar")]:
    for configuration in ("recipe", "explicit_neutral"):
        target = recipe.file_node(tree, output / (pass_name + "_" + configuration + ".png"), raw=True)
        if configuration == "explicit_neutral":
            target.format.view_settings.look = "None"
            target.format.view_settings.exposure = 0.0
            target.format.view_settings.gamma = 1.0
        tree.links.new(layers.outputs[socket], target.inputs[0])
        settings.append({
            "file": pass_name + "_" + configuration + "_0001.png",
            "view_transform": target.format.view_settings.view_transform,
            "look": target.format.view_settings.look,
            "exposure": target.format.view_settings.exposure,
            "gamma": target.format.view_settings.gamma,
            "color_management": target.format.color_management,
            "use_node_format": target.file_slots[0].use_node_format,
            "save_as_render": target.file_slots[0].save_as_render,
        })
bpy.ops.render.render()
receipt = {
    "probe": "exact-foundry-data-file-output",
    "blender_version": bpy.app.version_string,
    "recipe_path": str(recipe_path),
    "recipe_sha256": recipe_sha256,
    "scene_transform": "AgX", "scene_look": "AgX - Medium High Contrast",
    "scene_exposure": -0.55, "scene_gamma": 1.0,
    "source_colour_rgba": values,
    "source_scalar": [value[0] for value in values],
    "opaque_pixel_xy_top_left": [[16, 32], [48, 32]],
    "outputs": settings,
    "interpretation": "Raw bytes should equal source*255 within one code value. Compare the exact recipe with explicitly neutral output settings.",
}
(output / "recipe-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
print(json.dumps(receipt))

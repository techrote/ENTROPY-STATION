"""Blender 4.3.2 file-output witness: opaque/partial-alpha surfaces share source colour.

Run: blender -b --python tests/visual/compositor-alpha-probe.py -- /tmp/es-alpha-probe
This is a tiny diagnostic render, not environmental artwork or GPU performance evidence.
"""
from pathlib import Path
import json
import math
import sys

import bpy


arguments = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
output = Path(arguments[0] if arguments else "/tmp/es-alpha-probe").resolve()
output.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 16
scene.cycles.use_denoising = False
scene.render.film_transparent = True
scene.render.resolution_x = 64
scene.render.resolution_y = 64
scene.render.resolution_percentage = 100
scene.render.image_settings.color_mode = "RGBA"
scene.world = bpy.data.worlds.new("Unlit diagnostic world")
scene.world.use_nodes = True
scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.0
camera_data = bpy.data.cameras.new("Orthographic alpha witness")
camera_data.type = "ORTHO"
camera_data.ortho_scale = 2.0
camera = bpy.data.objects.new("Camera", camera_data)
scene.collection.objects.link(camera)
camera.location = (0.0, 0.0, 3.0)
scene.camera = camera
source_linear = (0.7, 0.12, 0.04, 1.0)
for x, coverage in [(-0.5, 1.0), (0.5, 0.25)]:
    material = bpy.data.materials.new("Coverage %.2f" % coverage)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    emission = tree.nodes.new("ShaderNodeEmission")
    emission.inputs["Color"].default_value = source_linear
    transparent = tree.nodes.new("ShaderNodeBsdfTransparent")
    mix = tree.nodes.new("ShaderNodeMixShader")
    mix.inputs[0].default_value = coverage
    tree.links.new(transparent.outputs[0], mix.inputs[1])
    tree.links.new(emission.outputs[0], mix.inputs[2])
    surface = tree.nodes.new("ShaderNodeOutputMaterial")
    tree.links.new(mix.outputs[0], surface.inputs["Surface"])
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(x, 0.0, 0.0))
    plane = bpy.context.object
    plane.scale = (0.8, 1.6, 1.0)
    plane.data.materials.append(material)

scene.use_nodes = True
tree = scene.node_tree
tree.nodes.clear()
layers = tree.nodes.new("CompositorNodeRLayers")
for name, transform in [("raw", "Raw"), ("agx", "AgX")]:
    target = tree.nodes.new("CompositorNodeOutputFile")
    target.base_path = str(output)
    target.file_slots[0].path = name + "_"
    target.format.file_format = "PNG"
    target.format.color_mode = "RGBA"
    target.format.color_depth = "8"
    target.format.color_management = "OVERRIDE"
    target.format.view_settings.view_transform = transform
    if transform == "AgX":
        target.format.view_settings.look = "AgX - Medium High Contrast"
        target.format.view_settings.exposure = -0.55
    tree.links.new(layers.outputs["Image"], target.inputs[0])
bpy.ops.render.render()
receipt = {
    "probe": "blender-file-output-straight-alpha",
    "blender_version": bpy.app.version_string,
    "samples": scene.cycles.samples,
    "source_linear_rgba": source_linear,
    "coverage": [1.0, 0.25],
    "opaque_pixel_xy_top_left": [16, 32],
    "partial_pixel_xy_top_left": [48, 32],
    "files": ["raw_0001.png", "agx_0001.png"],
    "interpretation": "PNG RGB should match between opaque and partial-alpha surfaces; alpha should differ. Verify file bytes independently.",
}
(output / "recipe-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
print(json.dumps(receipt))

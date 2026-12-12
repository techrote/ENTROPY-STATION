"""Render known world normals through the exact foundry camera-basis node graph.

blender -b -t 2 --python tests/visual/compositor-normal-basis-probe.py -- \
  /absolute/project/art_source/build_orbitals.py /tmp/es-normal-basis-probe

Three real planes face world +X, +Y and +Z. Their projected interiors occupy
separate tiles under the same oblique camera calibration as the foundry vault.
"""
from pathlib import Path
import hashlib
import importlib.util
import json
import sys

import bpy
from mathutils import Matrix, Vector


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
scene.render.resolution_x = 96
scene.render.resolution_y = 32
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = -0.55
scene.world = bpy.data.worlds.new("Black diagnostic world")
scene.world.use_nodes = True
scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.0
camera_data = bpy.data.cameras.new("Oblique calibrated camera")
camera_data.type = "ORTHO"
camera_data.ortho_scale = 3.0
camera_data.sensor_fit = "HORIZONTAL"
camera = bpy.data.objects.new("Camera", camera_data)
scene.collection.objects.link(camera)
camera.location = (7.5, 3.0, 32.0)
forward = (-camera.location).normalized()
right = forward.cross(Vector((0.0, 1.0, 0.0))).normalized()
up = right.cross(forward).normalized()
camera.rotation_euler = Matrix((right, up, -forward)).transposed().to_euler()
scene.camera = camera
bpy.context.view_layer.update()
basis = camera.matrix_world.to_3x3()
normals = [Vector((1.0, 0.0, 0.0)), Vector((0.0, 1.0, 0.0)), Vector((0.0, 0.0, 1.0))]
for column, normal in enumerate(normals):
    centre = right * (column - 1)
    vertices = []
    for x, y in [(-0.4, -0.35), (0.4, -0.35), (0.4, 0.35), (-0.4, 0.35)]:
        carrier_point = centre + right * x + up * y
        distance = -normal.dot(carrier_point - centre) / normal.dot(forward)
        vertices.append(carrier_point + forward * distance)
    mesh = bpy.data.meshes.new("Known world normal %d" % column)
    mesh.from_pydata(vertices, [], [(0, 1, 2, 3)])
    mesh.update()
    plane = bpy.data.objects.new("Normal tile %d" % column, mesh)
    scene.collection.objects.link(plane)
    material = bpy.data.materials.new("Unbumped normal fixture")
    material.use_nodes = True
    plane.data.materials.append(material)

view_layer = scene.view_layers[0]
view_layer.use_pass_normal = True
view_layer.use_pass_position = True
view_layer.use_pass_emit = True
aov = view_layer.aovs.add()
aov.name = "ES_Roughness"
aov.type = "VALUE"
recipe.SCENE = scene
recipe.DEPTHS["calibration"] = 0.0
recipe.compositor_outputs(output, "calibration", -10.0, 10.0)
node_settings = []
for node in scene.node_tree.nodes:
    if node.bl_idname == "CompositorNodeOutputFile":
        node_settings.append({
            "file": node.file_slots[0].path,
            "view_transform": node.format.view_settings.view_transform,
            "look": node.format.view_settings.look,
            "exposure": node.format.view_settings.exposure,
            "gamma": node.format.view_settings.gamma,
        })
bpy.ops.render.render()
expected = []
for index, normal in enumerate(normals):
    camera_normal = [normal.dot(basis.col[i]) for i in range(3)]
    expected.append({
        "world_normal": list(normal), "camera_normal": camera_normal,
        "encoded_linear_rgb": [value * 0.5 + 0.5 for value in camera_normal],
        "pixel_xy_top_left": [16 + 32 * index, 16],
    })
receipt = {
    "probe": "exact-foundry-oblique-normal-basis", "blender_version": bpy.app.version_string,
    "recipe_sha256": recipe_sha256, "camera_position_m": list(camera.location),
    "camera_basis_columns": [list(basis.col[index]) for index in range(3)],
    "normal_file": "calibration_normal_0001.png", "expected": expected,
    "output_settings": node_settings,
    "scope": "Authored world-normal conversion through the exact foundry compositor graph; no estimated geometry.",
}
(output / "recipe-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
print(json.dumps(receipt))

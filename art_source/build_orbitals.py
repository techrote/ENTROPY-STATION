#!/usr/bin/env python3
"""ES-LAYERED-VISUAL-002 original orbital foundry.

Run inside Blender 4.3+:
  blender -b -t 4 --python art_source/build_orbitals.py -- --output-root . --resolution 1920 --samples 24

Generates independently authored transparent layers, not a single image segmentation.
Only Blender's Python API + standard library are required. Editable .blend output is optional.
All geometry, materials and visual composition here are original to this project.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import random
import sys
import time

import bpy
from mathutils import Matrix, Vector
from bpy_extras.object_utils import world_to_camera_view

REVISION = "ES-FOUNDRY-002.3"
RECIPE_SHA256 = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
WIDTH_M, HEIGHT_M, CAMERA_Z = 32.0, 18.0, 32.0
PI = math.pi
SEEDS = {"ossuary_conduit": 22107, "salvage_hangar": 72119, "pressure_habitat": 39161,
         "biomechanical_vault": 99173, "orbital_approach": 41183}
TITLES = {"ossuary_conduit": "The Ossuary Conduit", "salvage_hangar": "The Weight of Lost Suns",
          "pressure_habitat": "A House Without Breath", "biomechanical_vault": "The Unwritten Organ",
          "orbital_approach": "The Broken Meridian"}
DESCRIPTIONS = {
    "ossuary_conduit": "An arterial service way whose pressure ribs have outlived every machine they once supplied.",
    "salvage_hangar": "A hollow large enough to swallow a city; newer salvage cranes cling to an ancient engine.",
    "pressure_habitat": "A shattered refuge grafted into older pressure vessels, inhabited now by mineral roots.",
    "biomechanical_vault": "Pale load-bearing organs enclose a mechanism whose anatomy no longer reveals its purpose.",
    "orbital_approach": "A fractured orbital spine silhouetted against the debris of its own construction epochs.",
}
COLLECTIONS = ("astral", "remote", "architecture", "infrastructure", "foreground")
DEPTHS = {"astral": 22.0, "remote": 10.0, "architecture": 4.5, "infrastructure": 0.8, "foreground": -2.8}
PARALLAX = {"astral": 0.06, "remote": 0.25, "architecture": 0.55, "infrastructure": 0.92, "foreground": 1.28}

SCENE = None
GROUPS = {}
MAT = {}
RNG = random.Random(0)
COUNTER = 0


def arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-root", type=Path, default=Path("."))
    parser.add_argument("--work-dir", type=Path, default=Path("/tmp/es-foundry"))
    parser.add_argument("--resolution", type=int, default=1920, help="Width, 16:9 height is derived")
    parser.add_argument("--samples", type=int, default=24)
    parser.add_argument("--environments", default="all")
    parser.add_argument("--save-blend", action="store_true")
    parser.add_argument("--no-denoise", action="store_true", help="Disable denoising explicitly for diagnostic renders")
    parser.add_argument("--geometry-only", action="store_true", help="Create editable scenes without claiming renders")
    values = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    args = parser.parse_args(values)
    if not 320 <= args.resolution <= 4096:
        parser.error("resolution must be 320..4096")
    if not 1 <= args.samples <= 256:
        parser.error("samples must be 1..256")
    args.output_root = args.output_root.resolve()
    args.work_dir = args.work_dir.resolve()
    args.work_dir.mkdir(parents=True, exist_ok=True)
    return args


def material(name, base, rust=None, metallic=0.65, roughness=0.78, emission=0.0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*base, 1)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*base, 1)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    roughness_signal = None
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*base, 1)
        bsdf.inputs["Emission Strength"].default_value = emission
    if rust:
        geometry = nt.nodes.new("ShaderNodeNewGeometry")
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = 1.3
        tex.inputs["Detail"].default_value = 5.0
        tex.inputs["Roughness"].default_value = 0.78
        nt.links.new(geometry.outputs["Position"], tex.inputs["Vector"])
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.28
        ramp.color_ramp.elements[0].color = (*base, 1)
        ramp.color_ramp.elements[1].position = 0.73
        ramp.color_ramp.elements[1].color = (*rust, 1)
        nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
        # Broad irregular corrosion is metre-scaled; avoid stretched wood-like bands.
        stretch = nt.nodes.new("ShaderNodeVectorMath")
        stretch.operation = "MULTIPLY"
        stretch.inputs[1].default_value = (1.6, 0.8, 1.2)
        nt.links.new(geometry.outputs["Position"], stretch.inputs[0])
        streaks = nt.nodes.new("ShaderNodeTexNoise")
        streaks.inputs["Scale"].default_value = 1.6
        streaks.inputs["Detail"].default_value = 3.5
        streaks.inputs["Roughness"].default_value = 0.8
        nt.links.new(stretch.outputs["Vector"], streaks.inputs["Vector"])
        stain = nt.nodes.new("ShaderNodeValToRGB")
        stain.color_ramp.elements[0].position = 0.37
        stain.color_ramp.elements[0].color = (0.22, 0.25, 0.24, 1)
        stain.color_ramp.elements[1].position = 0.64
        stain.color_ramp.elements[1].color = (1, 1, 1, 1)
        nt.links.new(streaks.outputs["Fac"], stain.inputs["Fac"])
        multiply = nt.nodes.new("ShaderNodeMixRGB")
        multiply.blend_type = "MULTIPLY"
        multiply.inputs[0].default_value = 0.46
        nt.links.new(ramp.outputs["Color"], multiply.inputs[1])
        nt.links.new(stain.outputs["Color"], multiply.inputs[2])
        nt.links.new(multiply.outputs[0], bsdf.inputs["Base Color"])
        bumptex = nt.nodes.new("ShaderNodeTexNoise")
        bumptex.inputs["Scale"].default_value = 42.0
        bumptex.inputs["Detail"].default_value = 2.0
        nt.links.new(geometry.outputs["Position"], bumptex.inputs["Vector"])
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.38
        bump.inputs["Distance"].default_value = 0.004
        nt.links.new(bumptex.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
        varied_roughness = nt.nodes.new("ShaderNodeMath")
        varied_roughness.operation = "MULTIPLY_ADD"
        varied_roughness.inputs[1].default_value = 0.24
        varied_roughness.inputs[2].default_value = max(0.0, roughness - 0.12)
        varied_roughness.use_clamp = True
        nt.links.new(tex.outputs["Fac"], varied_roughness.inputs[0])
        nt.links.new(varied_roughness.outputs[0], bsdf.inputs["Roughness"])
        roughness_signal = varied_roughness.outputs[0]
    aov = nt.nodes.new("ShaderNodeOutputAOV")
    aov.name = "ES_Roughness"
    if hasattr(aov, "aov_name"):
        aov.aov_name = "ES_Roughness"
    aov.inputs["Value"].default_value = roughness
    if roughness_signal is not None:
        nt.links.new(roughness_signal, aov.inputs["Value"])
    return mat


def setup(env_id, args):
    global SCENE, GROUPS, MAT, RNG, COUNTER
    bpy.ops.wm.read_factory_settings(use_empty=True)
    SCENE = bpy.context.scene
    COUNTER = 0
    RNG = random.Random(SEEDS[env_id])
    GROUPS = {}
    for name in COLLECTIONS:
        col = bpy.data.collections.new(name)
        SCENE.collection.children.link(col)
        GROUPS[name] = col
    SCENE.render.engine = "CYCLES"
    SCENE.cycles.device = "CPU"
    SCENE.cycles.samples = args.samples
    try:
        import _cycles
        has_denoiser = bool(getattr(_cycles, "with_openimagedenoise", False))
    except ImportError:
        has_denoiser = False
    SCENE.cycles.use_denoising = has_denoiser and not args.no_denoise
    if not SCENE.cycles.use_denoising:
        print("ES_FOUNDRY_NOTICE denoising disabled; retain sample count and renderer provenance")
    SCENE.cycles.max_bounces = 4
    SCENE.cycles.diffuse_bounces = 2
    SCENE.cycles.glossy_bounces = 2
    SCENE.cycles.transmission_bounces = 2
    SCENE.render.resolution_x = args.resolution
    SCENE.render.resolution_y = round(args.resolution * 9 / 16)
    SCENE.render.resolution_percentage = 100
    SCENE.render.film_transparent = True
    SCENE.render.image_settings.file_format = "PNG"
    SCENE.render.image_settings.color_mode = "RGBA"
    SCENE.render.image_settings.color_depth = "8"
    SCENE.render.image_settings.compression = 40
    SCENE.render.use_file_extension = True
    SCENE.view_settings.view_transform = "AgX"
    SCENE.view_settings.look = "AgX - Medium High Contrast"
    SCENE.view_settings.exposure = -0.55
    world = bpy.data.worlds.new("Diffuse archaeological fill")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.12, 0.16, 0.2, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.24
    SCENE.world = world
    camera_data = bpy.data.cameras.new("Calibrated front-parallel camera")
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = WIDTH_M  # Blender ortho_scale is horizontal at landscape aspect.
    camera_data.sensor_fit = "HORIZONTAL"
    camera_data.sensor_width = 36.0
    if env_id == "orbital_approach":
        camera_data.type = "PERSP"
        camera_data.lens = camera_data.sensor_width * CAMERA_Z / WIDTH_M
    camera_data.clip_start = 0.1
    camera_data.clip_end = 200.0
    camera = bpy.data.objects.new("Camera", camera_data)
    SCENE.collection.objects.link(camera)
    camera.location = (7.5, 3.0, CAMERA_Z) if env_id == "biomechanical_vault" else (0, 0, CAMERA_Z)
    forward = (Vector((0.0, 0.0, 0.0)) - camera.location).normalized()
    right = forward.cross(Vector((0.0, 1.0, 0.0))).normalized()
    up = right.cross(forward).normalized()
    camera.rotation_euler = Matrix((right, up, -forward)).transposed().to_euler()
    # Source camera basis is exported; oblique source normals/depth are transformed below.
    SCENE.camera = camera
    MAT = {
        "iron": material("ancient_iron", (0.055, 0.085, 0.09), (0.16, 0.085, 0.04)),
        "dark": material("graphitic_casting", (0.028, 0.038, 0.043), (0.095, 0.08, 0.062)),
        "rust": material("deep_ochre_corrosion", (0.045, 0.044, 0.037), (0.13, 0.085, 0.048)),
        "bone": material("vitrified_calcium_alloy", (0.38, 0.36, 0.29), (0.12, 0.16, 0.13), 0.25),
        "verdigris": material("green_pressure_skin", (0.075, 0.19, 0.17), (0.27, 0.24, 0.11), 0.6),
        "purple": material("iridescent_organ_shell", (0.13, 0.085, 0.14), (0.32, 0.25, 0.23), 0.35),
        "silver": material("exposed_cold_alloy", (0.4, 0.47, 0.48), (0.13, 0.2, 0.2)),
        "amber": material("amber_phosphor", (1.0, 0.39, 0.075), metallic=0, roughness=0.5, emission=4.0),
        "cold": material("pale_ceramic_emitter", (0.24, 0.68, 0.75), metallic=0, roughness=0.5, emission=3.0),
        "red": material("failing_red_cathode", (0.8, 0.055, 0.025), metallic=0, emission=2.0),
        "black": material("unlit_aperture", (0.004, 0.008, 0.01), metallic=0, roughness=1),
        "sky": material("deep_space", (0.003, 0.008, 0.012), metallic=0, roughness=1, emission=0.15),
    }
    area_light("Broad cold archaeological light", (-6, 7, 11), 3000, (0.58, 0.74, 0.85), 12)
    area_light("Old amber worklight", (9, 1, 8), 2200, (1, 0.56, 0.22), 7)
    area_light("Soft floor reflection", (0, -9, 4), 950, (0.33, 0.47, 0.52), 10)
    view = SCENE.view_layers[0]
    view.use_pass_normal = True
    view.use_pass_z = True
    view.use_pass_position = True
    view.use_pass_emit = True
    aov = view.aovs.add()
    aov.name, aov.type = "ES_Roughness", "VALUE"
    bpy.context.view_layer.update()
    center = world_to_camera_view(SCENE, camera, Vector((0, 0, 0)))
    edge_right = world_to_camera_view(SCENE, camera, right * (WIDTH_M / 2))
    edge_up = world_to_camera_view(SCENE, camera, up * (HEIGHT_M / 2))
    if abs(center.x - .5) > 1e-5 or abs(center.y - .5) > 1e-5:
        raise RuntimeError("Camera target does not project to the image centre")
    if abs(edge_right.x - 1) > 1e-4 or abs(edge_up.y - 1) > 1e-4:
        raise RuntimeError("Authored metre extents do not match the actual camera projection")
    if right.dot(Vector((1, 0, 0))) < .9 or up.dot(Vector((0, 1, 0))) < .9:
        raise RuntimeError("Camera roll/handedness is inconsistent with canonical up/right")


def area_light(name, position, power, colour, size, target=(0, 0, -3)):
    data = bpy.data.lights.new(name, "AREA")
    data.energy, data.color, data.shape, data.size = power, colour, "DISK", size
    obj = bpy.data.objects.new(name, data)
    SCENE.collection.objects.link(obj)
    obj.location = position
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()
    return obj


def object_from_mesh(name, vertices, faces, group, mat, bevel=0):
    global COUNTER
    COUNTER += 1
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(f"{name}_{COUNTER:04d}", mesh)
    GROUPS[group].objects.link(obj)
    mesh.materials.append(MAT[mat] if isinstance(mat, str) else mat)
    if bevel:
        mod = obj.modifiers.new("Worn edges", "BEVEL")
        mod.width, mod.segments = bevel, 2
    return obj


def box(group, position, size, mat="iron", bevel=0.04, rot=0.0, name="cast_panel"):
    x, y, z = (v / 2 for v in size)
    verts = [(-x,-y,-z),(x,-y,-z),(x,y,-z),(-x,y,-z),
             (-x,-y,z),(x,-y,z),(x,y,z),(-x,y,z)]
    faces = [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    obj = object_from_mesh(name, verts, faces, group, mat, bevel)
    obj.location = position
    obj.rotation_euler.z = rot
    return obj


def cylinder(group, position, radius, depth, mat="iron", vertices=32, axis="Z", name="pressure_drum"):
    vs = []
    for z in [-depth/2, depth/2]:
        vs.extend([(radius*math.cos(i*2*PI/vertices), radius*math.sin(i*2*PI/vertices), z)
                   for i in range(vertices)])
    fs = [(i, (i+1)%vertices, (i+1)%vertices+vertices, i+vertices) for i in range(vertices)]
    fs.extend([tuple(reversed(range(vertices))), tuple(range(vertices,2*vertices))])
    obj = object_from_mesh(name, vs, fs, group, mat, 0.025)
    obj.location = position
    if axis == "X":
        obj.rotation_euler.y = PI/2
    elif axis == "Y":
        obj.rotation_euler.x = PI/2
    for poly in obj.data.polygons[:-2]:
        poly.use_smooth = True
    return obj


def ring(group, position, outer, inner, depth, mat="iron", segments=64, start=0, end=2*PI, name="annular_machine"):
    vs = []
    for zz in [-depth/2, depth/2]:
        for rr in [outer, inner]:
            vs.extend([(rr*math.cos(start+(end-start)*i/segments),
                        rr*math.sin(start+(end-start)*i/segments), zz) for i in range(segments+1)])
    n = segments + 1
    fs = []
    for i in range(segments):
        fs.extend([(i,i+1,i+1+n,i+n), (i+2*n,i+3*n,i+1+3*n,i+1+2*n),
                   (i,i+2*n,i+1+2*n,i+1), (i+n,i+1+n,i+1+3*n,i+3*n)])
    fs.extend([(0,n,3*n,2*n), (n-1,3*n-1,4*n-1,2*n-1)])
    obj = object_from_mesh(name, vs, fs, group, mat, 0.025)
    obj.location = position
    return obj


def tube(group, points, radius=0.08, mat="dark", name="cable"):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 1
    curve.bevel_depth = radius
    curve.bevel_resolution = 2
    spline = curve.splines.new("POLY")
    spline.points.add(len(points)-1)
    for p, co in zip(spline.points, points):
        p.co = (*co, 1)
    obj = bpy.data.objects.new(name, curve)
    GROUPS[group].objects.link(obj)
    curve.materials.append(MAT[mat])
    return obj


def cable(group, x1, x2, y, sag, z, radius=0.06, mat="dark", phase=0):
    pts = []
    for i in range(41):
        t = i / 40
        pts.append((x1+(x2-x1)*t, y-sag*math.sin(t*PI)+0.04*math.sin(phase+t*31), z))
    return tube(group, pts, radius, mat, "hanging_service_cable")


def bolts(group, center, radius, count=20, z=None, mat="rust", size=0.07):
    cx, cy, cz = center
    zz = cz if z is None else z
    for i in range(count):
        a = 2*PI*i/count
        cylinder(group, (cx+radius*math.cos(a), cy+radius*math.sin(a), zz), size, 0.07, mat, 6)


def light_strip(group, position, size, mat="amber"):
    box(group, position, (size[0]+0.17,size[1]+0.17,0.14), "dark", 0.025)
    box(group, (position[0],position[1],position[2]+0.08), (*size,0.025), mat, 0.005)


def panels(group, x0, y0, nx, ny, sx, sy, z, mat="iron"):
    for ix in range(nx):
        for iy in range(ny):
            x, y = x0+ix*sx, y0+iy*sy
            box(group,(x,y,z+RNG.uniform(-0.03,0.03)),(sx-0.07,sy-0.07,0.18),mat,0.025)
            if RNG.random() < .42:
                for j in range(RNG.randint(2,4)):
                    box(group,(x-sx*.35+j*.13,y+sy*.26,z+.12),(.045,sy*.16,.018),"dark",0)
            if RNG.random() < .18:
                box(group,(x,y-sy*.25,z+.13),(sx*.4,.055,.025),"rust",0)


def catwalk(group, y, z, x0=-16, x1=16, rail=True):
    box(group,((x0+x1)/2,y,z),(x1-x0,.38,1.2),"dark")
    for i in range(int((x1-x0)/.33)):
        x=x0+i*.33
        box(group,(x,y+.22,z+.6),(.09,.07,.1),"iron",0.01)
    if rail:
        for x in range(math.ceil(x0),math.floor(x1)+1,2):
            box(group,(x,y+.85,z+.5),(.08,1.5,.08),"iron",0.01)
        tube(group,[(x0,y+1.6,z+.5),(x1,y+1.6,z+.5)],.05,"iron","rail")


def aperture(group, x, y, z, w=3.2, h=6.2, mat="iron"):
    box(group,(x-w/2,y,z),(.38,h,0.8),mat)
    box(group,(x+w/2,y,z),(.38,h,0.8),mat)
    box(group,(x,y+h/2,z),(w+.35,.4,.8),mat)
    for side in [-1,1]:
        for k in range(7):
            box(group,(x+side*(w/2+.23),y-h/2+.5+k*.77,z+.1),(.22,.36,.65),"rust")
    light_strip(group,(x,y+h/2-.3,z+.46),(w*.5,.06),"cold")

def plate(group, points, z, thickness=.25, mat="iron", name="fractured_pressure_skin"):
    """An authored torn silhouette, extruded without filling its negative space."""
    n=len(points)
    verts=[(x,y,z-thickness/2) for x,y in points]+[(x,y,z+thickness/2) for x,y in points]
    faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return object_from_mesh(name,verts,faces,group,mat,.018)


def brace(group,a,b,width=.18,depth=.3,mat="iron"):
    delta=Vector(b)-Vector(a)
    obj=box(group,((a[0]+b[0])/2,(a[1]+b[1])/2,(a[2]+b[2])/2),
            (delta.length,width,depth),mat,.025,math.atan2(delta.y,delta.x),"braced_retrofit")
    return obj


def flange_pipe(group,origin,length,radius=.2,axis="X",mat="rust",rings=12):
    cylinder(group,origin,radius,length,mat,24,axis=axis,name="retrofitted_service_main")
    for j in range(rings):
        t=-length/2+(j+.5)*length/rings
        p=list(origin)
        p[0 if axis=="X" else 1]+=t
        band=cylinder(group,tuple(p),radius*1.28,.065,"iron",20,axis=axis,name="old_pipe_clamp")
        if j%3==0:
            q=list(p);q[2]+=radius+.05
            box(group,tuple(q),(.22,.18,.08),"rust",.018)


def access_cluster(group,x,y,z,scale=1.0,mat="iron"):
    # Asymmetric modern repairs attached to a much older pressure structure.
    box(group,(x,y,z),(2.2*scale,1.6*scale,.24),mat,.07)
    box(group,(x-.38*scale,y+.1*scale,z+.17),(.85*scale,1.03*scale,.12),"dark",.025)
    for j in range(7):
        box(group,(x-.38*scale,y-.27*scale+j*.1*scale,z+.25),(.7*scale,.025*scale,.03),"iron",.004)
    for j in range(3):
        cylinder(group,(x+.51*scale,y+.34*scale-j*.32*scale,z+.24),.11*scale,.06,"rust",16)
        cylinder(group,(x+.51*scale,y+.34*scale-j*.32*scale,z+.28),.065*scale,.025,"amber" if j==0 else "dark",12)
    for dx,dy in [(-.92,-.64),(.92,-.64),(-.92,.64),(.92,.64)]:
        cylinder(group,(x+dx*scale,y+dy*scale,z+.16),.045*scale,.03,"silver",6)
    tube(group,[(x+.98*scale,y-.45*scale,z),(x+1.35*scale,y-.55*scale,z),
                (x+1.4*scale,y-1.3*scale,z)],.07*scale,"dark")


def radial_greebles(group,center,radius,count,mat="iron"):
    for i in range(count):
        a=2*PI*i/count
        x,y=center[0]+radius*math.cos(a),center[1]+radius*math.sin(a)
        box(group,(x,y,center[2]),(.12+RNG.random()*.15,.45+RNG.random()*.5,.25),
            mat,.015,a-PI/2)
        if i%4==0:
            cylinder(group,(x,y,center[2]+.2),.11,.06,"rust",8)


def crack(group,points,z,radius=.018):
    tube(group,[(x,y,z) for x,y in points],radius,"black","ancient_stress_fracture")


def sky(interior=True):
    box("astral",(0,0,-22),(40,24,.1),"sky",0)
    if interior:
        # A coherent distant service district, not scattered floating rectangle decals.
        for x in [-17,-10,-1,8,16]:
            box("astral",(x,0,-21.8),(.7,23,.4),"dark",.03)
            for y in [-7,-2,4,8]:
                box("astral",(x+.7,y,-21.6),(2.1,.17,.3),"dark",.01)
        for y in [-6.2,3.8]:
            box("astral",(0,y,-21.5),(36,.16,.25),"dark",.01)
        for x in [-15,-6,3,12]:
            brace("astral",(x,-8,-21.6),(x+5,7,-21.6),.15,.2,"dark")
        ring("astral",(4,1,-21.4),8.2,7.96,.25,"dark",96,start=.3,end=5.7)
    else:
        for i in range(185):
            x,y=RNG.uniform(-18,18),RNG.uniform(-10,10)
            r=RNG.choice([.008,.012,.018,.024])
            cylinder("astral",(x,y,-21.5),r,.01,"cold",6)
        # An original restrained orbital body, offset to preserve a large negative-space approach.
        cylinder("astral",(-12,6,-21),7,.1,"dark",96)
        ring("astral",(-12,6,-20.85),7.08,6.98,.04,"silver",96,start=-.2,end=2.7)


def maintenance():
    sky()
    # A ruptured elder pressure shell leaves a broad dark opening through the central third.
    # The silhouettes are deliberately irregular and retain real transparent negative space.
    plate("remote",[(-18,-9),(-11,-9),(-11.5,-5.5),(-12.8,-3.8),(-11.5,-2.9),(-13.4,-.6),(-12.3,1.1),(-14.2,3.3),(-12.8,5.4),(-14,9),(-18,10)],-10.3,.55,"dark")
    plate("remote",[(-15,9),(18,10),(18,6.6),(14.2,6.8),(12.3,5.9),(10.7,6.7),(7.1,5.6),(3.8,6.4),(1.8,5.8),(-2,7.3),(-5.7,6.2),(-9.5,7.2)],-10.1,.5,"iron")
    plate("remote",[(11.8,-9),(18,-9),(18,9),(15.1,8),(14.6,5.5),(12.7,4.9),(13.1,2.4),(11.7,1.3),(13,-1.4),(11.6,-4.3)],-10.0,.45,"verdigris")
    # Older architectural epochs: skewed partial arches, then narrow newer service galleries.
    ring("remote",(-3.5,-1.3,-9.7),9.2,8.78,.55,"dark",100,start=-.2,end=3.5)
    ring("remote",(-3.5,-1.3,-9.4),8.5,8.3,.28,"rust",96,start=.25,end=3.1)
    catwalk("remote",-1.2,-9.2,-13.5,-5.1,rail=True)
    catwalk("remote",3.7,-9.2,4.6,13.8,rail=True)
    for x,y in [(-12,-4.5),(13.7,4.2),(8.6,7.2)]:
        access_cluster("remote",x,y,-9.3,.75,"dark")
    # Main near pressure arch is an asymmetrical incomplete oval, with overlapping repairs.
    ring("architecture",(-3.3,-1.1,-4.9),10.7,10.14,.9,"iron",100,start=.12,end=3.65)
    ring("architecture",(-3.3,-1.1,-4.4),9.9,9.7,.4,"rust",100,start=.22,end=3.3)
    radial_greebles("architecture",(-3.3,-1.1,-3.9),10.35,43)
    plate("architecture",[(-18,7.8),(-14.2,8.4),(-11.2,5.8),(-12.6,4.9),(-12,2.2),(-13.1,1.7),(-13.8,-3.3),(-15.3,-5.7),(-18,-4)],-4.7,.9,"iron")
    # Break exposes an inner edge and gasket fingers, not a rectangular window decal.
    for i in range(16):
        x=-12.7+RNG.uniform(-.12,.12); y=-3.4+i*.56
        box("architecture",(x,y,-4.05),(.4+RNG.random()*.2,.12,.3),"bone",.02,.15)
    plate("architecture",[(10.7,-8),(17.5,-8),(17.5,7.9),(14.5,6.8),(13.1,3.7),(11.4,2.8),(12,-.8),(10.6,-2.2)],-4.7,.65,"rust")
    panels("architecture",13.5,-5.8,2,4,1.4,2.4,-4.2,"iron")
    for i in range(8):
        y=7.5-i*.18
        cable("architecture",-17,15,y,1.0+i*.13,-3.7-i*.045,.05,"dark",i)
    for points in [[(-15.5,6),(-14.2,5.6),(-14.6,4.4),(-13.7,3.8)],[(15,2),(13.7,1.4),(14.2,.2),(12.4,-.5)]]:
        crack("architecture",points,-3.95,.025)
    # Diagonally grafted service lines and sparse load-bearing patches across the opening.
    brace("architecture",(-11,-5.5,-4.1),(-7,5.4,-4.1),.18,.3,"verdigris")
    brace("architecture",(7.3,-5.5,-4.1),(11.8,6.4,-4.1),.23,.35,"iron")
    for y in [-3,0,3]:
        box("architecture",(8.65+y*.37,y,-3.85),(.65,.25,.15),"rust",.035,.35)
    catwalk("infrastructure",-5.9,-.7,rail=False)
    # The main circulation pump has an asymmetric shell, concentric seals and exposed turbines.
    x,y=-8.7,-3.0
    cylinder("infrastructure",(x,y,-1),2.1,1.5,"iron",64)
    ring("infrastructure",(x,y,-.15),1.85,1.53,.34,"rust",64,start=.2,end=5.9)
    cylinder("infrastructure",(x,y,.05),1.3,.12,"dark",48)
    for i in range(21):
        angle=2*PI*i/21
        box("infrastructure",(x+.85*math.cos(angle),y+.85*math.sin(angle),.13),(.15,1.3,.08),"iron",.012,angle+.4)
    bolts("infrastructure",(x,y,.3),1.68,28,size=.075)
    access_cluster("infrastructure",-10.2,-.2,-.1,.7,"verdigris")
    flange_pipe("infrastructure",(-5.4,-4.3,-.4),8.5,.24,"X","rust",16)
    flange_pipe("infrastructure",(8.4,-2.1,-.5),6.5,.34,"Y","iron",14)
    cylinder("infrastructure",(8.4,.3,-.1),.9,.6,"iron",40)
    ring("infrastructure",(8.4,.3,.28),.81,.64,.15,"rust",40)
    bolts("infrastructure",(8.4,.3,.4),.72,12,size=.065)
    access_cluster("infrastructure",5.8,-3,-.3,.8,"dark")
    for k in range(6):
        z=-.2+k*.06
        tube("infrastructure",[(-16,-4.9+k*.13,z),(-12,-4.9+k*.13,z),(-12,-.7+k*.13,z),(-8.2,-.7+k*.13,z)],.045,"dark")
    light_strip("infrastructure",(-6.3,4.6,-.1),(1.8,.065),"amber")
    light_strip("infrastructure",(10.8,3.8,-.1),(.09,1.9),"cold")
    # Near frame is sparse, damaged and asymmetric; it leaves the traversal lane visible.
    plate("foreground",[(-18,-9),(-14.4,-9),(-14.6,-5),(-15.6,-3.8),(-15.2,1.5),(-14,2.1),(-15.1,5.8),(-13.2,8.3),(-18,10)],2.7,.8,"dark")
    plate("foreground",[(12.7,9),(18,10),(18,-9),(15,-9),(15.4,-4.2),(16.1,-3.1),(15.4,4.8),(13.6,5.7)],2.8,1.0,"dark")
    brace("foreground",(-17,6.9,3),(-9.6,8.5,3),.7,.8,"iron")
    cable("foreground",-16,15,9.0,2.1,3.2,.105,"dark")
    cable("foreground",-16,6,8.6,2.9,3.35,.055,"dark",2)
    plate("foreground",[(-16,-8),(-10.2,-8),(-10.8,-6.8),(-12,-6.6),(-12.6,-5.9),(-16,-6.4)],2.9,.65,"iron")


def hangar():
    sky()
    # Monumental three-stage coaxial engine, dwarfing newer catwalks.
    for r,w,z in [(7.6,.65,-10.7),(6.4,.5,-10.2),(5.35,.42,-9.7)]:
        ring("remote",(1,1.7,z),r,r-w,.6,"dark",96)
    # A ruptured engine throat is a real alpha opening onto the deeper foundry vista.
    ring("remote",(1,1.7,-11),4.8,4.15,.6,"dark",80,start=.25,end=5.6)
    radial_greebles("remote",(1,1.7,-9.2),6.9,57,"dark")
    for i in range(40):
        a=2*PI*i/40
        box("remote",(1+5.8*math.cos(a),1.7+5.8*math.sin(a),-9.7),(.14,1.0,.4),"iron",.02,a-PI/2)
    for x in [-14,13.5]:
        box("architecture",(x,.5,-4.6),(1.2,18,2),"iron",.1)
        for y in [-6,-3,0,3,6]:
            box("architecture",(x,y,-3.5),(2.2,.35,.6),"rust")
    box("architecture",(0,6.2,-4),(33,.8,1.2),"iron",.1)
    for x in range(-14,16,2):
        box("architecture",(x,6.2,-3.25),(.12,1.7,.2),"rust",.015,.6)
    catwalk("architecture",-1.9,-3.9,-15,15,rail=True)
    catwalk("infrastructure",-6.25,-.8,rail=False)
    # Gantry carriage / hanging claw.
    box("infrastructure",(-5.5,5.3,-.7),(4.2,1.25,1.1),"rust",.09)
    access_cluster("infrastructure",-5.5,5.35,-.05,.63,"dark")
    for x in [-6.7,-4.3]:
        cylinder("infrastructure",(x,5.2,-.1),.55,.25,"dark",24)
        tube("infrastructure",[(x,4.8,-.4),(x,1.4,-.4)],.055,"dark")
    box("infrastructure",(-5.5,1.2,-.4),(2.9,.5,.7),"iron")
    for s in [-1,1]:
        tube("infrastructure",[(-5.5+s*1.25,1.1,-.3),(-5.5+s*1.8,-.4,-.3),(-5.5+s*.85,-1.0,-.3)],.18,"iron")
    for i in range(9):
        x=RNG.uniform(-13,13); y=RNG.uniform(-5.8,-4.9)
        width=RNG.uniform(.8,2.8);height=RNG.uniform(.5,1.7)
        box("infrastructure",(x,y,-.3),(width,height,.9),"dark",.06,RNG.uniform(-.12,.12))
        for side in [-1,1]:
            box("infrastructure",(x+side*width*.34,y,.19),(.1,height*.92,.08),"rust",.015)
        for j in range(3):
            box("infrastructure",(x,y-height*.27+j*height*.27,.2),(width*.45,.035,.04),"iron",.006)
    light_strip("infrastructure",(11,3.8,-.1),(.12,2.1),"cold")
    light_strip("infrastructure",(-11,3.4,-.1),(.12,1.4),"amber")
    # Giant upper near crane rail, open center for traversal.
    box("foreground",(0,8.2,2.8),(35,1.2,1.5),"dark",.12)
    for x in [-15.5,15.3]:
        box("foreground",(x,0,2.7),(1.4,19,1.6),"dark",.12)
    cable("foreground",-16,7,8.1,2.1,3.2,.12,"dark")
    box("foreground",(12.8,-6.9,3),(6.7,1.2,1.6),"iron",.08,.08)
    plate("foreground",[(-18,9),(-11,9),(-12.6,7.1),(-12.1,5.9),(-14.7,4.8),(-15.6,1.8),(-18,1.3)],3.1,.5,"iron")
    plate("foreground",[(14,8),(18,9),(18,-6),(15.3,-5.4),(15.6,-1.2),(14.4,.8)],3.15,.6,"dark")
    flange_pipe("foreground",(-15.2,0,3.1),11,.22,"Y","dark",22)
    for y in [-4,1,5]:
        access_cluster("architecture",13.25,y,-3.4,.55,"dark")


def habitat():
    sky()
    # Pressure cells stacked behind a huge fractured habitat seal.
    for x in [-12,-6,0,6,12]:
        for y in [-4,2,8]:
            ring("remote",(x,y,-10.1),2.72,2.38,.45,"dark",6,start=PI/6,end=PI/6+2*PI)
            # Central pressure cells are open to the deeper habitat; some side cells remain sealed.
            if abs(x)>10 or y>7:
                cylinder("remote",(x,y,-10.5),2.35,.15,"verdigris",6)
            light_strip("remote",(x,y+1.4,-9.7),(1.3,.045),"cold")
    ring("architecture",(-2,1,-4.8),8.5,7.9,1.1,"verdigris",96,start=-.1,end=5.4)
    ring("architecture",(-2,1,-4.3),7.65,7.43,.4,"iron",96,start=.1,end=5.7)
    bolts("architecture",(-2,1,-3.8),8.17,48,size=.09)
    radial_greebles("architecture",(-2,1,-3.7),7.6,39,"bone")
    plate("architecture",[(-17,7.8),(-12.5,7),(-11.7,4.5),(-12.2,3.6),(-10.7,1.5),(-11.6,-2),(-13.6,-4.9),(-17,-5.2)],-4.25,.45,"verdigris")
    panels("architecture",10,-5,3,6,2.5,2.2,-4.8,"verdigris")
    aperture("architecture",10,-1,-3.9,3.2,7.5,"bone")
    for i in range(13):
        x=-14+i*.45
        tube("architecture",[(x,-7,-3.6),(x-.4,-3,-3.4),(x+.7,1,-3.6),(x-.8,5,-3.7)],.05,"rust")
    catwalk("infrastructure",-5.8,-.6,rail=False)
    # Disused nutrient/air reservoirs with mechanical straps.
    for x,h in [(-11,4.1),(-8.5,5.6),(5.5,3.2)]:
        cylinder("infrastructure",(x,-5.4+h/2,-.8),.8,h,"verdigris",32,axis="Y")
        for y in [-5.1,-5.4+h*.5,-5.7+h]:
            ring_obj=ring("infrastructure",(x,y,-.8),.9,.78,.18,"iron",24)
            ring_obj.rotation_euler.x=PI/2
        light_strip("infrastructure",(x,-4.2+h*.45,.1),(.06,h*.5),"amber")
    access_cluster("infrastructure",8.8,-3.3,-.05,.6,"verdigris")
    flange_pipe("infrastructure",(12.6,-2.1,-.2),6,.13,"Y","rust",14)
    # Original mineral roots: no vegetation asset or photograph.
    for i in range(20):
        x=RNG.uniform(-14,14); y=-5.5
        length=RNG.uniform(.7,3.2)
        pts=[(x+math.sin(j*.7+i)*j*.08,y+j*length/7,-.3+j*.035) for j in range(8)]
        tube("infrastructure",pts,RNG.uniform(.025,.065),"bone","calcified_root")
        for j in [3,5,7]:
            p=pts[j]
            tube("infrastructure",[p,(p[0]+.35,p[1]+.4,p[2]),(p[0]+.7,p[1]+.5,p[2])],.025,"bone")
    for s in [-1,1]:
        tube("foreground",[(s*16,-9,3),(s*14,-4,2.9),(s*15.8,2,2.8),(s*13.8,8.5,2.7)],.46,"dark")
    ring("foreground",(-2,1,2.8),11.8,11.4,.8,"dark",96,start=0,end=2.9)
    cable("foreground",-16,16,8.7,2.6,3.0,.08,"dark")
    box("foreground",(-12.9,-6.8,3),(5.9,1.8,.6),"dark",.08,-.07)
    plate("foreground",[(11.2,9),(17,9),(18,-7),(15.7,-6.4),(15,-1),(13.8,0),(14.4,3.7),(12.1,5.4)],3.1,.8,"dark")
    for k in range(11):
        y=7-k*.51
        tube("foreground",[(-16.1,y,3.4),(-14.8,y-.15,3.3),(-14.2,y-.5,3.4)],.045,"bone","near_calcified_filament")


def vault():
    sky()
    # Deep radial socket with overlapping antique ceramic anatomical structures.
    ring("remote",(0,1,-10.7),7.4,6.8,.3,"dark",96,start=.1,end=5.8)
    for r in [7.0,6.2,5.4,4.6,3.7]:
        ring("remote",(0,1,-10.4+(7-r)*.12),r,r-.17,.3,"purple",80,start=.12,end=6.0)
    for i in range(22):
        a=2*PI*i/22
        pts=[]
        for j in range(12):
            t=j/11; r=7.6-t*3.7; aa=a+math.sin(t*PI)*.23
            pts.append((r*math.cos(aa),1+r*math.sin(aa),-4.9+t*.3))
        tube("architecture",pts,.22 if i%2 else .32,"bone","vitrified_rib")
        x,y,_=pts[0]
        cylinder("architecture",(x,y,-4.2),.3,.3,"purple",24)
    # Machine's central iris stays in the rear architecture; actors cross in front.
    for i in range(12):
        a=2*PI*i/12
        box("architecture",(2.7*math.cos(a),1+2.7*math.sin(a),-4.1),(.65,2.3,.5),"bone",.08,a-.5)
    ring("architecture",(0,1,-3.6),2.8,2.55,.35,"iron",64)
    ring("architecture",(0,1,-3.4),1.95,1.85,.1,"cold",64)
    # The iris remains open; its source image is not hidden beneath an opaque black disk.
    ring("architecture",(0,1,-4.8),1.84,1.66,.2,"dark",64,start=.08,end=6.1)
    radial_greebles("architecture",(0,1,-3.5),4.3,31,"purple")
    for x in [-12,-8,8,12]:
        box("architecture",(x,1,-4.5),(.5,16,1),"purple",.15,.12 if x<0 else -.12)
        for y in [-3.5,-.2,3.1,6.4]:
            cylinder("infrastructure",(x,y,-.7),.55,.8,"bone",32)
            ring("infrastructure",(x,y,-.22),.47,.38,.15,"iron",32)
            cylinder("infrastructure",(x,y,-.12),.2,.1,"amber",24)
    catwalk("infrastructure",-5.8,-.4,rail=False)
    for s in [-1,1]:
        for k in range(7):
            tube("infrastructure",[(s*15,7-k*.35,-.7),(s*11,5-k*.6,-.4),(s*7,1-k*.5,-.6)],.05,"purple")
    for i in range(9):
        a=.1+i*.38
        x,y=6.7*math.cos(a),1+6.7*math.sin(a)
        tube("architecture",[(x,y,-3.6),(x+.3,y+.9,-3.3),(x-.2,y+1.3,-3.6)],.08,"bone","fractured_ceramic_ligament")
    for s in [-1,1]:
        tube("foreground",[(s*16,-9,2.6),(s*14,-5,2.9),(s*15,0,3.0),(s*13,6,2.9),(s*8,9,2.6)],.65,"dark")
        for k in range(7):
            tube("foreground",[(s*15,-5+k*1.8,3),(s*12.9,-4+k*1.8,3.1)],.19,"bone")
    cable("foreground",-15,16,9,2.7,3.4,.13,"dark")
    ring("foreground",(12,-6.9,3.2),2.5,2.1,.6,"dark",36,start=.1,end=4.9)


def exterior():
    sky(False)
    # Ruined habitation torus far behind the dock, broken arc visible at enormous scale.
    for r in [11.8,11.1]:
        ring("remote",(-6,4,-10.4),r,r-.32,.5,"silver",128,start=-.7,end=4.4)
    for i in range(54):
        a=-.7+5.1*i/53
        x,y=-6+11.45*math.cos(a),4+11.45*math.sin(a)
        box("remote",(x,y,-10),(.15,.85,.4),"dark",.01,a-PI/2)
    for a in [0.1,1.7,3.5]:
        x,y=-6+5.8*math.cos(a),4+5.8*math.sin(a)
        box("remote",(x,y,-10.2),(11.3,.25,.6),"iron",.02,a)
    # Distinct huge ribbed spine crossing left to right behind contemporary docking pads.
    box("architecture",(2,-2.8,-4.8),(34,3.6,2),"dark",.1,.08)
    for i in range(38):
        x=-16+i*.9
        y=-2.8+(x-2)*.08
        box("architecture",(x,y,-3.7),(.28,4.0,1.5),"iron",.04,.08)
        if i%4==0:
            light_strip("architecture",(x,y+1.65,-2.8),(.25,.08),"amber")
    for x in [-10,-3,5,12]:
        cylinder("architecture",(x,-2.2,-3.3),1.2,.7,"iron",32)
        ring("architecture",(x,-2.2,-2.85),1.1,.86,.2,"rust",32)
    for x in [-12,-5,3,11]:
        brace("architecture",(x,-3.3,-3.2),(x+2.8,-.6,-3.2),.12,.25,"rust")
        access_cluster("architecture",x,-2.6,-2.7,.4,"dark")
    catwalk("infrastructure",-5.6,-.3,-16,16,rail=True)
    for x in [-11,10]:
        box("infrastructure",(x,-1.8,-.4),(.65,7.5,1.1),"iron",.08)
        box("infrastructure",(x,1.7,-.1),(3.7,.7,1.0),"silver",.06)
        light_strip("infrastructure",(x,1.3,.45),(2.6,.07),"cold")
        tube("infrastructure",[(x,-4.8,.2),(x+.7,-1.8,.2),(x+.7,2.0,.2)],.1,"rust")
    # Sparse near docking structures preserve the astronomical vista.
    for s in [-1,1]:
        box("foreground",(s*16.2,-2,2.8),(1.5,15,1.7),"dark",.12,s*.08)
        box("foreground",(s*13,-6.9,2.9),(7,1.4,1.7),"iron",.1,s*.08)
    cable("foreground",-17,-7,8.2,3.0,3.2,.12,"dark")
    for k in range(4):
        box("foreground",(14.4-k*.35,7-k*.2,3.1),(.15,4,1),"dark",.03,.35)
    plate("foreground",[(-18,-9),(-9.7,-9),(-10.4,-7.6),(-12.3,-7.4),(-12.7,-5.8),(-14.1,-5.1),(-16.6,-2.3),(-18,-2.1)],3.25,.5,"iron")
    flange_pipe("infrastructure",(13.3,-2.5,.4),5.7,.12,"Y","dark",10)


BUILDERS = {"ossuary_conduit":maintenance,"salvage_hangar":hangar,"pressure_habitat":habitat,
            "biomechanical_vault":vault,"orbital_approach":exterior}


def bounds_for_layer(name):
    vals=[]
    forward = -SCENE.camera.matrix_world.to_3x3().col[2]
    for obj in GROUPS[name].objects:
        for corner in obj.bound_box:
            v=obj.matrix_world @ Vector(corner)
            vals.append(v.dot(forward)-DEPTHS[name])
    # Curves and bevels may extend beyond the pre-evaluated box; conservative padding is explicit.
    return min(vals)-.3, max(vals)+.3


def file_node(tree, path, raw=False, depth=False):
    node=tree.nodes.new("CompositorNodeOutputFile")
    node.base_path=str(path.parent)
    node.file_slots[0].path=path.stem + "_"
    node.format.file_format="PNG"
    node.format.color_mode="RGB" if raw else "RGBA"
    node.format.color_depth="16" if depth else "8"
    node.format.compression=40
    node.format.color_management="OVERRIDE"
    node.format.view_settings.view_transform="Raw" if raw else "AgX"
    if raw:
        # Raw alone retains the scene's look/exposure: colour AOVs and encoded normals
        # would be biased. Independent constant-output probe requires all four settings.
        node.format.view_settings.look="None"
        node.format.view_settings.exposure=0.0
        node.format.view_settings.gamma=1.0
    else:
        node.format.view_settings.look="AgX - Medium High Contrast"
        node.format.view_settings.exposure=-0.55
    return node


def compositor_outputs(target, name, dmin, dmax):
    SCENE.use_nodes=True
    tree=SCENE.node_tree
    tree.nodes.clear()
    render=tree.nodes.new("CompositorNodeRLayers")
    beauty=file_node(tree,target/f"{name}.png")
    tree.links.new(render.outputs["Image"],beauty.inputs[0])
    # Blender Normal and Position passes are world space. Transform into authored
    # camera axes so tilted orthographic sources remain correctly calibrated.
    basis=SCENE.camera.matrix_world.to_3x3()
    def dot_components(socket, coefficients):
        split=tree.nodes.new("CompositorNodeSeparateXYZ")
        tree.links.new(socket,split.inputs[0])
        value=None
        for axis,coefficient in zip(("X","Y","Z"),coefficients):
            node=tree.nodes.new("CompositorNodeMath")
            node.operation="MULTIPLY_ADD"
            node.inputs[1].default_value=coefficient
            if value is not None:
                tree.links.new(value,node.inputs[2])
            else:
                node.inputs[2].default_value=0.0
            tree.links.new(split.outputs[axis],node.inputs[0])
            value=node.outputs[0]
        return value
    combine=tree.nodes.new("CompositorNodeCombRGBA")
    for channel,axis in zip(("R","G","B"),(basis.col[0],basis.col[1],basis.col[2])):
        component=dot_components(render.outputs["Normal"],axis)
        encode=tree.nodes.new("CompositorNodeMath");encode.operation="MULTIPLY_ADD"
        encode.inputs[1].default_value=.5;encode.inputs[2].default_value=.5
        tree.links.new(component,encode.inputs[0])
        tree.links.new(encode.outputs[0],combine.inputs[channel])
    normal=file_node(tree,target/f"{name}_normal.png",raw=True)
    tree.links.new(combine.outputs[0],normal.inputs[0])
    # Forward distance along the authored camera basis, not Euclidean ray range.
    # target_m is the world origin in these recipes; generalized importers retain target.
    forward_distance=dot_components(render.outputs["Position"],-basis.col[2])
    shift=tree.nodes.new("CompositorNodeMath");shift.operation="ADD"
    shift.inputs[1].default_value=-DEPTHS[name]-dmin
    tree.links.new(forward_distance,shift.inputs[0])
    div=tree.nodes.new("CompositorNodeMath");div.operation="DIVIDE";div.inputs[1].default_value=dmax-dmin
    div.use_clamp=True
    tree.links.new(shift.outputs[0],div.inputs[0])
    depth=file_node(tree,target/f"{name}_depth.png",raw=True,depth=True)
    tree.links.new(div.outputs[0],depth.inputs[0])
    emission=file_node(tree,target/f"{name}_emissive.png",raw=False)
    tree.links.new(render.outputs["Emit"],emission.inputs[0])
    roughness=file_node(tree,target/f"{name}_roughness.png",raw=True)
    tree.links.new(render.outputs["ES_Roughness"],roughness.inputs[0])


def move_outputs(target, name):
    for suffix in ["","_normal","_depth","_emissive","_roughness"]:
        src=target/f"{name}{suffix}_0001.png"
        if not src.is_file():
            raise RuntimeError(f"Blender did not produce expected pass: {src}")
        src.replace(target/f"{name}{suffix}.png")


def fixture_metadata(env_id):
    def fx(id,kind,pos,direction=(0,1,0),extent=(1,1,1),intensity=.5,colour=(.7,.8,.85)):
        return {"id":id,"kind":kind,"position_m":list(pos),"direction_xyz":list(direction),
                "extent_m":list(extent),"intensity":intensity,"colour":list(colour),"enabled":True,
                "source_entity_id":f"visual_mock:{env_id}:{id}"}
    regions=[fx("suspended_dust","dust",(0,1,-3),extent=(28,12,5),intensity=.25)]
    if env_id=="ossuary_conduit":
        regions += [fx("pump_leak","steam",(-9,-2,-.1),extent=(1.2,3,1),intensity=.55),
                    fx("failing_bus","sparks",(8,4,-.5),direction=(.2,-1,0),colour=(1,.48,.12))]
    elif env_id=="salvage_hangar":
        regions += [fx("hanging_welder","arc",(-5,1,-.1),extent=(2,1,1),intensity=.45,colour=(.2,.7,1)),
                    fx("cold_haze","smoke",(3,-5,-2),extent=(8,4,2),intensity=.35)]
    elif env_id=="pressure_habitat":
        regions += [fx("seal_leak","steam",(11,2,-.1),direction=(-.7,.2,0),intensity=.6),
                    fx("air_quality","hologram",(1,-1,0),extent=(2,2,.3),intensity=.35,colour=(.2,.65,.45))]
    elif env_id=="biomechanical_vault":
        regions += [fx("unknown_reaction","plasma",(0,1,-2.2),extent=(2,2,1),intensity=.5,colour=(.36,.7,.8)),
                    fx("residual_field","distortion",(0,1,-2.0),extent=(3,3,1),intensity=.3)]
    else:
        regions += [fx("dock_thruster","thruster",(8,-2,.2),direction=(-1,0,0),intensity=.65,colour=(.2,.65,1)),
                    fx("loose_fragment","debris",(-5,3,0),extent=(6,4,3),intensity=.3)]
    return regions


def emit_manifest(env_id, target, args, layer_records, elapsed):
    next_ids=list(SEEDS)
    index=next_ids.index(env_id)
    proxy={"schema_version":1,"coordinate_space":"sector_metres_xyz","authority":"authoring_only",
           "colliders":[{"id":"walkway","kind":"box","center_m":[0,-6.1,0],"size_m":[31,.6,1.6]}],
           "note":"Proxy intent for sibling physics import. This visual mission creates no authoritative body."}
    (target/"proxies.json").write_text(json.dumps(proxy,indent=2)+"\n")
    base=f"res://content/architecture/{env_id}/"
    manifest={
        "schema_version":2,"environment_id":f"es:{env_id}","title":TITLES[env_id],
        "description":DESCRIPTIONS[env_id],
        "projection":"perspective" if env_id=="orbital_approach" else ("oblique" if env_id=="biomechanical_vault" else "side"),
        "extent_m":[WIDTH_M,HEIGHT_M],
        "camera":{"position_m":list(SCENE.camera.location),"target_m":[0,0,0],"up_xyz":[0,1,0],
                  "vertical_size_m":HEIGHT_M,"fov_degrees":math.degrees(2*math.atan(HEIGHT_M/2/CAMERA_Z)),
                  "near_m":.1,"far_m":200},
        "layers":layer_records,
        "colliders":[{"id":"walkway","geometry_ref":base+"proxies.json"}],
        "anchors":[{"id":"entry","position_m":[-12,-4.7,0]},{"id":"exit","position_m":[12,-4.7,0]},
                   {"id":"inspection","position_m":[0,-4.7,0]},{"id":"machinery","position_m":[8,-2,0]}],
        "lights":[{"id":"moving_worklight","position_m":[-5,4,5],"color":[1,.62,.3],"energy":1.8,"range_m":14},
                  {"id":"cold_fill","position_m":[8,3,4],"color":[.25,.6,.8],"energy":1.1,"range_m":12}],
        "fx_regions":fixture_metadata(env_id),
        "connections":[{"anchor_id":"exit","target_environment_id":"es:"+next_ids[(index+1)%len(next_ids)],"target_anchor_id":"entry"},
                       {"anchor_id":"entry","target_environment_id":"es:"+next_ids[(index-1)%len(next_ids)],"target_anchor_id":"exit"}],
        "traversal":{"mode":"visual_mock","floor_y_m":-5.5,"bounds_m":[-14,14,-5.5,6.5]},
        "provenance":{"type":"original_procedural_blender","recipe":"res://art_source/build_orbitals.py",
                      "recipe_revision":REVISION,"seed":SEEDS[env_id],"blender_version":bpy.app.version_string,
                      "recipe_sha256":RECIPE_SHA256,
                      "rights":"Original project-authored geometry and procedural materials; no third-party art. Public project licence is not yet selected.",
                      "auxiliary_truth":"Normal and position passes from authored 3D geometry. Roughness AOV uses the exact shader roughness signal including its procedural variation. No monocular estimates.",
                      "beauty_semantics":"AgX tone-mapped baked illumination, not pure reflectance. Runtime relighting is an artistic approximation.",
                      "emissive_semantics":"Tone-mapped sRGB emission texture with separately authored runtime gain, not a radiometric HDR measurement.",
                      "alpha":"straight","render_engine":"Cycles CPU","samples":args.samples,"denoising":SCENE.cycles.use_denoising,
                      "data_output_colour_management":{"view_transform":"Raw","look":"None","exposure":0.0,"gamma":1.0},
                      "render_camera":{"projection":SCENE.camera.data.type,"position_m":list(SCENE.camera.location),"forward_xyz":list(-SCENE.camera.matrix_world.to_3x3().col[2]),"up_xyz":list(SCENE.camera.matrix_world.to_3x3().col[1]),"horizontal_extent_at_target_m":WIDTH_M,"vertical_extent_at_target_m":HEIGHT_M},
                      "render_seconds":round(elapsed,3),
                      "source_assets":[{"path":layer["albedo"],"role":"unlit painted astronomical radiance; no geometric auxiliary channels","source":"original ImageGen contribution coordinated by parent","sha256":hashlib.sha256((args.output_root/layer["albedo"][6:]).read_bytes()).hexdigest()} for layer in layer_records if "/shared/" in layer["albedo"]]}
    }
    (target/"environment.json").write_text(json.dumps(manifest,indent=2)+"\n")
    entries=[]
    for path in sorted(target.glob("*")):
        if path.is_file() and path.name!="asset_index.json":
            entries.append({"path":path.name,"bytes":path.stat().st_size,
                            "sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
    asset_index={"schema_version":1,"environment_id":manifest["environment_id"],"files":entries,
                 "total_bytes":sum(x["bytes"] for x in entries),"rendered":True,
                 "resolution_px":[SCENE.render.resolution_x,SCENE.render.resolution_y]}
    (target/"asset_index.json").write_text(json.dumps(asset_index,indent=2)+"\n")
    return manifest


def main():
    args=arguments()
    ids=list(SEEDS) if args.environments=="all" else args.environments.split(",")
    if any(x not in SEEDS for x in ids):
        raise SystemExit("Unknown environment; choose: "+",".join(SEEDS))
    catalog=[]
    receipts=[]
    for env_id in ids:
        started=time.monotonic()
        setup(env_id,args)
        BUILDERS[env_id]()
        bpy.context.view_layer.update()
        if args.save_blend or args.geometry_only:
            bpy.ops.wm.save_as_mainfile(filepath=str(args.work_dir/f"{env_id}.blend"))
        if args.geometry_only:
            receipts.append({"environment_id":env_id,"geometry_only":True,"object_count":COUNTER})
            continue
        target=args.output_root/"content"/"architecture"/env_id
        target.mkdir(parents=True,exist_ok=True)
        records=[]
        for name in COLLECTIONS:
            for key,col in GROUPS.items():
                col.hide_render=(key!=name)
            dmin,dmax=bounds_for_layer(name)
            compositor_outputs(target,name,dmin,dmax)
            bpy.ops.render.render()
            move_outputs(target,name)
            base=f"res://content/architecture/{env_id}/"
            records.append({"id":name,"depth_m":DEPTHS[name],"order":0,"alpha_mode":"opaque" if name=="astral" else "cutout",
                            "alpha_cutoff":.42,"albedo":base+name+".png","parallax":PARALLAX[name],
                            "dimensions_px":[SCENE.render.resolution_x,SCENE.render.resolution_y],
                            "color_space":"srgb","surface_kind":"baked_lit_color","normal_space":"camera_opengl",
                            "normal_strength":.65,"emission_strength":1.6,"roughness":.8,
                            "lit":name!="astral","maps":{"normal":base+name+"_normal.png",
                              "depth":base+name+"_depth.png","emissive":base+name+"_emissive.png","roughness":base+name+"_roughness.png"},
                            "depth_encoding":{"mode":"linear_offset","min_m":round(dmin,6),"max_m":round(dmax,6),
                                              "reference":"authored_geometry"},
                            "depth_subdivisions":32,"map_color_spaces":{"normal":"linear","depth":"linear","emissive":"srgb","roughness":"linear"}})
        # Optional exact original AI radiance donor: never infer normals/depth from the painting.
        # Keep native rendered astral fallback files for reproducibility and comparison.
        vista=args.output_root/"content"/"architecture"/"shared"/(env_id+"_vista.png")
        if not vista.is_file() and env_id=="orbital_approach":
            vista=args.output_root/"content"/"architecture"/"shared"/"orbital_vista.png"
        if vista.is_file():
            header=vista.read_bytes()[:24]
            if header[:8]!=b"\x89PNG\r\n\x1a\n":
                raise RuntimeError("orbital_vista.png is not PNG")
            import struct
            vw,vh=struct.unpack(">II",header[16:24])
            records[0].update(albedo="res://content/architecture/shared/"+vista.name,
                              dimensions_px=[vw,vh],maps={},map_color_spaces={},lit=False,
                              surface_kind="baked_lit_color",emission_strength=0)
            records[0].pop("depth_encoding",None)
            fallback=args.work_dir/env_id/"procedural_fallback"
            fallback.mkdir(parents=True,exist_ok=True)
            for native in target.glob("astral*.png"):
                native.replace(fallback/native.name)
        manifest=emit_manifest(env_id,target,args,records,time.monotonic()-started)
        catalog.append({"id":manifest["environment_id"],"environment_id":manifest["environment_id"],"title":TITLES[env_id],
                        "subtitle":DESCRIPTIONS[env_id],"description":DESCRIPTIONS[env_id],
                        "manifest":f"res://content/architecture/{env_id}/environment.json","projection":manifest["projection"]})
        receipts.append({"environment_id":env_id,"rendered":True,"layers":len(records),
                         "object_count":COUNTER,"seconds":round(time.monotonic()-started,3)})
    out=args.output_root/"content"/"architecture"
    out.mkdir(parents=True,exist_ok=True)
    # Partial rebuilds preserve other catalog entries that still exist on disk.
    catalog_path=out/"catalogue.json"
    if catalog_path.exists():
        old=json.loads(catalog_path.read_text())
        for entry in old.get("environments",[]):
            if entry["environment_id"] not in [x["environment_id"] for x in catalog]:
                catalog.append(entry)
    order={f"es:{name}":i for i,name in enumerate(SEEDS)}
    catalog.sort(key=lambda x:order.get(x["environment_id"],999))
    catalog_path.write_text(json.dumps({"schema_version":1,"collection":"The Sepulchral Anchorage — visual studies",
                                       "environments":catalog},indent=2)+"\n")
    (args.work_dir/"render_receipt.json").write_text(json.dumps({"recipe":REVISION,"blender":bpy.app.version_string,
                                                               "results":receipts},indent=2)+"\n")
    print("ES_FOUNDRY_COMPLETE "+json.dumps(receipts))


if __name__=="__main__":
    main()


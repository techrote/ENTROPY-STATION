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
from mathutils import Vector

REVISION = "ES-FOUNDRY-002.1"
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
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*base, 1)
        bsdf.inputs["Emission Strength"].default_value = emission
    if rust:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = 5.5
        tex.inputs["Detail"].default_value = 4.0
        tex.inputs["Roughness"].default_value = 0.78
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.28
        ramp.color_ramp.elements[0].color = (*base, 1)
        ramp.color_ramp.elements[1].position = 0.73
        ramp.color_ramp.elements[1].color = (*rust, 1)
        nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
        bumptex = nt.nodes.new("ShaderNodeTexNoise")
        bumptex.inputs["Scale"].default_value = 105.0
        bumptex.inputs["Detail"].default_value = 2.0
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.22
        bump.inputs["Distance"].default_value = 0.055
        nt.links.new(bumptex.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    aov = nt.nodes.new("ShaderNodeOutputAOV")
    aov.name = "ES_Roughness"
    if hasattr(aov, "aov_name"):
        aov.aov_name = "ES_Roughness"
    aov.inputs["Value"].default_value = roughness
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
    SCENE.view_settings.exposure = 0.55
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
    camera.rotation_euler = (-camera.location).to_track_quat("-Z", "Y").to_euler()
    # Source camera basis is exported; oblique source normals/depth are transformed below.
    SCENE.camera = camera
    MAT = {
        "iron": material("ancient_iron", (0.11, 0.145, 0.15), (0.27, 0.16, 0.095)),
        "dark": material("graphitic_casting", (0.028, 0.038, 0.043), (0.095, 0.08, 0.062)),
        "rust": material("deep_ochre_corrosion", (0.16, 0.07, 0.025), (0.42, 0.25, 0.09)),
        "bone": material("vitrified_calcium_alloy", (0.48, 0.46, 0.36), (0.16, 0.19, 0.16), 0.25),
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


def sky(interior=True):
    box("astral",(0,0,-22),(40,24,.1),"sky",0)
    if interior:
        # Layered remote silhouette windows remain part of the far painted space.
        for k in range(65):
            x,y=RNG.uniform(-19,19),RNG.uniform(-10,10)
            box("astral",(x,y,-21.8),(RNG.uniform(.15,1),RNG.uniform(.4,3),.12),"dark",0)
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
    panels("remote",-15,-6,11,5,3,3,-10.5,"dark")
    for x in [-12,-4,4,12]:
        aperture("remote",x,-.8,-9.8,3.8,9,"dark")
        for k in range(5):
            box("remote",(x,-.3+k*.55,-9.7),(2.5,.06,.2),"rust",0)
    panels("architecture",-15,-7,11,2,3,2,-5.1,"iron")
    for x in [-15,-9,-3,3,9,15]:
        box("architecture",(x,.3,-4.5),(.35,16,1.25),"iron",.08)
        for side in [-1,1]:
            box("architecture",(x+side*.8,6.8,-4.4),(1.9,.4,1.2),"rust",.05,side*.65)
        for y in [-5,-2,1,4,6]:
            box("architecture",(x,y,-3.8),(.75,.16,.28),"rust",.03)
    for k in range(11):
        cable("architecture",-17,17,7.5-k*.17,1.0+k*.1,-3.7-k*.04,.055,"dark",k)
    catwalk("infrastructure",-5.9,-.7,rail=False)
    for x,y,r in [(-10,-2.8,1.7),(9,-2.8,1.35)]:
        cylinder("infrastructure",(x,y,-1),r,1.5,"iron",48)
        ring("infrastructure",(x,y,-.15),r*.86,r*.68,.3,"rust",48)
        cylinder("infrastructure",(x,y,.05),r*.43,.12,"dark",36)
        bolts("infrastructure",(x,y,.22),r*.78,18,size=.075)
        for j in range(9):
            box("infrastructure",(x-1.2+j*.3,y+1.8,-.4),(.14,1.1,.2),"iron",.02)
    for k in range(5):
        z=-.3+k*.05
        tube("infrastructure",[(-16,-4.3+k*.17,z),(-5,-4.3+k*.17,z),(-3,-2+k*.17,z),(2,-2+k*.17,z)],.085,"rust")
    for x in [-7,6]:
        light_strip("infrastructure",(x,4.9,-.1),(1.8,.08),"amber")
    for side in [-1,1]:
        box("foreground",(side*16.05,0,2.75),(1.4,20,1.0),"dark",.12,side*.035)
        box("foreground",(side*13.7,7.4,2.8),(6.5,.75,.8),"iron",.1,side*.14)
    cable("foreground",-16,15,9,3.0,3.0,.13,"dark")
    cable("foreground",-16,6,8.6,2.8,3.2,.08,"dark",2)
    box("foreground",(-13,-6.2,2.8),(3.8,1.5,.8),"dark",.08,-.09)


def hangar():
    sky()
    # Monumental three-stage coaxial engine, dwarfing newer catwalks.
    for r,w,z in [(7.6,.65,-10.7),(6.4,.5,-10.2),(5.35,.42,-9.7)]:
        ring("remote",(1,1.7,z),r,r-w,.6,"dark",96)
    cylinder("remote",(1,1.7,-11),4.8,.6,"black",64)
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
    for x in [-6.7,-4.3]:
        cylinder("infrastructure",(x,5.2,-.1),.55,.25,"dark",24)
        tube("infrastructure",[(x,4.8,-.4),(x,1.4,-.4)],.055,"dark")
    box("infrastructure",(-5.5,1.2,-.4),(2.9,.5,.7),"iron")
    for s in [-1,1]:
        tube("infrastructure",[(-5.5+s*1.25,1.1,-.3),(-5.5+s*1.8,-.4,-.3),(-5.5+s*.85,-1.0,-.3)],.18,"iron")
    for i in range(9):
        x=RNG.uniform(-13,13); y=RNG.uniform(-5.8,-4.9)
        box("infrastructure",(x,y,-.3),(RNG.uniform(.8,2.8),RNG.uniform(.5,1.7),.9),"dark",.06,RNG.uniform(-.12,.12))
    light_strip("infrastructure",(11,3.8,-.1),(.12,2.1),"cold")
    light_strip("infrastructure",(-11,3.4,-.1),(.12,1.4),"amber")
    # Giant upper near crane rail, open center for traversal.
    box("foreground",(0,8.2,2.8),(35,1.2,1.5),"dark",.12)
    for x in [-15.5,15.3]:
        box("foreground",(x,0,2.7),(1.4,19,1.6),"dark",.12)
    cable("foreground",-16,7,8.1,2.1,3.2,.12,"dark")
    box("foreground",(12.8,-6.9,3),(6.7,1.2,1.6),"iron",.08,.08)


def habitat():
    sky()
    # Pressure cells stacked behind a huge fractured habitat seal.
    for x in [-12,-6,0,6,12]:
        for y in [-4,2,8]:
            ring("remote",(x,y,-10.1),2.72,2.38,.45,"dark",6,start=PI/6,end=PI/6+2*PI)
            cylinder("remote",(x,y,-10.5),2.35,.15,"verdigris",6)
            light_strip("remote",(x,y+1.4,-9.7),(1.3,.045),"cold")
    ring("architecture",(-2,1,-4.8),8.5,7.9,1.1,"verdigris",96,start=-.1,end=5.4)
    ring("architecture",(-2,1,-4.3),7.65,7.43,.4,"iron",96,start=.1,end=5.7)
    bolts("architecture",(-2,1,-3.8),8.17,48,size=.09)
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


def vault():
    sky()
    # Deep radial socket with overlapping antique ceramic anatomical structures.
    cylinder("remote",(0,1,-10.7),7.4,.3,"black",96)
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
    cylinder("architecture",(0,1,-4.8),1.84,.2,"black",64)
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
    if not raw:
        node.format.view_settings.look="AgX - Medium High Contrast"
        node.format.view_settings.exposure=0.55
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
                      "recipe_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                      "rights":"Original project-authored geometry and procedural materials; no third-party art. Public project licence is not yet selected.",
                      "auxiliary_truth":"Normal and position passes from authored 3D geometry. Roughness AOV exact assigned material value. No monocular estimates.",
                      "beauty_semantics":"AgX tone-mapped baked illumination, not pure reflectance. Runtime relighting is an artistic approximation.",
                      "emissive_semantics":"Tone-mapped sRGB emission texture with separately authored runtime gain, not a radiometric HDR measurement.",
                      "alpha":"straight","render_engine":"Cycles CPU","samples":args.samples,"denoising":SCENE.cycles.use_denoising,
                      "render_camera":{"projection":SCENE.camera.data.type,"position_m":list(SCENE.camera.location),"forward_xyz":list(-SCENE.camera.matrix_world.to_3x3().col[2]),"up_xyz":list(SCENE.camera.matrix_world.to_3x3().col[1]),"horizontal_extent_at_target_m":WIDTH_M,"vertical_extent_at_target_m":HEIGHT_M},
                      "render_seconds":round(elapsed,3),
                      "source_assets":[{"path":layer["albedo"],"role":"unlit painted astronomical radiance; no geometric auxiliary channels","source":"original ImageGen contribution coordinated by parent"} for layer in layer_records if "/shared/" in layer["albedo"]]}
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
        vista=args.output_root/"content"/"architecture"/"shared"/"orbital_vista.png"
        if env_id=="orbital_approach" and vista.is_file():
            header=vista.read_bytes()[:24]
            if header[:8]!=b"\x89PNG\r\n\x1a\n":
                raise RuntimeError("orbital_vista.png is not PNG")
            import struct
            vw,vh=struct.unpack(">II",header[16:24])
            records[0].update(albedo="res://content/architecture/shared/orbital_vista.png",
                              dimensions_px=[vw,vh],maps={},map_color_spaces={},lit=False,
                              surface_kind="baked_lit_color",emission_strength=0)
            records[0].pop("depth_encoding",None)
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


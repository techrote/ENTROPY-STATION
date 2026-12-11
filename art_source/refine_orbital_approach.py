#!/usr/bin/env python3
"""One original exterior refinement over the authenticated ES-FOUNDRY-002.3 base.

Rebuild only orbital_approach. The original painted vista and perspective/data
exporter remain unchanged; new geometry replaces the repetitive ribbed wall.
"""
from __future__ import annotations
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import sys
import bpy

HERE = Path(__file__).resolve().parent
BASE_SHA256 = "8f22307a33a49cc2fc27d8fb6a937bf28fb82a1a61fac9fa4de640c4953ae5a6"
BASE_PATH = HERE / "build_orbitals.py"
if hashlib.sha256(BASE_PATH.read_bytes()).hexdigest() != BASE_SHA256:
    raise RuntimeError("Exterior refinement requires the frozen calibrated base recipe.")
spec = importlib.util.spec_from_file_location("es_approach_frozen_foundry", BASE_PATH)
b = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = b
spec.loader.exec_module(b)
REVISION = "ES-FOUNDRY-002.5-APPROACH1"
RECIPE_SHA256 = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
PI = math.pi
FLOOR_Y = -5.5
DECK_Y = -5.8
DECK_Z = -.3
CONTROLLER = (-11.8, -3.6, .12)
_original_setup = b.setup
_original_arguments = b.arguments
_original_emit_manifest = b.emit_manifest


def arguments():
    args = _original_arguments()
    if args.environments == "all":
        args.environments = "orbital_approach"
    if args.environments != "orbital_approach":
        raise SystemExit("This additive recipe only renders orbital_approach.")
    return args


def setup(env_id, args):
    _original_setup(env_id, args)
    # World-metre corrosion remains inherited. Cool the alloy and localise oxide
    # rather than mapping brown stripes onto a large repeating structural wall.
    b.MAT["iron"] = b.material("weathered_docking_alloy", (.045,.067,.080),
                                (.085,.100,.105), .78, .80)
    b.MAT["dark"] = b.material("graphite_load_casting", (.021,.031,.040),
                                (.055,.070,.077), .72, .86)
    b.MAT["silver"] = b.material("cold_worn_flange_edges", (.24,.31,.34),
                                  (.075,.103,.115), .83, .63)
    b.MAT["rust"] = b.material("local_joint_oxidation", (.055,.047,.039),
                                (.14,.085,.045), .55, .89)
    b.MAT["ceramic"] = b.material("fractured_pressure_insulator", (.22,.25,.24),
                                   (.09,.13,.13), .24, .86)
    b.MAT["amber"] = b.material("sheltered_dock_phosphor", (.42,.19,.055),
                                  metallic=0, roughness=.8, emission=.34)
    b.MAT["cold"] = b.material("dim_dock_alignment_cathode", (.10,.24,.28),
                                 metallic=0, roughness=.8, emission=.30)
    for obj in b.SCENE.objects:
        if obj.type == "LIGHT":
            if "Broad cold" in obj.name:
                obj.data.energy = 2800
            elif "Old amber" in obj.name:
                obj.data.energy = 720
            elif "Soft floor" in obj.name:
                obj.data.energy = 680
    b.SCENE.world.node_tree.nodes["Background"].inputs["Strength"].default_value = .20
    b.DESCRIPTIONS["orbital_approach"] = (
        "A fractured docking spur opens onto orbital ruins; mismatched service trusses cling to the old load path.")


def harness(group, points, radius=.04, mat="dark", name="obsolete_service_harness"):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 10
    curve.bevel_resolution = 2
    curve.bevel_depth = radius
    curve.use_fill_caps = False
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points)-1)
    for point, xyz in zip(spline.bezier_points, points):
        point.co = xyz
        point.handle_left_type = "AUTO"
        point.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, curve)
    b.GROUPS[group].objects.link(obj)
    curve.materials.append(b.MAT[mat])
    return obj


def coupling(group, origin, radius=.65, broken=False):
    x,y,z = origin
    b.cylinder(group,(x,y,z),radius*.80,.38,"dark",40)
    b.ring(group,(x,y,z+.21),radius,radius*.72,.13,"silver",48,
           start=.22 if broken else 0,end=5.25 if broken else 2*PI,
           name="worn_pressure_coupling")
    b.ring(group,(x,y,z+.28),radius*.59,radius*.43,.10,"dark",40,
           start=.45,end=5.6,name="keyed_inner_collar")
    for a in [.55,1.60,2.65,3.75,4.80]:
        bx,by=x+radius*.87*math.cos(a),y+radius*.87*math.sin(a)
        b.cylinder(group,(bx,by,z+.32),.05,.06,"rust",6)
    b.box(group,(x+radius*.57,y-radius*.63,z+.36),(.22,.13,.09),"iron",.015,.12)
    if broken:
        b.plate(group,[(x+.52*radius,y-.72*radius),(x+.86*radius,y-.52*radius),
                       (x+1.13*radius,y-.78*radius),(x+.79*radius,y-.98*radius)],
                z+.20,.12,"iron","sheared_coupling_tooth")


def flange_web(group, a, c, width=.22, depth=.45):
    # Sparse built-up metal members, with twin edge flanges and a dark central web.
    b.brace(group,a,c,width,depth,"dark")
    dx,dy=c[0]-a[0],c[1]-a[1]
    length=math.hypot(dx,dy)
    nx,ny=-dy/length,dx/length
    for side in [-1,1]:
        aa=(a[0]+nx*width*.58*side,a[1]+ny*width*.58*side,a[2]+depth*.44)
        cc=(c[0]+nx*width*.58*side,c[1]+ny*width*.58*side,c[2]+depth*.44)
        b.brace(group,aa,cc,.045,.065,"iron")


def service_panel(group, position):
    x,y,z=position
    b.box(group,(x,y,z),(.65,1.0,.26),"dark",.045,.035,"later_service_controller")
    b.box(group,(x,y+.17,z+.16),(.42,.28,.065),"black",.015)
    b.light_strip(group,(x-.10,y+.17,z+.20),(.15,.024),"amber")
    for yy in [-.16,-.28,-.40]:
        b.box(group,(x+.13,y+yy,z+.16),(.20,.035,.07),"iron",.008)
    for xx in [-.26,.26]:
        for yy in [-.40,.40]:
            b.cylinder(group,(x+xx,y+yy,z+.16),.026,.045,"silver",6)


def exterior():
    b.sky(False)
    # Distant surviving arc fragments stay near the edges. No complete added ring
    # or cross-screen spokes compete with the retained immense orbital painting.
    b.ring("remote",(-10.8,3.3,-10.5),12.9,12.58,.42,"iron",96,start=1.57,end=3.72,
           name="distant_broken_load_arc")
    b.ring("remote",(1.5,1.7,-10.4),14.5,14.27,.34,"dark",96,start=-.42,end=.76,
           name="separate_distant_arc_fragment")
    for a in [1.80,2.35,2.87,3.34]:
        x,y=-10.8+12.73*math.cos(a),3.3+12.73*math.sin(a)
        b.box("remote",(x,y,-10.15),(.19,.80,.34),"dark",.025,a-PI/2)
    flange_web("remote",(-18,-5.9,-10.2),(-11.0,-7.4,-10.2),.17,.30)
    flange_web("remote",(14.1,6.4,-10.2),(18,8.2,-10.2),.15,.28)

    # Open, asymmetric docking trusses. All middle apertures are genuine absence
    # of source geometry, not alpha painted over a broad wall or repeated slats.
    for a,c,w in [
        ((-18,-6.9,-4.7),(-11.0,-5.2,-4.7),.36),
        ((-17.0,-1.0,-4.7),(-11.0,-5.2,-4.7),.24),
        ((-17.0,-1.0,-4.7),(-16.3,-6.5,-4.7),.29),
        ((-16.3,-6.5,-4.7),(-14.3,-3.0,-4.7),.13),
        ((-14.3,-3.0,-4.7),(-12.5,-5.55,-4.7),.12),
        ((10.5,-5.7,-4.7),(17.5,-4.1,-4.7),.31),
        ((13.3,.8,-4.7),(17.5,-4.1,-4.7),.25),
        ((13.3,.8,-4.7),(10.5,-5.7,-4.7),.20),
        ((11.7,-2.7,-4.7),(16.1,-3.1,-4.7),.12),
    ]:
        flange_web("architecture",a,c,w,.52 if w>.2 else .30)
    b.plate("architecture",[(-18,3.9),(-16.8,3.2),(-16.1,.6),(-15.1,-.3),
                            (-15.7,-1.1),(-14.5,-2.3),(-15.1,-3.2),
                            (-17.5,-2.1),(-18,-2.6)],-4.45,.52,"iron","torn_docking_root_plate")
    b.plate("architecture",[(15.7,7.7),(18,8.9),(18,4.2),(16.9,3.8),
                            (15.4,4.5),(14.5,3.7),(14.7,5.8)],-4.45,.47,"dark",
            "fractured_upper_service_hood")
    b.plate("architecture",[(-18,-7.9),(-10.2,-7.1),(-9.4,-6.2),(-11.0,-5.5),
                            (-13.5,-6.4),(-16.0,-6.7),(-18,-6.3)],-4.32,.38,"dark")
    coupling("architecture",(-14.7,-1.65,-3.88),.78,True)
    coupling("architecture",(13.4,.85,-3.90),.91,False)
    # Local insulating scars and old repair straps break the structural rhythm.
    for center,size,angle in [
        ((-15.9,.65,-4.02),(.42,1.7,.13),-.28),
        ((-13.2,-4.55,-3.98),(.34,.93,.14),.72),
        ((14.0,4.9,-3.99),(.38,1.35,.12),.21),
        ((15.4,-2.1,-3.98),(.26,1.1,.16),-.57),
    ]:
        b.box("architecture",center,size,"ceramic",.025,angle,"mismatched_pressure_insulator")
    for j in range(5):
        p=j*.12
        harness("architecture",[(-16.5+p,5.1,-3.85),(-14.8+p,2.3,-3.7),
                                 (-15.5+p,-.2,-3.65),(-14.3+p,-3.5,-3.7),
                                 (-11.0+p,-5.5,-3.8)],.027+.004*(j%2))
    for j in range(4):
        p=j*.14
        harness("architecture",[(17.3,6.8-p,-3.8),(15.1,4.0-p,-3.6),
                                 (14.6,.6-p,-3.5),(12.6,-2.1-p,-3.65),
                                 (13.2,-5.5-p,-3.8)],.032,"iron")

    # The traversal datum stays -5.5 m. Deck and grating nominal tops now sit
    # 0.045 m beneath it, matching the explicit visual-mock authoring convention.
    b.catwalk("infrastructure",DECK_Y,DECK_Z,-16,16,rail=False)
    flange_web("infrastructure",(-15.5,-6.05,-.2),(-10.8,-7.45,-.2),.15,.42)
    flange_web("infrastructure",(8.8,-7.35,-.2),(14.8,-6.05,-.2),.18,.44)
    # Human-scale hardware is clustered at the docking ends, not tall repeated posts.
    coupling("infrastructure",(-12.5,-3.1,-.35),.57,True)
    b.box("infrastructure",(-12.9,-4.45,-.35),(.33,2.0,.46),"iron",.045,-.13)
    b.brace("infrastructure",(-12.9,-5.5,-.30),(-11.65,-3.35,-.30),.12,.24,"dark")
    service_panel("infrastructure",CONTROLLER)
    b.box("infrastructure",(13.55,-3.9,-.25),(.28,3.2,.56),"dark",.04,-.08)
    b.plate("infrastructure",[(12.6,-3.1),(13.9,-2.9),(14.3,-2.15),(14.1,-1.55),
                              (13.7,-1.8),(13.6,-2.4),(12.4,-2.7)],
            .05,.38,"iron","fractured_docking_claw")
    b.cylinder("infrastructure",(12.45,-3.0,.25),.23,.72,"dark",32,axis="X",
               name="small_dock_attitude_nozzle")
    b.ring("infrastructure",(12.08,-3.0,.25),.25,.17,.08,"silver",32).rotation_euler.y=PI/2
    b.light_strip("infrastructure",(13.38,-2.15,.27),(.07,.20),"cold")
    for j in range(3):
        p=.11*j
        harness("infrastructure",[(-13.4+p,-2.8,.20),(-12.9+p,-3.6,.18),
                                   (-13.25+p,-4.4,.17),(-12.5+p,-5.6,.12)],.032)
        harness("infrastructure",[(13.7+p,-1.7,.16),(13.1+p,-3.3,.19),
                                   (14.2+p,-4.3,.16),(14.4+p,-5.6,.08)],.035,"iron")
    for x in [-14.6,13.8]:
        b.box("infrastructure",(x,-5.24,.14),(.65,.16,.38),"dark",.035)
        b.cylinder("infrastructure",(x,-5.15,.15),.09,.26,"silver",12,axis="Y")

    # Sparse close silhouettes frame the view and supply real foreground occlusion.
    b.plate("foreground",[(-18,-9),(-11.9,-9),(-12.5,-7.8),(-14.2,-7.2),
                          (-14.4,-5.9),(-15.3,-5.1),(-16.2,-2.7),(-18,-2.2)],
            3.0,.58,"dark","near_fractured_docking_jaw")
    flange_web("foreground",(-17.7,-6.8,2.8),(-15.4,-1.3,2.8),.30,.70)
    coupling("foreground",(-16.0,-4.2,3.22),.64,True)
    b.plate("foreground",[(14.4,9),(18,9),(18,4.2),(16.7,4.8),
                          (16.2,6.0),(15.2,6.3)],3.0,.66,"dark","near_broken_service_canopy")
    b.plate("foreground",[(15.3,-8.8),(18,-8.8),(18,-4.7),(16.8,-5.2),
                          (16.4,-6.4),(15.1,-7.1)],3.1,.54,"iron")
    for j in range(3):
        p=j*.16
        harness("foreground",[(-17,8.6-p,3.1),(-12.1,7.1-p,3.0),
                               (-8.2,7.7-p,3.05),(-5.1,9.3-p,3.1)],.041+.005*j)
    harness("foreground",[(17.8,8.0,3.2),(16.1,6.4,3.2),(17.0,4.8,3.1)],.085,"dark")


def emit_manifest(env_id, target, args, layer_records, elapsed):
    for layer in layer_records:
        layer["emission_strength"] = 0 if layer["id"] == "astral" else .45
    manifest = _original_emit_manifest(env_id,target,args,layer_records,elapsed)
    provenance=manifest["provenance"]
    provenance.update(
        recipe="res://art_source/refine_orbital_approach.py",
        recipe_revision=REVISION, recipe_sha256=RECIPE_SHA256,
        base_recipe={"path":"res://art_source/build_orbitals.py","sha256":BASE_SHA256,
                     "revision":"ES-FOUNDRY-002.3"},
        refinement={
            "scope":"Single exterior candidate; original AI pixels, calibrated perspective camera and traversal datum preserved.",
            "prior_art_commit":"0cf920767e069a24bf7db906e2914214dbf31766",
            "prior_render_commit":"73b2cb02a0bda387f592e3dbb86811a38557f815",
            "prior_render_source_commit":"6ec2fd6cc1343fe866edc85b5ae132d78b790e9e",
            "changes":"Open asymmetric docking trusses, local keyed couplings, cable harnesses, fractured edge silhouettes and cool weathered alloy replace the regular tall ribbed wall.",
        },
        authoring_reference={
            "coordinate_space":"canonical sector XYZ metres",
            "machinery_controller_origin_m":list(CONTROLLER),
            "visual_mock_floor_y_m":FLOOR_Y,
            "deck_center_m":[0,DECK_Y,DECK_Z],"deck_size_m":[32,.38,1.2],
            "nominal_grating_top_y_m":-5.545,"visual_clearance_m":.045,
            "geometry_dimensions":"nominal authored box extents before bevel",
            "collision_status":"independent approximate proxy only; no authoritative contact simulation",
        })
    for anchor in manifest["anchors"]:
        if anchor["id"] == "machinery": anchor["position_m"] = list(CONTROLLER)
    manifest["lights"][0].update(color=[.65,.78,.86],energy=1.45,range_m=13)
    manifest["lights"][1].update(color=[.25,.48,.60],energy=.75,range_m=11)
    for region in manifest["fx_regions"]:
        if region["id"]=="suspended_dust": region["intensity"]=.10
        elif region["id"]=="dock_thruster":
            region.update(position_m=[12.08,-3.0,.25],intensity=.22)
        elif region["id"]=="loose_fragment":
            region.update(position_m=[-2.5,3.2,-1],intensity=.18)
    (target/"environment.json").write_text(json.dumps(manifest,indent=2)+"\n")
    entries=[]
    for path in sorted(target.iterdir()):
        if path.is_file() and path.name!="asset_index.json" and path.suffix!=".import":
            entries.append({"path":path.name,"bytes":path.stat().st_size,
                            "sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
    index={"schema_version":1,"environment_id":manifest["environment_id"],"files":entries,
           "total_bytes":sum(x["bytes"] for x in entries),"rendered":True,
           "resolution_px":[b.SCENE.render.resolution_x,b.SCENE.render.resolution_y]}
    (target/"asset_index.json").write_text(json.dumps(index,indent=2)+"\n")
    return manifest


b.setup = setup
b.arguments = arguments
b.BUILDERS["orbital_approach"] = exterior
b.emit_manifest = emit_manifest
b.REVISION = REVISION
b.RECIPE_SHA256 = RECIPE_SHA256

if __name__ == "__main__":
    b.main()

#!/usr/bin/env python3
"""Original Habitat/Vault refinement, layered over the frozen ES-FOUNDRY-002.3 recipe.

blender -b -t 2 --python-exit-code 1 --python art_source/refine_habitat_vault.py -- \
  --output-root out/foundry --work-dir out/foundry-work --resolution 1920 --samples 32

Only these two builders and their artistic metadata change. Calibrated camera,
neutral normal/depth export, layer separation and base materials are inherited
from a byte-authenticated frozen recipe. No source image is segmented or inferred.
"""
from __future__ import annotations
import hashlib
import importlib.util
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
BASE_SHA256 = "8f22307a33a49cc2fc27d8fb6a937bf28fb82a1a61fac9fa4de640c4953ae5a6"
BASE_PATH = HERE / "build_orbitals.py"
if hashlib.sha256(BASE_PATH.read_bytes()).hexdigest() != BASE_SHA256:
    raise RuntimeError("The refinement requires the authenticated frozen ES-FOUNDRY-002.3 base.")
spec = importlib.util.spec_from_file_location("es_frozen_foundry", BASE_PATH)
b = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = b
spec.loader.exec_module(b)
REFINEMENT_REVISION = "ES-FOUNDRY-002.4-HV1"
REFINEMENT_SHA256 = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
PI = math.pi
TARGETS = ("pressure_habitat", "biomechanical_vault")
_original_setup = b.setup
_original_arguments = b.arguments
_original_emit_manifest = b.emit_manifest


def arguments():
    args = _original_arguments()
    if args.environments == "all":
        args.environments = ",".join(TARGETS)
    if any(name not in TARGETS for name in args.environments.split(",")):
        raise SystemExit("This additive recipe only rebuilds pressure_habitat and biomechanical_vault.")
    return args


def setup(env_id, args):
    _original_setup(env_id, args)
    b.MAT["quiet_amber"] = b.material("sheltered_old_phosphor", (.35,.15,.035),
                                     metallic=0, roughness=.8, emission=.32)
    b.MAT["quiet_cold"] = b.material("faint_service_cathode", (.075,.21,.20),
                                    metallic=0, roughness=.8, emission=.25)
    b.MAT["membrane"] = b.material("mineralized_pressure_membrane",
                                   (.035,.052,.045),(.095,.11,.07),.15,.93)
    b.MAT["old_ceramic"] = b.material("darkened_calcium_composite",
                                      (.18,.19,.16),(.065,.09,.075),.25,.88)
    b.MAT["scar"] = b.material("exposed_splintered_metal",
                               (.17,.18,.16),(.065,.073,.067),.55,.82)
    b.MAT["amber"] = b.MAT["quiet_amber"]
    b.MAT["cold"] = b.MAT["quiet_cold"]
    # The large source painting establishes scale. Local structures remain darker,
    # retaining edge light and small purposeful lamps without full white emitters.
    for obj in b.SCENE.objects:
        if obj.type != "LIGHT":
            continue
        if "Broad cold" in obj.name:
            obj.data.energy = 2350 if env_id == "pressure_habitat" else 1950
        elif "Old amber" in obj.name:
            obj.data.energy = 1050 if env_id == "pressure_habitat" else 780
        elif "Soft floor" in obj.name:
            obj.data.energy = 520
    b.SCENE.world.node_tree.nodes["Background"].inputs["Strength"].default_value = .19
    if env_id == "biomechanical_vault":
        b.MAT["bone"] = b.MAT["old_ceramic"]
    b.DESCRIPTIONS["pressure_habitat"] = (
        "A former refuge opened along a shattered pressure diaphragm; later repairs have become mineral trellises.")
    b.DESCRIPTIONS["biomechanical_vault"] = (
        "A service cradle wraps a surviving organ of unknown purpose; incompatible repairs cling to its calcified bones.")


def organic(group, points, radius, mat="dark", radii=None, name="eroded_service_ligament"):
    """Smooth variable-radius authored geometry, with real open tube ends."""
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 12
    curve.bevel_resolution = 3
    curve.bevel_depth = radius
    curve.use_fill_caps = False
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(len(points)-1)
    for i, (point, xyz) in enumerate(zip(spline.bezier_points, points)):
        point.co = xyz
        point.handle_left_type = "AUTO"
        point.handle_right_type = "AUTO"
        if radii is not None:
            point.radius = radii[i]
    obj = bpy.data.objects.new(name, curve)
    b.GROUPS[group].objects.link(obj)
    curve.materials.append(b.MAT[mat])
    return obj


def splint(group, center, length, angle, mat="iron", width=.16, zdepth=.15):
    x,y,z = center
    obj = b.box(group,center,(length,width,zdepth),mat,.018,angle,"incompatible_repair_splint")
    dx,dy = math.cos(angle)*length*.38, math.sin(angle)*length*.38
    for sign in (-1,1):
        b.cylinder(group,(x+sign*dx,y+sign*dy,z+zdepth*.6),.045,.045,"rust",6)
    return obj


def scars(group, x, y, z, width, height, count=9):
    """Sparse small relief cuts; no tiled texture or label supplies the detail."""
    for _ in range(count):
        px=x+b.RNG.uniform(-width*.45,width*.45)
        py=y+b.RNG.uniform(-height*.45,height*.45)
        b.tube(group,[(px,py,z),(px+.06,py+.11,z+.008),
                      (px+b.RNG.uniform(.12,.28),py+.19,z)],.008,"black","stress_score")


def dead_meter(group, position, scale=.5, lit=False):
    x,y,z=position
    b.box(group,(x,y,z),(1.45*scale,.85*scale,.22),"dark",.06,-.035,"obsolete_sealed_meter")
    b.box(group,(x-.1*scale,y+.05*scale,z+.13),(.9*scale,.40*scale,.035),"black",.018)
    # One sheltered slit belongs to a service point; other controls have gone dark.
    if lit:
        b.light_strip(group,(x-.08*scale,y+.05*scale,z+.16),(.33*scale,.028),"quiet_amber")
    for offset in [-.42,.38]:
        b.cylinder(group,(x+offset*scale,y-.27*scale,z+.15),.065*scale,.05,"rust",8)
    for i in range(6):
        b.box(group,(x-.31*scale+i*.105*scale,y+.055*scale,z+.16),
              (.018*scale,.14*scale,.008),"iron",0,name="unreadable_old_scale")


def habitat():
    b.sky()
    # Sparse broken pressure skeleton. The previous hexagonal lattice and its
    # repeated lamps are intentionally absent; the deep habitat remains visible.
    organic("remote",[(-18,-7,-10.6),(-15.4,-3.5,-10.4),(-15,2,-10.5),
                      (-12.6,6.7,-10.2),(-7.1,9.7,-10.3)],.25,"dark",
            [1.1,1.0,.82,.7,.35],"broken_remote_pressure_spar")
    organic("remote",[(16.8,-8,-10.1),(14.8,-2.8,-10.3),(15.7,2.6,-10.4),
                      (13.2,7.8,-10.5)],.22,"dark",[.8,1,.6,.35])
    b.plate("remote",[(-18,9),(-7.2,9),(-8.8,7.7),(-11.3,7.4),
                      (-12.2,6.3),(-15.2,5.7),(-17,2.3),(-18,2.8)],
            -10.5,.26,"membrane","remote_shed_pressure_lining")
    b.plate("remote",[(13.2,9),(18,9),(18,-5.2),(16.2,-4.3),
                      (15.7,-.3),(14.1,1.5),(15.2,4.8)],-10.3,.25,"dark")
    for i in range(5):
        organic("remote",[(-16.3+i*.31,6.8,-9.9),(-14.1+i*.23,3.3,-9.8),
                          (-14.6+i*.29,-1.2,-9.8),(-12.2+i*.23,-5.9,-9.9)],
                .025+.007*(i%2),"rust",name="abandoned_remote_capillary")
    b.brace("remote",(-18,3.7,-10.0),(-9.6,4.4,-10.1),.12,.23,"dark")
    b.box("remote",(-12.6,4.0,-9.8),(2.3,.26,.35),"iron",.025,.08)
    # An offset diaphragm survives in disconnected fragments rather than a clean ring.
    cx,cy=-3.0,1.3
    for outer,inner,start,end,z in [
        (9.6,9.12,1.64,2.91,-4.8),
        (9.6,9.10,3.34,4.39,-4.8),
        (9.25,8.99,.22,.63,-4.5),
        (8.85,8.68,1.88,3.07,-4.15),
        (8.85,8.68,3.61,4.34,-4.15),
    ]:
        b.ring("architecture",(cx,cy,z),outer,inner,.58,
               "verdigris" if outer>9 else "iron",64,start=start,end=end,
               name="fractured_pressure_diagram_arc")
    for a in [1.79,2.08,2.37,2.81,3.47,3.82,4.22,.29,.53]:
        radius=9.34 if a>1 else 9.1
        x,y=cx+radius*math.cos(a),cy+radius*math.sin(a)
        splint("architecture",(x,y,-3.92),.70,a+.08,"scar",.13,.12)
    b.plate("architecture",[(-18,9),(-13.7,8),(-13.1,5.8),(-14.0,4.5),
                            (-12.6,2.2),(-13.1,-.5),(-14.8,-2.2),
                            (-14.1,-4.9),(-18,-6.8)],-4.55,.5,"verdigris")
    b.plate("architecture",[(12.4,9),(17.7,9),(18,-7),(14.5,-6.6),
                            (13.7,-3.8),(14.8,-1),(13.4,1.8),(14.0,5.2)],
            -4.6,.48,"verdigris","scarred_service_buttress")
    # Later narrow repairs use a different alloy and no longer meet the old joints.
    b.box("architecture",(12.2,-.8,-4.1),(.22,10.0,.36),"iron",.035,.035)
    b.box("architecture",(13.0,4.8,-4.05),(2.1,.24,.37),"dark",.035,-.06)
    b.brace("architecture",(12.5,-4.9,-3.85),(14.1,-3.8,-3.85),.16,.25,"rust")
    for i in range(6):
        organic("architecture",[(14.0+i*.19,7,-3.9),(13.5+i*.17,3,-3.7),
                                 (14.0+i*.15,-1.9,-3.8),(13.7+i*.18,-6,-3.9)],
                .035+.006*(i%3),"dark",name="sealed_habitat_service_bundle")
    for i in range(4):
        organic("architecture",[(-16.0+i*.26,7,-3.9),(-13.7+i*.19,3.2,-3.8),
                                 (-14.2+i*.23,-2.2,-3.6),(-12.7+i*.12,-5.8,-3.7)],
                .05,"rust",name="crushed_pressure_feeder")
    scars("architecture",15.2,1.5,-4.32,3.6,11,22)
    scars("architecture",-15.4,2.2,-4.28,2.1,9,16)
    # Low reservoirs and a small local lamp anchor the actor's metre scale.
    b.catwalk("infrastructure",-5.8,-.6,rail=False)
    for x,h,r in [(-11.8,3.2,.67),(12.5,2.5,.54)]:
        b.cylinder("infrastructure",(x,-5.4+h/2,-.8),r,h,"verdigris",36,axis="Y")
        for yy in [-5.1,-5.4+h*.57,-5.65+h]:
            collar=b.ring("infrastructure",(x,yy,-.8),r+.065,r-.04,.14,"iron",32)
            collar.rotation_euler.x=PI/2
        organic("infrastructure",[(x+r,-4.8,-.3),(x+r+.5,-4.1,-.2),
                                   (x+r+.3,-3.3,-.4)],.085,"rust",[1,.8,.5])
        dead_meter("infrastructure",(x,-5.15+h*.7,.02),.48,lit=x<0)
    b.light_strip("infrastructure",(13.1,-2.8,-.02),(.05,.34),"quiet_cold")
    for x0,side in [(-14.7,1),(-12.8,1),(14.8,-1),(12.9,-1)]:
        for j in range(4):
            y0=-5.52+b.RNG.uniform(-.03,.03)
            height=b.RNG.uniform(.65,2.15)
            x=x0+b.RNG.uniform(-.4,.4)
            points=[(x,y0,-.27),(x+side*.18,y0+height*.35,-.15),
                    (x+side*.31,y0+height*.71,-.12),(x+side*.15,y0+height,-.05)]
            organic("infrastructure",points,.045,"membrane",[1,.85,.48,.10],"mineral_root_trunk")
            for k in [1,2]:
                p=points[k]
                organic("infrastructure",[p,(p[0]+side*.35,p[1]+.18,p[2]+.02),
                                          (p[0]+side*.72,p[1]+.25,p[2]+.04)],
                        .021,"old_ceramic",[1,.55,.1],"mineral_root_offshoot")
    # Sparse near fragments retain foreground occlusion without a black full-screen frame.
    organic("foreground",[(-17,-8,2.9),(-15.1,-4.3,2.8),(-16.2,.8,2.9),
                           (-14.8,5.9,2.75)],.34,"dark",[1.4,1,.7,.2])
    b.plate("foreground",[(-18,9),(-12.7,9),(-14.1,7.5),(-14.4,5.8),
                          (-15.2,4.9),(-15.7,2),(-18,.7)],3.0,.55,"dark")
    b.plate("foreground",[(15.3,9),(18,9),(18,-8.5),(16,-7.3),
                          (15.7,-2.8),(16.7,.3),(15.5,2.2),(16.1,5.4)],3.0,.6,"dark")
    organic("foreground",[(-17,8.1,3.1),(-11.2,6.6,3.0),(-4.4,7.7,3.0),
                           (3.0,9.2,3.1)],.075,"dark",[1,.8,.6,.4],"severed_near_habitat_feed")
    for j in range(4):
        organic("foreground",[(-16.5,3.8-j*.72,3.3),(-15.1,3.5-j*.8,3.3),
                               (-14.3,2.9-j*.83,3.2)],.028,"membrane",[1,.7,.15])


def vault():
    b.sky()
    # Ancient machinery is now an asymmetric load-bearing cradle around the vista.
    # No radial wheel, central light ring or repeated grid of illuminated buttons.
    organic("remote",[(-17,-8,-10.4),(-13,-4.4,-10.6),(-12.2,1.2,-10.4),
                      (-9,6.9,-10.3),(-3.1,10,-10.5)],.32,"dark",
            [1.2,1.0,.85,.6,.2],"remote_organ_cradle")
    organic("remote",[(18,-8,-10.4),(15,-3.7,-10.2),(16.2,2.1,-10.4),
                      (12.8,8.9,-10.6)],.25,"purple",[.65,.9,1,.3])
    b.plate("remote",[(-18,9),(-10.9,9),(-11.7,6.1),(-10.8,4.7),
                      (-12.5,1.3),(-13,-4.8),(-17,-8.9),(-18,-8.9)],
            -10.5,.3,"dark","shattered_lamellar_backing")
    for k in range(6):
        x=-14.8+k*.31
        organic("remote",[(x,8.8,-10.0),(x+1.6,5.3,-9.95),(x+.9,1.6,-10.1),
                           (x+2.2,-4.8,-10.0)],.028+.008*(k%2),"purple")
    # A heavy calcified yoke has split into unequal lobes, with a conspicuous fracture.
    organic("architecture",[(-15.3,-7.8,-4.8),(-12.5,-5,-4.5),(-12.2,-.7,-4.4),
                             (-10.8,3.9,-4.5),(-7.7,7.2,-4.7),(-4.7,8.8,-4.8)],
            .76,"old_ceramic",[1.15,1.0,.82,.94,.66,.22],"ancient_left_load_organ")
    organic("architecture",[(15.9,8.8,-4.8),(12.7,6.5,-4.6),(12.0,3.7,-4.5),
                             (13.6,.8,-4.3),(13.1,-2.8,-4.4),(15.0,-5.7,-4.6)],
            .55,"old_ceramic",[.35,.9,1.25,1.05,.64,.15],"separate_right_load_organ")
    # Spalled laminations around the yoke have irregular edges and different depths.
    b.plate("architecture",[(-16,8.8),(-12.9,8.1),(-11.8,6.0),(-12.7,4.9),
                            (-11.3,2.3),(-12.1,.8),(-12.9,-2.7),(-15.6,-4.1),
                            (-16.5,-1.9),(-15.3,1.6)],-4.3,.42,"purple","peeled_organ_lamella")
    b.plate("architecture",[(14.3,8.9),(17.8,8.9),(17.4,3.9),(16.4,2.8),
                            (17,-.4),(15.1,-2.2),(14.7,.7),(13.4,3.1)],
            -4.4,.5,"dark","broken_right_machine_shield")
    # Retrofitted load straps and narrow ceramic fragments are deliberately uneven.
    for center,length,angle in [
        ((-12.5,-4.4,-3.55),1.9,-.13),((-12.0,-1.6,-3.38),1.6,.17),
        ((-11.4,2.6,-3.42),1.8,.44),((-9.3,5.7,-3.53),1.5,.68),
        ((12.3,4.1,-3.5),1.4,-.18),((13.1,.4,-3.45),1.2,.25),
    ]:
        splint("architecture",center,length,angle,"iron",.19,.25)
    for points,radius in [
        ([(-12.3,-1,-3.7),(-9.4,.2,-3.6),(-8.6,2.9,-3.8)],.20),
        ([(-10.6,4.1,-3.8),(-7.7,5.5,-3.6),(-6.3,7.6,-3.7)],.17),
        ([(12.1,4.8,-3.9),(9.9,6.5,-3.7),(8.5,8.7,-3.8)],.22),
        ([(13.4,-1.6,-3.9),(10.9,-2.5,-3.7),(9.8,-4.6,-3.7)],.18),
    ]:
        organic("architecture",points,radius,"old_ceramic",[1,.75,.08],"fractured_nonradial_ligament")
    scars("architecture",-14.6,2.1,-4.05,2.1,10,24)
    scars("architecture",16.1,4.1,-4.08,1.7,7,15)
    # A later service conduit terminates blindly at the older shell.
    b.flange_pipe("architecture",(-15.0,-.5,-3.2),6.8,.14,"Y","rust",9)
    b.brace("architecture",(-15.1,-2.8,-3.0),(-12.5,-1.8,-3.0),.12,.2,"rust")
    # Clustered low instrumentation gives one readable human-scale repair epoch.
    b.catwalk("infrastructure",-5.8,-.4,rail=False)
    dead_meter("infrastructure",(-10.7,-3.7,-.15),.73,lit=True)
    dead_meter("infrastructure",(12.4,-2.5,-.12),.51,lit=False)
    b.light_strip("infrastructure",(11.9,3.8,-.08),(.28,.035),"quiet_cold")
    for i in range(8):
        phase=i*.24
        organic("infrastructure",[(-15.5+phase,8,-.8),(-12.5+phase,5.2,-.7),
                                   (-10.3+phase,1.8,-.6),(-11.4+phase,-1.7,-.5),
                                   (-10.6+phase,-4.6,-.4)],
                .024+.009*(i%3),"dark",name="later_failed_control_harness")
    for i in range(5):
        organic("infrastructure",[(16.5,5.7-i*.31,-.8),(14.4,3.8-i*.37,-.7),
                                   (14.0,-.4-i*.29,-.6),(12.9,-3.8-i*.10,-.45)],
                .03+.008*(i%2),"purple",name="mineral_embedded_service_harness")
    b.box("infrastructure",(10.6,-5.12,-.3),(4.0,.18,.65),"dark",.035,-.025)
    b.brace("infrastructure",(8.8,-5.1,-.25),(9.6,-4.2,-.25),.10,.15,"rust")
    b.box("infrastructure",(9.65,-4.15,-.25),(1.0,.13,.5),"rust",.025,.06)
    for j in range(7):
        x=-14.2+b.RNG.uniform(-.5,1.2)
        y=-5.5+j*.68
        organic("infrastructure",[(x,y,-.25),(x+.45,y+.15,-.1),(x+.8,y+.5,.0)],
                .035,"old_ceramic",[1,.48,.12],"stray_calcified_fibre")
    # Near shadows occupy the edges, with an asymmetrical suspended broken jaw.
    organic("foreground",[(-17,-8,2.9),(-15.5,-4.4,2.8),(-16.2,.8,2.9),
                           (-14.5,6.2,2.8),(-11.9,8.6,2.7)],.43,"dark",
            [1.2,1,.8,.55,.15],"near_fractured_cradle")
    b.plate("foreground",[(-18,9),(-13.2,9),(-14.4,7.2),(-14.8,5.3),
                          (-15.8,4.2),(-16.1,.5),(-18,-1.3)],3.1,.75,"dark")
    b.plate("foreground",[(16.7,9),(18.6,9),(18.6,-8.9),(16.3,-8.9),
                          (16.8,-4.2),(15.7,-1.5),(16.6,1.2),(15.8,4.4)],
            3.1,.66,"dark")
    organic("foreground",[(-17,8.6,3.2),(-12.3,7.3,3.2),(-7.8,8.0,3.1),
                           (-3.7,9.5,3.1)],.095,"dark",[1,.75,.6,.1],"severed_near_control_feed")
    for j in range(4):
        organic("foreground",[(-16.4,4.5-j*.8,3.4),(-14.8,4.1-j*.92,3.4),
                               (-14.0,3.5-j*.96,3.3)],.045,"old_ceramic",[1,.4,.05])


def reindex(target, manifest):
    entries=[]
    for path in sorted(target.iterdir()):
        if path.is_file() and path.name!="asset_index.json" and not path.name.endswith(".import"):
            entries.append({"path":path.name,"bytes":path.stat().st_size,
                            "sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
    index={"schema_version":1,"environment_id":manifest["environment_id"],"files":entries,
           "total_bytes":sum(item["bytes"] for item in entries),"rendered":True,
           "resolution_px":[b.SCENE.render.resolution_x,b.SCENE.render.resolution_y]}
    (target/"asset_index.json").write_text(json.dumps(index,indent=2)+"\n")


def emit_manifest(env_id, target, args, layer_records, elapsed):
    # All channels still come from the original exact camera/normal/depth exporter.
    for layer in layer_records:
        layer["emission_strength"] = 0 if layer["id"]=="astral" else (.65 if layer["id"]=="infrastructure" else .38)
    manifest = _original_emit_manifest(env_id,target,args,layer_records,elapsed)
    provenance=manifest["provenance"]
    provenance.update(
        recipe="res://art_source/refine_habitat_vault.py",
        recipe_revision=REFINEMENT_REVISION,
        recipe_sha256=REFINEMENT_SHA256,
        base_recipe={"path":"res://art_source/build_orbitals.py","sha256":BASE_SHA256,
                     "revision":"ES-FOUNDRY-002.3"},
        refinement={
            "intent":"Reduce repeated geometric screens and nonpurposeful lights; preserve layered depth and true authored auxiliary maps.",
            "prior_source_commit":"aa09c42ee20bba11c3610dd5d83288673b03835f",
            "prior_render_evidence_commit":"6967b6148d8f93e7a39e0bd6e6fc142c4469b4ce",
            "changes":"Broken offset pressure fragments and mineralized service clusters." if env_id=="pressure_habitat"
                      else "Asymmetric calcified cradle, broken lamellae and localized failed service harnesses; no luminous radial wheel.",
        })
    for source in provenance["source_assets"]:
        source["role"]="unlit painted remote radiance; no geometric auxiliary channels"
    manifest["lights"][0].update(color=[.78,.83,.73],energy=1.35,range_m=12)
    manifest["lights"][1].update(color=[.26,.44,.47],energy=.68,range_m=11)
    for region in manifest["fx_regions"]:
        if region["kind"]=="dust":
            region["intensity"]=.16
        if region["id"]=="air_quality":
            region.update(position_m=[11.3,-2.4,-.1],extent_m=[.75,.9,.25],intensity=.14)
        if region["id"]=="seal_leak":
            region.update(position_m=[13.1,-1.7,-.1],intensity=.26)
        if region["id"]=="unknown_reaction":
            region.update(position_m=[2.0,1.2,-2.2],extent_m=[1.1,1.4,.8],
                          intensity=.18,colour=[.24,.38,.36])
        if region["id"]=="residual_field":
            region.update(position_m=[2.0,1.2,-2.0],extent_m=[2.0,2.4,.8],intensity=.12)
    (target/"environment.json").write_text(json.dumps(manifest,indent=2)+"\n")
    reindex(target,manifest)
    return manifest


b.setup = setup
b.arguments = arguments
b.BUILDERS.update(pressure_habitat=habitat,biomechanical_vault=vault)
b.emit_manifest = emit_manifest
b.REVISION = REFINEMENT_REVISION
b.RECIPE_SHA256 = REFINEMENT_SHA256

if __name__ == "__main__":
    b.main()

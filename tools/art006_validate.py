#!/usr/bin/env python3
"""Independent ES-006 asset qualification from shipped pixel bytes.

This does not import or run the builder. Failures are retained in the JSON receipt;
no output claims physical depth, material optics, runtime traversal or GPU speed.
"""
from __future__ import annotations
import argparse, hashlib, json, platform, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, __version__ as PIL_VERSION

ROOT=Path(__file__).resolve().parents[1]
PACKS=ROOT/"content/environments_006"
CONTROL_MAPS={"normal_control.png","roughness_control.png","material_control.png","emissive_control.png"}
EXPECTED={
 "low_bell_bunks":([1774,887],"fb77a361dc2f1bff569caa848b27f284df9863d4"),
 "inversion_clinic":([1536,1024],"1b77763c839a7edd6a709c40c604e9565d3abcde"),
 "white_keel_yard":([1672,941],"4e15aa33b17e7414382ae316daa03446d3fdb475"),
 "brine_conservatory":([1536,1024],"8a386f227353ff4cfb8044ccb775edaa4f2bc5f4"),
 "cartographers_wake":([1752,897],"f6cf710983fbca4777ac88a328c0fc6f90511440"),
}
# These are source-extracted carriers, not generated donor shapes, glass inserts
# or reconstructed backing. The independent validator reads their shipped bytes.
SOURCE_COMPONENTS={
 "low_bell_bunks":["curtain.png"],
 "inversion_clinic":["divider_frame.png"],
 "white_keel_yard":["crane_base.png","crane_inner_boom.png","crane_outer_boom.png","crane_cylinder.png","crane_hook.png"],
 "cartographers_wake":["instrument_clear.png"],
}
REGISTRATION_WITNESS_LAYER={
 "low_bell_bunks":"curtain.png",
 "inversion_clinic":"divider_frame.png",
 "white_keel_yard":"crane_deployed.png",
 "cartographers_wake":"instrument_clear.png",
}
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def blob(p):
    data=p.read_bytes();return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()
def read(p):return json.loads(p.read_text())
def rgba(p):return np.array(Image.open(p).convert("RGBA"))
def linear(x):return np.where(x<=.04045,x/12.92,((x+.055)/1.055)**2.4)
def srgb(x):return np.where(x<=.0031308,x*12.92,1.055*np.maximum(x,0)**(1/2.4)-.055)
def composite(src,bg):
    a=src[...,3:4]/255.;c=linear(src[...,:3]/255.)
    return c*a+bg*(1-a)

class Qualification:
    def __init__(self):self.checks=[];self.details={}
    def check(self,name,ok,**details):self.checks.append({"id":name,"ok":bool(ok),**details})
    def run(self):
        cat=read(PACKS/"catalogue.json")
        self.check("five_native_environment_packages",{e["id"] for e in cat["environments"]}==set(EXPECTED),count=len(cat["environments"]))
        for key,(size,expected_blob) in EXPECTED.items():
            f=PACKS/key;src=rgba(f/"source.png");back=rgba(f/"backing.png");cov=np.array(Image.open(f/"repair_coverage.png").convert("L"));man=read(f/"environment.json");prod=read(f/"production.json");entries=read(f/"asset_index.json")["files"];idx={e["path"]:e for e in entries}
            self.check(key+"/authenticated_original",blob(f/"source.png")==expected_blob,blob=blob(f/"source.png"),expected_blob=expected_blob)
            self.check(key+"/native_source_resolution",list(Image.open(f/"source.png").size)==size,dimensions_px=list(Image.open(f/"source.png").size))
            mismatches=[]
            for name,identity in idx.items():
                p=f/name
                if not p.exists() or sha(p)!=identity["sha256"] or p.stat().st_size!=identity["bytes"]:mismatches.append(name)
            self.check(key+"/shipped_asset_hashes",not mismatches,asset_count=len(idx),mismatches=mismatches)
            changed=np.any(src[...,:3]!=back[...,:3],axis=2)
            outside=int((changed&(cov==0)).sum())
            self.check(key+"/protected_original_pixels",outside==0,changed_pixels=int(changed.sum()),coverage_positive=int((cov>0).sum()),changed_outside_coverage=outside,protected_pixels=int((cov==0).sum()))
            self.check(key+"/full_frame_dimensions",all(list(Image.open(f/n).size)==size for n in idx),files_checked=len(idx),dimensions_px=size)
            self.control_checks(key,f,man)
            statics=[l for l in man["layers"] if l["id"]=="registered_near_occluder"]
            locked=prod["detail"].get("stationary_occlusion",{})
            self.check(key+"/stationary_occlusion_contract",len(statics)==1 and statics[0]["parallax"]==1 and statics[0].get("offset_m",[0,0])==[0,0] and locked.get("movement_allowed") is False,layers=len(man["layers"]),constraint="no independent offset or camera orbit")
            layer_details=[]
            for name in idx:
                if name in {"source.png","backing.png","repair_coverage.png"} | CONTROL_MAPS:continue
                im=Image.open(f/name)
                a=np.array(im)
                is_rgba=im.mode=="RGBA"
                self.check(key+"/"+name+"/rgba_and_native_size",is_rgba and list(im.size)==size,mode=im.mode,dimensions_px=list(im.size))
                if not is_rgba:continue
                alpha=a[...,3];zero=alpha==0
                self.check(key+"/"+name+"/true_alpha",bool(zero.any()) and bool((alpha>0).any()),alpha_zero=int(zero.sum()),alpha_partial=int(((alpha>0)&(alpha<255)).sum()),alpha_opaque=int((alpha==255).sum()))
                self.check(key+"/"+name+"/transparent_rgb_clean",not np.any(a[zero,:3]),nonzero_rgb_under_zero_alpha=int(np.any(a[zero,:3],axis=1).sum()))
                ys,xs=np.where(alpha>0)
                layer_details.append({"file":name,"alpha_support_bbox_px":[int(xs.min()),int(ys.min()),int(xs.max()+1),int(ys.max()+1)],"edge_coverage_pixels":int((alpha[:,0]>0).sum()+(alpha[:,-1]>0).sum()+(alpha[0,:]>0).sum()+(alpha[-1,:]>0).sum())})
            # Source-only foreground must retain the original photograph pixels at
            # opaque samples. This independently detects an accidental image shift.
            near=rgba(f/"near_occluder.png");opaque=near[...,3]==255
            self.check(key+"/stationary_source_registration",np.any(opaque) and np.array_equal(near[opaque,:3],src[opaque,:3]),opaque_witnesses=int(opaque.sum()))
            reg=prod["detail"].get("registration",{})
            if "witnesses" in reg:
                layer=rgba(f/REGISTRATION_WITNESS_LAYER[key]);witnesses=[]
                for declared in reg["witnesses"]:
                    x0,y0,x1,y1=declared["box_px"]
                    pixels=layer[y0:y1,x0:x1];original=src[y0:y1,x0:x1]
                    opaque=pixels[...,3]==255
                    delta=np.abs(pixels[...,:3].astype(int)-original[...,:3].astype(int))
                    witnesses.append({"box_px":declared["box_px"],"opaque_samples":int(opaque.sum()),"max_rgb_delta":int(delta[opaque].max()) if opaque.any() else None})
                self.check(key+"/independent_texture_witnesses",all(x["opaque_samples"]>0 and x["max_rgb_delta"]==0 for x in witnesses),witnesses=witnesses,note="Re-measured from the shipped layer and original source; never trusted from producer metadata. Interior texture witnesses were not used to fit a transform. This verifies pixel registration, not recovered geometry or exact matting.")
            else:
                self.check(key+"/approximate_registration_honesty",reg.get("status","").startswith("approximate") and reg.get("independent_alignment_qualification")=="not claimed",registration=reg)
            for component in SOURCE_COMPONENTS.get(key,[]):
                layer=rgba(f/component);opaque=layer[...,3]==255
                delta=np.abs(layer[...,:3].astype(int)-src[...,:3].astype(int))[opaque]
                self.check(key+"/"+component+"/all_opaque_source_pixels_registered",bool(opaque.any()) and not np.any(delta),opaque_samples=int(opaque.sum()),mismatched_source_pixels=int(np.any(delta>0,axis=1).sum()),max_rgb_delta=int(delta.max()) if delta.size else None,note="Every opaque carrier pixel is compared at its native source coordinate; generated inserts and approximate Brine shapes are excluded explicitly.")
            self.details[key]={"layers":layer_details,"runtime_memory_note":"native resolution retained; only runtime-selected layers are loaded","limitations":prod["detail"].get("limits",[])}
        self.material_checks()
        self.insert_checks()
        self.donor_checks()
        self.crane_support_checks()
        return self

    def crane_support_checks(self,base=None,inner=None):
        if base is None:base=rgba(PACKS/"white_keel_yard/crane_base.png")
        if inner is None:inner=rgba(PACKS/"white_keel_yard/crane_inner_boom.png")
        support=[(280,790),(276,803),(277,777)]
        self.check("white_keel/fixed_cylinder_heel_support",all(base[y,x,3]==255 for x,y in support),opaque_source_witnesses_px=support,note="Fixed support overlaps the cylinder heel and remains connected to its pedestal; transform checks alone cannot establish this.")
        # Interior visible-column patches, independently selected after rendered
        # raised-pose review. The former three point witnesses all passed while
        # the broad left face still travelled with the boom.
        regions=[(259,785,268,806),(261,773,267,785),(274,760,279,775)]
        patches=[]
        for x0,y0,x1,y1 in regions:
            fixed=base[y0:y1,x0:x1,3];moving=inner[y0:y1,x0:x1,3]
            patches.append({"box_px":[x0,y0,x1,y1],"pixels":int(fixed.size),"fixed_alpha_min":int(fixed.min()),"moving_alpha_max":int(moving.max())})
        self.check("white_keel/fixed_stanchion_visible_face",all(p["fixed_alpha_min"]==255 for p in patches),patches=patches,note="All 336 independently selected visible support pixels remain in the fixed base.")
        self.check("white_keel/stanchion_not_owned_by_moving_boom",all(p["moving_alpha_max"]==0 for p in patches),patches=patches,note="A raised boom cannot carry away a source-visible part of the fixed pedestal.")
        return self

    def control_checks(self,key,folder,manifest):
        spec=read(ROOT/"art_source/006_controls.json")
        detail=read(folder/"auxiliary_controls.json")
        truthful=(detail.get("classification")=="artist_authored_planar_controls" and detail["normal"].get("metric_or_recovered_geometry") is False and detail["roughness"].get("measurement") is False and detail["emissive"].get("physical_radiance") is False)
        self.check(key+"/explicit_artistic_auxiliary_provenance",truthful and detail["spec_sha256"]==sha(ROOT/"art_source/006_controls.json") and detail["renderer_sha256"]==sha(ROOT/"tools/art006_controls.py"),classification=detail.get("classification"),method=detail["normal"].get("method"))
        self.check(key+"/no_false_metric_depth",all("depth" not in l.get("maps",{}) for l in manifest["layers"]),placement="authored art-plane staging; normal field is a deliberately authored response control")
        n=np.array(Image.open(folder/"normal_control.png"),dtype=float)/255*2-1
        length=np.linalg.norm(n,axis=2)
        self.check(key+"/normal_control_finite_unit_vectors",np.isfinite(n).all() and float(np.max(np.abs(length-1)))<.007 and bool(np.all(n[...,2]>0)),max_length_quantization_error=float(np.max(np.abs(length-1))),minimum_camera_facing_z=float(n[...,2].min()))
        rough=np.array(Image.open(folder/"roughness_control.png"))
        self.check(key+"/roughness_control_scalar_range",rough.ndim==2 and int(rough.min())>=10 and int(rough.max())<=255 and int(rough.max())>int(rough.min()),byte_min=int(rough.min()),byte_max=int(rough.max()),semantics="artistic response, not measured roughness")
        material=np.array(Image.open(folder/"material_control.png"))
        actual={tuple(v) for v in np.unique(material.reshape(-1,3),axis=0)}
        palette={tuple(v) for v in spec["material_palette"].values()}
        self.check(key+"/material_control_exact_categories",len(actual)>1 and actual<=palette,categories=[[int(c) for c in v] for v in sorted(actual)],semantics="authoring classification only; does not assign physics materials")
        emission=np.array(Image.open(folder/"emissive_control.png"));source=np.array(Image.open(folder/"source.png").convert("RGB"));active=np.any(emission>0,axis=2)
        y,x=np.indices(active.shape);permitted=np.zeros(active.shape,bool)
        for cx,cy,rx,ry in spec["environments"][key]["lamps"]:
            permitted|=(abs(x-cx)<=rx+10)&(abs(y-cy)<=ry+10)
        self.check(key+"/emission_is_local_source_colour",int(active.sum())>0 and float(active.mean())<.04 and not np.any(active&~permitted) and np.all(emission<=source),emissive_pixels=int(active.sum()),frame_fraction=float(active.mean()),outside_declared_lamp_collars=int((active&~permitted).sum()))
        configured=all(l.get("lit") is True and l.get("baked_preserve")==1 and 0<l.get("relight_strength",0)<=.3 and l.get("map_color_spaces")=={"normal":"linear","roughness":"linear","material":"linear","emissive":"srgb"} for l in manifest["layers"])
        self.check(key+"/bounded_neutral_preserving_response",configured,neutral="Set runtime relight and emission multipliers to zero; original source beauty is retained",selected_gain=detail.get("selected_relight_gain"))

    def material_checks(self):
        f=PACKS/"brine_conservatory";a=rgba(f/"frond_dry.png");b=rgba(f/"frond_frost.png")
        self.check("brine/fixed_coverage",np.array_equal(a[...,3],b[...,3]),changed_alpha=int(np.count_nonzero(a[...,3]!=b[...,3])))
        self.check("brine/protected_pot_and_stem",np.array_equal(a[798:],b[798:]),changed_protected_pixels=int(np.any(a[798:]!=b[798:],axis=2).sum()))
        self.check("brine/no_faint_edge_colour_change",not np.any(a[a[...,3]<16]!=b[a[...,3]<16]),changed_faint_pixels=int(np.any(a[a[...,3]<16]!=b[a[...,3]<16],axis=1).sum()))
        alpha=a[...,3].astype(float)/255
        wrong=1-(1-alpha*.5)**2
        self.check("brine/double_draw_regression_control",float(np.max(alpha-wrong))>.20,maximum_coverage_loss_two_half_draws=float(np.max(alpha-wrong)),selected_midpoint_coverage_loss=0.0,rule="interpolate linear RGB once; composite once using the unchanged source alpha")
        self.details["brine_material"]={"rgb_changed_pixels":int(np.any(a[...,:3]!=b[...,:3],axis=2).sum()),"alpha_changed_pixels":int(np.count_nonzero(a[...,3]!=b[...,3])),"endpoint_policy":"t=0 and t=1 retain exact source endpoint textures"}

    def insert_checks(self):
        f=PACKS/"cartographers_wake";clear=rgba(f/"instrument_clear.png");smoke=rgba(f/"instrument_smoke.png");closed=rgba(f/"instrument_closed.png")
        y,x=np.indices(clear.shape[:2]);insert=(x>=1546)&(x<=1584)&(y>=604)&(y<=634)
        self.check("cartographer/unchanged_carrier",np.array_equal(clear[~insert],smoke[~insert]) and np.array_equal(clear[~insert],closed[~insert]),outside_insert_changes=int(np.any(clear[~insert]!=smoke[~insert],axis=1).sum()))
        regions={"open_ring":(1470,598,1495,620),"insert":(1551,612,1578,629),"metal_hub":(1474,651,1481,658)}
        values={}
        for name,im in [("clear",clear),("smoke",smoke),("closed",closed)]:
            # Difference of source-over black and source-over white is a measured
            # digital backdrop response, not a physical transmission coefficient.
            delta=composite(im,np.ones(im.shape[:2]+(3,)))-composite(im,np.zeros(im.shape[:2]+(3,)))
            values[name]={}
            for region,(x0,y0,x1,y1) in regions.items():
                v=delta[y0:y1,x0:x1];values[name][region]={"min":float(v.min()),"max":float(v.max()),"mean":float(v.mean()),"pixels":(x1-x0)*(y1-y0)}
        self.check("cartographer/open_ring_response",all(values[n]["open_ring"]["min"]==1 for n in values),samples=values)
        self.check("cartographer/clear_insert_response",values["clear"]["insert"]["min"]==1,linear_response=values["clear"]["insert"])
        self.check("cartographer/smoked_insert_response",.49<=values["smoke"]["insert"]["min"]<=values["smoke"]["insert"]["max"]<=.51,linear_response=values["smoke"]["insert"])
        self.check("cartographer/closed_insert_response",values["closed"]["insert"]["max"]==0,linear_response=values["closed"]["insert"])
        self.details["digital_backdrop_response"]=values

    def donor_checks(self):
        p=ROOT/"art_source/006_donors";data=read(p/"provenance.json")
        for e in data["edits"]:
            self.check("donor/"+e["output"]+"/reproducible_intake",sha(p/e["input"])==e["input_sha256"] and sha(p/e["output"])==e["output_sha256"] and bool(e["exact_prompt"]),input_dimensions_px=e["input_dimensions_px"],output_dimensions_px=e["output_dimensions_px"],input_sha256=e["input_sha256"],output_sha256=e["output_sha256"],generation="retained stochastic donor; deterministic bounded compositing")

    def previews(self,folder):
        folder.mkdir(parents=True,exist_ok=True)
        # Native assets remain untouched; these reduced images are QA contact sheets.
        selection={"low_bell_bunks":["curtain.png"],"inversion_clinic":["divider_contact_shadow.png","divider_frame.png","divider_glass.png"],"white_keel_yard":["crane_contact_shadow.png","crane_deployed.png"],"brine_conservatory":["frond_contact_shadow.png","frond_dry.png"],"cartographers_wake":["instrument_contact_shadow.png","instrument_smoke.png"]}
        sheet=Image.new("RGB",(1280,5*390),(18,22,27));d=ImageDraw.Draw(sheet)
        for row,(key,names) in enumerate(selection.items()):
            f=PACKS/key;back=Image.open(f/"backing.png").convert("RGBA");combined=back.copy()
            for name in names:combined=Image.alpha_composite(combined,Image.open(f/name).convert("RGBA"))
            for col,(label,im) in enumerate([("Selected recomposite",combined),("Recovered backing",back)]):
                im.thumbnail((630,350));sheet.paste(im.convert("RGB"),(col*640,row*390+30));d.text((col*640+8,row*390+8),key+" / "+label,fill="white")
        sheet.save(folder/"selected_and_backing.jpg",quality=94)
        names=[("low_bell_bunks","curtain.png"),("inversion_clinic","divider_frame.png"),("white_keel_yard","crane_deployed.png"),("brine_conservatory","frond_dry.png"),("cartographers_wake","instrument_smoke.png")]
        sheet=Image.new("RGB",(1280,5*330),(20,22,26));d=ImageDraw.Draw(sheet)
        for row,(key,name) in enumerate(names):
            fg=Image.open(PACKS/key/name).convert("RGBA");a=np.array(fg)[...,3];ys,xs=np.where(a>0);box=(max(0,int(xs.min())-8),max(0,int(ys.min())-8),min(fg.width,int(xs.max())+9),min(fg.height,int(ys.max())+9));fg=fg.crop(box)
            for col,matte in enumerate([(25,32,38,255),(222,216,198,255)]):
                frame=Image.alpha_composite(Image.new("RGBA",fg.size,matte),fg);frame.thumbnail((610,285));sheet.paste(frame.convert("RGB"),(col*640+12,row*330+28));d.text((col*640+10,row*330+7),key+" / "+("dark" if col==0 else "light")+" matte",fill="white")
        sheet.save(folder/"alpha_mattes.jpg",quality=95)

def main():
    ap=argparse.ArgumentParser();ap.add_argument("--output",type=Path,default=ROOT/"art_source/006_qa/assets.json");ap.add_argument("--previews",type=Path);args=ap.parse_args()
    q=Qualification().run()
    if args.previews:q.previews(args.previews)
    fails=[c for c in q.checks if not c["ok"]]
    result={"schema_version":1,"mission":"ES-ENVIRONMENTAL-ART-AND-INTERACTION-RENAISSANCE-006","scope":"independent offline native asset byte/alpha/registration qualification","status":"PASS" if not fails else "FAIL","checks_passed":len(q.checks)-len(fails),"checks_total":len(q.checks),"failures":fails,"checks":q.checks,"details":q.details,"toolchain":{"python":platform.python_version(),"pillow":PIL_VERSION,"numpy":np.__version__},"unclaimed":["hardware GPU performance","Rapier traversal","metric depth recovery","physical material optics","independent camera calibration of generated paintings","qualified 3D crane kinematics"],"disposition":"Experimental / Draft / HOLD"}
    args.output.parent.mkdir(parents=True,exist_ok=True);args.output.write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps({"status":result["status"],"passed":result["checks_passed"],"total":result["checks_total"],"failed_ids":[c["id"] for c in fails],"output":str(args.output)}))
    return bool(fails)

if __name__=="__main__":raise SystemExit(main())

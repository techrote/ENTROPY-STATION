#!/usr/bin/env python3
"""Render declared artistic response controls; never infer geometry from RGB."""
from __future__ import annotations
import argparse, hashlib, json
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFilter

ROOT=Path(__file__).resolve().parents[1]
SPEC_PATH=ROOT/"art_source/006_controls.json"

def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def mask(size,region):
    m=Image.new("L",size);d=ImageDraw.Draw(m)
    if "polygon" in region:d.polygon([tuple(v) for v in region["polygon"]],fill=255)
    if "ellipse" in region:d.ellipse(tuple(region["ellipse"]),fill=255)
    return m

def build_controls(key,folder):
    all_specs=json.loads(SPEC_PATH.read_text());spec=all_specs["environments"][key];palette=all_specs["material_palette"]
    source=Image.open(folder/"source.png").convert("RGB");w,h=source.size
    base=spec["default"];normal=np.zeros((h,w,3),np.float32);normal[:]=np.array(base["normal"])/np.linalg.norm(base["normal"])
    rough=np.full((h,w),base["roughness"],np.float32);material=np.empty((h,w,3),np.uint8);material[:]=palette[base["material"]]
    for region in spec["regions"]:
        hard=mask(source.size,region);soft=hard.filter(ImageFilter.GaussianBlur(region.get("feather_px",0)))
        blend=np.array(soft,dtype=np.float32)/255
        n=np.array(region["normal"],np.float32);n/=np.linalg.norm(n)
        normal=normal*(1-blend[...,None])+n*blend[...,None]
        rough=rough*(1-blend)+float(region["roughness"])*blend
        material[np.array(hard)>=128]=palette[region["material"]]
    normal/=np.maximum(np.linalg.norm(normal,axis=2,keepdims=True),1e-8)
    normal_bytes=np.rint(np.clip(normal*.5+.5,0,1)*255).astype(np.uint8)
    Image.fromarray(normal_bytes).save(folder/"normal_control.png",optimize=True)
    Image.fromarray(np.rint(rough*255).astype(np.uint8)).save(folder/"roughness_control.png",optimize=True)
    Image.fromarray(material).save(folder/"material_control.png",optimize=True)
    lamp=Image.new("L",source.size);d=ImageDraw.Draw(lamp)
    for x,y,rx,ry in spec["lamps"]:d.ellipse((x-rx,y-ry,x+rx,y+ry),fill=255)
    lamp=lamp.filter(ImageFilter.GaussianBlur(2))
    field=np.array(lamp,dtype=np.float32)/255
    # Source-colour lamp masks are artistic additive emission controls. They do
    # not remove baked lights or claim radiometrically recovered HDR emission.
    emission=np.rint(np.array(source,dtype=np.float32)*field[...,None]).astype(np.uint8)
    Image.fromarray(emission).save(folder/"emissive_control.png",optimize=True)
    spec_identity=sha(SPEC_PATH)
    return {"classification":"artist_authored_planar_controls","spec":"res://art_source/006_controls.json","spec_sha256":spec_identity,"renderer":"res://tools/art006_controls.py","renderer_sha256":sha(__file__),"native_dimensions_px":[w,h],"normal":{"classification":"artist_authored_planar_control","space":all_specs["normal_space"],"method":"explicit broad-region unit vectors with softened boundaries; not extracted from source RGB","metric_or_recovered_geometry":False},"roughness":{"classification":"artistic_response_control","measurement":False,"range":[float(rough.min()),float(rough.max())]},"material":{"classification":"authored_categorical_regions","rgb_palette":palette,"use":"authoring/debug classifications; no automatic collision or physical-material assignment"},"emissive":{"classification":"source_registered_artistic_lamp_mask","nonzero_pixels":int(np.any(emission>0,axis=2).sum()),"physical_radiance":False},"neutral_reference":{"source_beauty_bytes_changed":False,"baked_preserve":1.0,"runtime_relight_multiplier":0.0,"runtime_emission_multiplier":0.0},"selected_relight_gain":spec["relight_gain"]}

def main():
    ap=argparse.ArgumentParser();ap.add_argument("--only",nargs="*");args=ap.parse_args()
    all_specs=json.loads(SPEC_PATH.read_text())
    for key in args.only or all_specs["environments"]:
        folder=ROOT/"content/environments_006"/key
        detail=build_controls(key,folder)
        (folder/"auxiliary_controls.json").write_text(json.dumps(detail,indent=2)+"\n")
        print(key,"artist control maps built at",detail["native_dimensions_px"])

if __name__=="__main__":main()

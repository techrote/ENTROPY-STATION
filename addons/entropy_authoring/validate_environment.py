#!/usr/bin/env python3
"""Validate ES v1/v2 environment packages without starting Godot or Blender.

Paths are res:// project-relative; traversal, encoded paths, external URLs and
symlink escapes are rejected. The validator reads headers before decoding assets.
Python standard library only. JSON Schema is supplied separately for editors.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import sys
import xml.etree.ElementTree as ET

MAX_MANIFEST_BYTES = 2 * 1024 * 1024
MAX_ASSET_BYTES = 128 * 1024 * 1024
MAX_DIMENSION = 8192
MAX_LAYER_COUNT = 96
ALPHA_MODES = {"opaque", "cutout", "blend"}
PROJECTIONS = {"side", "oblique", "perspective"}
MAPS = {"normal", "depth", "emissive", "roughness", "material", "ao"}
FX_KINDS = {"sparks", "arc", "steam", "smoke", "thruster", "plasma", "debris",
            "hologram", "distortion", "dust", "light_pulse"}
ROOT_KEYS = {"schema_version","environment_id","projection","extent_m","layers","colliders","anchors",
             "title","description","camera","lights","fx_regions","connections","traversal","provenance"}
LAYER_KEYS = {"id","depth_m","order","albedo","alpha_mode","parallax","maps","dimensions_px",
              "color_space","surface_kind","normal_space","alpha_cutoff","offset_m","extent_m",
              "normal_strength","emission_strength","roughness","lit","depth_encoding","depth_subdivisions",
              "map_color_spaces","baked_preserve","relight_strength"}

def is_number(value):
    return isinstance(value, (int,float)) and not isinstance(value, bool) and math.isfinite(value)

def vector(value, size, positive=False):
    return (isinstance(value,list) and len(value)==size
            and all(is_number(x) and (not positive or x>0) for x in value))

def safe_asset(project, path):
    """Return contained resolved path, or raise ValueError before any file read."""
    if not isinstance(path,str) or not path.startswith("res://"):
        raise ValueError("must begin res://")
    tail=path[6:]
    if (not tail or any(x in tail for x in ("\\","%","?","#",":","\x00"))
            or any(ord(c)<32 for c in tail)):
        raise ValueError("encoded, external or control-character path")
    parts=tail.split("/")
    if any(not part or part.startswith(".") for part in parts):
        raise ValueError("empty, hidden or dot traversal path component")
    root=Path(project).resolve()
    resolved=(root/tail).resolve()
    if not resolved.is_relative_to(root):
        raise ValueError("symlink escapes project root")
    return resolved

def exr_header(data):
    """Bounded header inspection for ordinary single-part scanline OpenEXR."""
    if len(data) < 8 or data[:4] != b"\x76\x2f\x31\x01":
        raise ValueError("invalid OpenEXR signature")
    version = struct.unpack_from("<I", data, 4)[0]
    if version & ~0x400 != 2:
        raise ValueError("curate ordinary single-part scanline EXR; deep/tiled/multipart unsupported")
    offset = 8
    attributes = {}
    def string(at):
        end = data.find(b"\0", at, min(len(data), at + 256))
        if end < 0:
            raise ValueError("EXR header string exceeds bounded size")
        return data[at:end], end + 1
    while offset < len(data):
        name, offset = string(offset)
        if not name:
            break
        kind, offset = string(offset)
        if offset + 4 > len(data):
            raise ValueError("truncated EXR header length")
        length = struct.unpack_from("<I", data, offset)[0]
        offset += 4
        if length > 65536 or offset + length > len(data):
            raise ValueError("EXR header exceeds 64 KiB inspection limit")
        if name in attributes:
            raise ValueError("duplicate EXR header attribute")
        attributes[name] = (kind, data[offset:offset + length])
        offset += length
    else:
        raise ValueError("unterminated EXR header")
    kind, window = attributes.get(b"dataWindow", (None, b""))
    if kind != b"box2i" or len(window) != 16:
        raise ValueError("EXR requires a dataWindow box2i")
    xmin, ymin, xmax, ymax = struct.unpack("<iiii", window)
    width, height = xmax - xmin + 1, ymax - ymin + 1
    if not 1 <= width <= MAX_DIMENSION or not 1 <= height <= MAX_DIMENSION:
        raise ValueError("EXR dataWindow dimensions outside 1..8192")
    kind, channels = attributes.get(b"channels", (None, b""))
    if kind != b"chlist" or not channels or channels[-1] != 0:
        raise ValueError("EXR requires a terminated channel list")
    names = set()
    at = 0
    while at < len(channels) - 1:
        end = channels.find(b"\0", at)
        if end < 0 or end == at or end + 17 > len(channels):
            raise ValueError("truncated EXR channel declaration")
        name = channels[at:end]
        pixel_type, linear, xsample, ysample = struct.unpack_from("<iB3xii", channels, end + 1)
        if pixel_type not in (0, 1, 2) or linear not in (0, 1) or xsample != 1 or ysample != 1:
            raise ValueError("unsupported EXR channel type or subsampling")
        names.add(name)
        at = end + 17
    if not names or not names <= {b"R", b"G", b"B", b"A", b"Y"}:
        raise ValueError("runtime EXR requires ordinary R/G/B/A or Y channels")
    return width, height, b"A" in names

def image_header(path):
    """Return (width,height,alpha) for PNG, EXR, SVG, JPEG and WebP headers."""
    if path.stat().st_size>MAX_ASSET_BYTES:
        raise ValueError(f"asset exceeds {MAX_ASSET_BYTES} bytes")
    with path.open("rb") as f:
        data=f.read(65536)
    suffix=path.suffix.lower()
    if data[:4] == b"\x76\x2f\x31\x01":
        return exr_header(data)
    if data[:8]==b"\x89PNG\r\n\x1a\n":
        if len(data)<33 or data[12:16]!=b"IHDR":
            raise ValueError("truncated PNG IHDR")
        width,height,depth,colour=struct.unpack(">IIBB",data[16:26])
        if width<1 or height<1 or depth not in {1,2,4,8,16}:
            raise ValueError("invalid PNG dimensions or depth")
        return width,height,colour in {4,6} or b"tRNS" in data
    if suffix==".svg":
        if b"<!ENTITY" in data or b"<!DOCTYPE" in data:
            raise ValueError("SVG declarations/entities are not accepted")
        root=ET.fromstring(data.decode("utf-8"))
        for element in root.iter():
            if element.tag.rsplit("}",1)[-1] in {"script","foreignObject"}:
                raise ValueError("active SVG elements are not accepted")
            for key,value in element.attrib.items():
                if key.lower().startswith("on") or (key.rsplit("}",1)[-1]=="href" and not value.startswith("#")):
                    raise ValueError("SVG external references or handlers are not accepted")
        def dim(value):
            match=re.fullmatch(r"([0-9]+(?:\.[0-9]+)?)(?:px)?",value or "")
            return float(match.group(1)) if match else 0
        width,height=dim(root.get("width")),dim(root.get("height"))
        if not width or not height:
            view=[float(x) for x in re.split(r"[, ]+",root.get("viewBox","").strip()) if x]
            if len(view)==4:
                width,height=view[2:4]
        if width<=0 or height<=0:
            raise ValueError("SVG requires pixel dimensions or viewBox")
        return round(width),round(height),True
    if data[:2]==b"\xff\xd8":
        offset=2
        while offset+9<len(data):
            if data[offset]!=0xff:
                offset+=1;continue
            marker=data[offset+1]
            offset+=2
            if marker in {0xd8,0xd9}:
                continue
            length=int.from_bytes(data[offset:offset+2],"big")
            if marker in {0xc0,0xc1,0xc2,0xc3,0xc5,0xc6,0xc7,0xc9,0xca,0xcb,0xcd,0xce,0xcf}:
                return int.from_bytes(data[offset+5:offset+7],"big"),int.from_bytes(data[offset+3:offset+5],"big"),False
            if length<2:
                break
            offset+=length
        raise ValueError("JPEG size marker missing from bounded header")
    if data[:4]==b"RIFF" and data[8:12]==b"WEBP":
        kind=data[12:16]
        if kind==b"VP8X":
            return int.from_bytes(data[24:27],"little")+1,int.from_bytes(data[27:30],"little")+1,bool(data[20]&16)
        if kind==b"VP8L":
            value=int.from_bytes(data[21:25],"little")
            return (value&0x3fff)+1,((value>>14)&0x3fff)+1,bool(value&(1<<28))
        if kind==b"VP8 ":
            return int.from_bytes(data[26:28],"little")&0x3fff,int.from_bytes(data[28:30],"little")&0x3fff,False
    raise ValueError("unsupported image header; curate PNG, scanline EXR, WebP, JPEG or safe SVG for runtime")

def file_sha256(path):
    digest=hashlib.sha256()
    with Path(path).open("rb") as source:
        for block in iter(lambda:source.read(1024*1024),b""):
            digest.update(block)
    return digest.hexdigest()

def validate_manifest(manifest, project, check_files=True):
    errors=[];warnings=[];assets={};total_pixels=0
    def error(path,message): errors.append(f"{path}: {message}")
    def warning(path,message): warnings.append(f"{path}: {message}")
    def required(obj,keys,path):
        for key in keys:
            if key not in obj: error(path+"."+key,"required field is missing")
    def unknown(obj,allowed,path):
        for key in set(obj)-allowed: error(path+"."+key,"unknown field (check version or spelling)")
    def number(obj,key,path,lo=None,hi=None,default=None,integer=False):
        if key not in obj and default is None: return
        value=obj.get(key,default)
        if not is_number(value) or (integer and not isinstance(value,int)):
            error(path+"."+key,"expected finite "+("integer" if integer else "number"));return
        if (lo is not None and value<lo) or (hi is not None and value>hi):
            error(path+"."+key,f"outside supported range {lo}..{hi}")
    def asset(path,label,expect_image=False):
        nonlocal total_pixels
        try: disk=safe_asset(project,path)
        except (ValueError,TypeError,OSError) as ex: error(label,str(ex));return None
        if not check_files: return None
        if not disk.is_file(): error(label,"asset does not exist: "+str(path));return None
        if disk.stat().st_size>MAX_ASSET_BYTES: error(label,"asset exceeds 128 MiB limit");return None
        if path not in assets:
            record={"path":path,"bytes":disk.stat().st_size}
            if expect_image:
                try:
                    w,h,alpha=image_header(disk)
                    if max(w,h)>MAX_DIMENSION: error(label,"dimension exceeds 8192 pixels")
                    record.update(width=w,height=h,has_alpha=alpha)
                    total_pixels+=w*h
                except (ValueError,ET.ParseError,OSError,UnicodeError) as ex:
                    error(label,str(ex))
            assets[path]=record
        return assets[path]
    if not isinstance(manifest,dict):
        return {"ok":False,"errors":["root: expected JSON object"],"warnings":[],"assets":[],"estimated_rgba_mip_bytes":0}
    required(manifest,{"schema_version","environment_id","projection","extent_m","layers","colliders","anchors"},"root")
    unknown(manifest,ROOT_KEYS,"root")
    version=manifest.get("schema_version")
    if not isinstance(version,int) or isinstance(version,bool) or version not in (1,2): error("schema_version","supported versions are 1 and 2")
    if not isinstance(manifest.get("environment_id"),str) or not manifest.get("environment_id","").strip(): error("environment_id","nonempty stable string required")
    for key in ["title","description"]:
        if key in manifest and (not isinstance(manifest[key],str) or len(manifest[key])>8192): error(key,"text up to 8192 characters required")
    if manifest.get("projection") not in tuple(PROJECTIONS): error("projection","use side, oblique or perspective")
    if not vector(manifest.get("extent_m"),2,positive=True): error("extent_m","two positive finite metres required")
    if version==2 and not isinstance(manifest.get("provenance"),dict): error("provenance","v2 requires source/provenance object")
    layers=manifest.get("layers",[])
    if not isinstance(layers,list) or not 1<=len(layers)<=MAX_LAYER_COUNT:
        error("layers",f"array of 1..{MAX_LAYER_COUNT} layers required");layers=[]
    seen=set()
    for i,layer in enumerate(layers):
        at=f"layers[{i}]"
        if not isinstance(layer,dict): error(at,"expected object");continue
        required(layer,{"id","depth_m","order","albedo","alpha_mode","parallax"},at)
        unknown(layer,LAYER_KEYS,at)
        ident=layer.get("id")
        if not isinstance(ident,str) or not ident.strip(): error(at+".id","nonempty string required")
        elif ident in seen: error(at+".id","duplicate layer ID")
        else: seen.add(ident)
        number(layer,"depth_m",at,-100000,100000)
        number(layer,"order",at,-100000,100000,integer=True)
        number(layer,"parallax",at,0,8)
        number(layer,"alpha_cutoff",at,0,1)
        number(layer,"normal_strength",at,0,4)
        number(layer,"emission_strength",at,0,64)
        number(layer,"roughness",at,0,1)
        number(layer,"baked_preserve",at,0,1)
        number(layer,"relight_strength",at,0,4)
        number(layer,"depth_subdivisions",at,1,256,integer=True)
        if layer.get("alpha_mode") not in tuple(ALPHA_MODES): error(at+".alpha_mode","use opaque, cutout or blend")
        if "lit" in layer and not isinstance(layer["lit"],bool): error(at+".lit","expected boolean")
        if "offset_m" in layer and not vector(layer["offset_m"],2): error(at+".offset_m","two finite metre coordinates required")
        if "extent_m" in layer and not vector(layer["extent_m"],2,True): error(at+".extent_m","two positive finite metre dimensions required")
        if layer.get("color_space","srgb")!="srgb": error(at+".color_space","colour source must be tagged srgb")
        if layer.get("normal_space","camera_opengl") not in ("camera_opengl","tangent_opengl"): error(at+".normal_space","unsupported normal convention")
        if layer.get("surface_kind","albedo") not in ("albedo","baked_lit_color"): error(at+".surface_kind","must distinguish albedo from baked_lit_color")
        dims=layer.get("dimensions_px")
        if dims is not None and (not isinstance(dims,list) or len(dims)!=2 or any(not isinstance(x,int) or isinstance(x,bool) or not 1<=x<=MAX_DIMENSION for x in dims)):
            error(at+".dimensions_px","two integer dimensions within 1..8192 required")
        if version==2 and dims is None: error(at+".dimensions_px","v2 requires authored asset dimensions")
        colour=asset(layer.get("albedo"),at+".albedo",True)
        if colour and "width" in colour:
            actual=[colour["width"],colour["height"]]
            if dims is not None and dims!=actual: error(at+".dimensions_px",f"declared {dims}, actual {actual}")
            if layer.get("alpha_mode")!="opaque" and not colour.get("has_alpha"): error(at+".albedo","cutout/blend requires an alpha channel")
        maps=layer.get("maps",{})
        if not isinstance(maps,dict): error(at+".maps","expected object");maps={}
        for key,path in maps.items():
            if key not in MAPS: error(at+".maps."+key,"unknown auxiliary channel");continue
            record=asset(path,at+".maps."+key,True)
            if colour and record and "width" in colour and "width" in record and (colour["width"],colour["height"])!=(record["width"],record["height"]):
                error(at+".maps."+key,"auxiliary dimensions differ from colour")
        spaces=layer.get("map_color_spaces",{})
        if not isinstance(spaces,dict): error(at+".map_color_spaces","expected object")
        else:
            for key,space in spaces.items():
                if key not in maps: error(at+".map_color_spaces."+key,"declaration without corresponding map")
                expected="srgb" if key=="emissive" else "linear"
                if space!=expected: error(at+".map_color_spaces."+key,f"expected {expected}")
        if "depth" in maps:
            encoding=layer.get("depth_encoding")
            if version==2 and not isinstance(encoding,dict): error(at+".depth_encoding","calibrated depth encoding required")
            elif isinstance(encoding,dict):
                if encoding.get("mode")!="linear_offset": error(at+".depth_encoding.mode","use linear_offset")
                if not is_number(encoding.get("min_m")) or not is_number(encoding.get("max_m")) or encoding["min_m"]>=encoding["max_m"]:
                    error(at+".depth_encoding","finite increasing min_m/max_m required")
                if encoding.get("reference") not in ("authored_geometry","estimated"): error(at+".depth_encoding.reference","declare authored_geometry or estimated")
                if encoding.get("reference")=="estimated": warning(at+".depth_encoding","estimated artistic depth; not measured metric geometry")
        if layer.get("surface_kind")=="baked_lit_color": warning(at,"baked lighting remains in RGB; additional relighting is approximate")
    anchors=manifest.get("anchors",[]);anchor_ids=set()
    if not isinstance(anchors,list): error("anchors","expected array");anchors=[]
    for i,anchor in enumerate(anchors):
        at=f"anchors[{i}]"
        if not isinstance(anchor,dict): error(at,"expected object");continue
        required(anchor,{"id","position_m"},at)
        ident=anchor.get("id")
        if not isinstance(ident,str) or not ident or ident in anchor_ids: error(at+".id","nonempty unique ID required")
        else: anchor_ids.add(ident)
        if not vector(anchor.get("position_m"),3): error(at+".position_m","three finite metre coordinates required")
    colliders=manifest.get("colliders",[])
    if not isinstance(colliders,list): error("colliders","expected array");colliders=[]
    collider_ids=set()
    for i,collider in enumerate(colliders):
        at=f"colliders[{i}]"
        if not isinstance(collider,dict): error(at,"expected object");continue
        ident=collider.get("id")
        if not isinstance(ident,str) or not ident or ident in collider_ids: error(at+".id","nonempty unique ID required")
        else: collider_ids.add(ident)
        asset(collider.get("geometry_ref"),at+".geometry_ref")
    camera=manifest.get("camera")
    if camera is not None:
        if not isinstance(camera,dict): error("camera","expected object")
        else:
            for key in ["position_m","target_m","up_xyz"]:
                if key in camera and not vector(camera[key],3): error("camera."+key,"three finite coordinates required")
            if camera.get("position_m")==camera.get("target_m") and "position_m" in camera: error("camera","position and target must differ")
            if camera.get("up_xyz")==[0,0,0]: error("camera.up_xyz","up vector must be nonzero")
            for key,lo,hi in [("vertical_size_m",.001,100000),("fov_degrees",1,170),("near_m",.001,1000),("far_m",.01,1000000)]:
                number(camera,key,"camera",lo,hi)
            if is_number(camera.get("near_m")) and is_number(camera.get("far_m")) and camera["near_m"]>=camera["far_m"]: error("camera","far_m must exceed near_m")
    for key in ["lights","fx_regions","connections"]:
        if key in manifest and not isinstance(manifest[key],list): error(key,"expected array")
        elif key in ("lights","fx_regions") and len(manifest.get(key,[]))>32: error(key,"at most 32 descriptors supported")
    fx_ids=set()
    for i,region in enumerate(manifest.get("fx_regions",[]) if isinstance(manifest.get("fx_regions",[]),list) else []):
        at=f"fx_regions[{i}]"
        if not isinstance(region,dict): error(at,"expected object");continue
        ident=region.get("id")
        if not isinstance(ident,str) or not ident or ident in fx_ids: error(at+".id","nonempty unique ID required")
        else: fx_ids.add(ident)
        if region.get("kind") not in tuple(FX_KINDS): error(at+".kind","unsupported effect family")
        if not vector(region.get("position_m"),3): error(at+".position_m","three finite metre coordinates required")
        for key in ["position_m","direction_xyz","extent_m","colour"]:
            if key in region and not vector(region[key],3,positive=key=="extent_m"): error(at+"."+key,"three finite values required")
            elif key in region and key in ("extent_m","colour") and any(value<0 or value>(128 if key=="extent_m" else 16) for value in region[key]):
                error(at+"."+key,"outside presentation bounds")
        number(region,"intensity",at,0,1)
        if "enabled" in region and not isinstance(region["enabled"],bool): error(at+".enabled","boolean required")
    for i,connection in enumerate(manifest.get("connections",[]) if isinstance(manifest.get("connections",[]),list) else []):
        if isinstance(connection,dict) and connection.get("anchor_id") not in anchor_ids: error(f"connections[{i}].anchor_id","anchor does not exist")
    light_ids=set()
    for i,light in enumerate(manifest.get("lights",[]) if isinstance(manifest.get("lights",[]),list) else []):
        at=f"lights[{i}]"
        if not isinstance(light,dict): error(at,"expected object");continue
        ident=light.get("id")
        if not isinstance(ident,str) or not ident or ident in light_ids: error(at+".id","nonempty unique ID required")
        else: light_ids.add(ident)
        if not vector(light.get("position_m"),3): error(at+".position_m","three finite metre coordinates required")
        if not vector(light.get("color"),3): error(at+".color","three finite RGB values required")
        elif any(value<0 or value>16 for value in light["color"]): error(at+".color","linear RGB within 0..16 required")
        number(light,"energy",at,0,128);number(light,"range_m",at,.01,10000)
    traversal=manifest.get("traversal",{})
    if not isinstance(traversal,dict): error("traversal","expected object")
    else:
        number(traversal,"floor_y_m","traversal",-100000,100000)
        if "bounds_m" in traversal:
            bounds=traversal["bounds_m"]
            if not vector(bounds,4): error("traversal.bounds_m","four finite coordinates required")
            elif bounds[0]>=bounds[1] or bounds[2]>=bounds[3]: error("traversal.bounds_m","increasing X/Y intervals required")
    provenance=manifest.get("provenance",{})
    if isinstance(provenance,dict):
        if version==2:
            required(provenance,{"type","rights","alpha"},"provenance")
            if provenance.get("alpha")!="straight": error("provenance.alpha","runtime source contract requires straight alpha")
            for key in ["type","rights"]:
                if not isinstance(provenance.get(key),str) or not provenance.get(key,"").strip(): error("provenance."+key,"nonempty string required")
    if total_pixels>256*1024*1024: warning("texture_budget","uncompressed residency including mips may exceed 1.3 GiB")
    return {"ok":not errors,"errors":errors,"warnings":warnings,"assets":list(assets.values()),
            "estimated_rgba_mip_bytes":math.ceil(total_pixels*4*4/3),"asset_bytes":sum(x["bytes"] for x in assets.values())}

def validate_file(path,project,check_files=True,verify_index=False):
    path=Path(path)
    try:
        if path.stat().st_size>MAX_MANIFEST_BYTES: raise ValueError("manifest exceeds 2 MiB")
        data=json.loads(path.read_text(encoding="utf-8"),parse_constant=lambda value: (_ for _ in ()).throw(ValueError("nonfinite JSON constant: "+value)))
    except (OSError,ValueError,RecursionError) as ex:
        return {"ok":False,"errors":[f"{path}: {ex}"],"warnings":[],"assets":[]}
    report=validate_manifest(data,project,check_files)
    report["manifest"]=str(path)
    if verify_index:
        index_path=path.parent/"asset_index.json"
        try:
            if index_path.stat().st_size>MAX_MANIFEST_BYTES: raise ValueError("inventory exceeds 2 MiB")
            index=json.loads(index_path.read_text())
            entries=index["files"]
            if not isinstance(entries,list) or len(entries)>2048: raise ValueError("inventory must contain at most 2048 entries")
            indexed=set()
            for entry in entries:
                if not isinstance(entry,dict) or not isinstance(entry.get("path"),str): raise ValueError("invalid inventory entry")
                if not isinstance(entry.get("bytes"),int) or isinstance(entry["bytes"],bool) or not 0<=entry["bytes"]<=MAX_ASSET_BYTES: raise ValueError("invalid inventory byte count")
                if not isinstance(entry.get("sha256"),str) or not re.fullmatch(r"[0-9a-f]{64}",entry["sha256"]): raise ValueError("invalid inventory SHA-256")
                candidate=(path.parent/entry["path"]).resolve()
                if not candidate.is_relative_to(path.parent.resolve()): raise ValueError("index path escapes package")
                if candidate in indexed: raise ValueError("duplicate inventory entry")
                indexed.add(candidate)
                if candidate.stat().st_size>MAX_ASSET_BYTES: raise ValueError("indexed file exceeds 128 MiB")
                if candidate.stat().st_size!=entry["bytes"]: report["errors"].append("index size mismatch: "+entry["path"])
                if file_sha256(candidate)!=entry["sha256"]: report["errors"].append("index SHA-256 mismatch: "+entry["path"])
            for asset in report["assets"]:
                candidate=safe_asset(project,asset["path"])
                if candidate.is_relative_to(path.parent.resolve()) and candidate not in indexed:
                    report["errors"].append("asset missing from inventory: "+asset["path"])
            provenance=data.get("provenance",{})
            sources=provenance.get("source_assets",[]) if isinstance(provenance,dict) else []
            if not isinstance(sources,list): raise ValueError("source_assets must be an array")
            for source in sources:
                if isinstance(source,dict) and "path" in source and "sha256" in source:
                    candidate=safe_asset(project,source["path"])
                    if not re.fullmatch(r"[0-9a-f]{64}",str(source["sha256"])) or candidate.stat().st_size>MAX_ASSET_BYTES:
                        raise ValueError("invalid external source digest or size")
                    if file_sha256(candidate)!=source["sha256"]: report["errors"].append("external source SHA-256 mismatch: "+source["path"])
        except (OSError,ValueError,KeyError,TypeError) as ex:
            report["errors"].append("asset_index: "+str(ex))
        report["ok"]=not report["errors"]
    return report

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifests",nargs="*",type=Path)
    parser.add_argument("--project",type=Path,default=Path("."))
    parser.add_argument("--metadata-only",action="store_true")
    parser.add_argument("--verify-index",action="store_true")
    parser.add_argument("--output",type=Path)
    args=parser.parse_args()
    paths=args.manifests or sorted((args.project/"content"/"architecture").glob("*/environment.json"))
    if not paths:
        parser.error("no manifests found; render/import an environment pack first")
    reports=[validate_file(p,args.project,not args.metadata_only,args.verify_index) for p in paths]
    result={"ok":all(x["ok"] for x in reports),"manifest_count":len(reports),"reports":reports}
    text=json.dumps(result,indent=2)+"\n"
    if args.output: args.output.write_text(text)
    print(text)
    return 0 if result["ok"] else 1

if __name__=="__main__":
    raise SystemExit(main())


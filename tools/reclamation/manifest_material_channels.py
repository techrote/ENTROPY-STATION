#!/usr/bin/env python3
"""Validate derived numerical maps and record exact provenance, without changing tracked source."""
from __future__ import annotations
import argparse,hashlib,json,struct
from pathlib import Path
def png_dimensions(data):
    if data[:8]!=b'\x89PNG\r\n\x1a\n' or data[12:16]!=b'IHDR':raise ValueError('Not a PNG')
    return list(struct.unpack('>II',data[16:24]))
def git_blob(data):
    return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
def main():
    p=argparse.ArgumentParser();p.add_argument('--project',type=Path,default=Path('.'));p.add_argument('--output',type=Path,required=True);a=p.parse_args()
    root=a.project.resolve();metadata_path=root/'art_source/reclamation/material_channels.json';metadata=json.loads(metadata_path.read_text())
    checks=[];assets=[]
    for material in metadata['estimated_materials']:
        source=root/material['source'].removeprefix('res://');source_data=source.read_bytes()
        input_sha=hashlib.sha256(source_data).hexdigest()
        checks.append({'check':material['source']+':input_identity','pass':input_sha==material['source_sha256']})
        for kind in ('normal','emissive'):
            relative=material[kind].removeprefix('res://');path=root/relative;data=path.read_bytes();sha=hashlib.sha256(data).hexdigest();dimensions=png_dimensions(data)
            checks.append({'check':relative+':data_identity','pass':sha==material[kind+'_sha256']})
            checks.append({'check':relative+':native_uv_registration','pass':dimensions==material['dimensions']==png_dimensions(source_data)})
            assets.append({'path':relative,'kind':kind,'sha256':sha,'git_blob':git_blob(data),'bytes':len(data),'native_dimensions':dimensions,'source':material['source'].removeprefix('res://'),'source_sha256':input_sha,'source_git_blob':git_blob(source_data),'classification':'estimated image-space data; not measured depth or calibrated photometry'})
    result={'schema':'es007.derived-material-manifest.v1','pass':all(x['pass'] for x in checks),'passed':sum(x['pass'] for x in checks),'total':len(checks),'generator':'art_source/reclamation/bake_material_channels.gd','generator_sha256':hashlib.sha256((root/'art_source/reclamation/bake_material_channels.gd').read_bytes()).hexdigest(),'bake_receipt':'art_source/reclamation/material_channels.json','bake_receipt_sha256':hashlib.sha256(metadata_path.read_bytes()).hexdigest(),'tracked_source_modified':False,'assets':assets,'checks':checks}
    a.output.parent.mkdir(parents=True,exist_ok=True);a.output.write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps({'pass':result['pass'],'passed':result['passed'],'total':result['total'],'derived_channels':len(assets),'derived_bytes':sum(x['bytes'] for x in assets)}))
    if not result['pass']:raise SystemExit(1)
if __name__=='__main__':main()

#!/usr/bin/env python3
"""Configure exact native data-channel imports using only the standard library."""
from __future__ import annotations
import argparse,hashlib,json
from pathlib import Path
def main():
    p=argparse.ArgumentParser();p.add_argument('--project',type=Path,default=Path('.'));a=p.parse_args()
    root=a.project.resolve()
    metadata=json.loads((root/'art_source/reclamation/material_channels.json').read_text())
    count=0
    for item in metadata['estimated_materials']:
        for kind in ('normal','emissive'):
            resource=item[kind];source=root/resource.removeprefix('res://')
            cache=source.name+'-'+hashlib.md5(resource.encode()).hexdigest()+'.ctex'
            cached='res://.godot/imported/'+cache
            settings='[remap]\nimporter="texture"\ntype="CompressedTexture2D"\npath="'+cached+'"\nmetadata={"vram_texture":false}\n[deps]\nsource_file="'+resource+'"\ndest_files=["'+cached+'"]\n[params]\ncompress/mode=0\ncompress/normal_map='+('1' if kind=='normal' else '2')+'\nmipmaps/generate=true\nmipmaps/limit=-1\nprocess/fix_alpha_border=false\nprocess/size_limit=0\n'
            Path(str(source)+'.import').write_text(settings);count+=1
    print(json.dumps({'configured_estimated_channels':count,'lossless':True,'native_dimensions_preserved':True,'mipmaps':True}))
if __name__=='__main__':main()

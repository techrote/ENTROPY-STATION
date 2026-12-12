#!/usr/bin/env python3
"""Install the exact ES007 Godot4.7.2 / Rapier2D0.36.1 reference into a stage.

No3D library is loaded. Native archives are checked before any extraction.
"""
from __future__ import annotations
import argparse,hashlib,json,os,platform,shutil,stat,subprocess,urllib.request,zipfile
from pathlib import Path,PurePosixPath
ROOT=Path(__file__).resolve().parents[2]
LOCK={
 'rapier':{'name':'godot-rapier-2d-single.zip','url':'https://github.com/appsinacup/godot-rapier-physics/releases/download/v0.36.1/godot-rapier-2d-single.zip','sha256':'2fbe3bf3a4a528c9b9b845a9511a1e51415030f06e335f93d1ae93ce5ae5d870'},
 'linux':{'name':'Godot_v4.7.2-stable_linux.x86_64.zip','url':'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip','sha256':'cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4'},
 'windows':{'name':'Godot_v4.7.2-stable_win64.exe.zip','url':'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip','sha256':'731980f9608d61333e5baf54a2ef17210acc7a538446c0cb9969f002aca1e953'}}

def sha256(path):
 h=hashlib.sha256()
 with Path(path).open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''): h.update(b)
 return h.hexdigest()

def acquire(asset,cache):
 cache.mkdir(parents=True,exist_ok=True)
 p=cache/(asset['sha256'][:16]+'-'+asset['name'])
 if not p.exists() or sha256(p)!=asset['sha256']:
  part=p.with_suffix('.part')
  req=urllib.request.Request(asset['url'],headers={'User-Agent':'EntropyStation-ES007/1'})
  with urllib.request.urlopen(req,timeout=120) as r,part.open('wb') as f: shutil.copyfileobj(r,f)
  if sha256(part)!=asset['sha256']: raise RuntimeError('Archive digest mismatch: '+asset['name'])
  part.replace(p)
 return p

def safe_name(info):
 p=PurePosixPath(info.filename)
 if p.is_absolute() or '..' in p.parts or '\\' in str(p) or ':' in str(p) or stat.S_ISLNK(info.external_attr>>16): raise RuntimeError('Unsafe member')
 return p

def install(project:Path,cache:Path,host:str,engine=True):
 project=project.resolve();cache=cache.resolve()
 archive=acquire(LOCK['rapier'],cache)
 installed=[]
 with zipfile.ZipFile(archive) as z:
  for info in z.infolist():
   p=safe_name(info)
   if info.is_dir() or 'godot-rapier2d' not in p.parts:continue
   parts=p.parts[p.parts.index('godot-rapier2d'):]
   if 'bin' in parts and not str(p).endswith(('x86_64-unknown-linux-gnu.so','x86_64-pc-windows-msvc.dll')):continue
   if 'bin' not in parts and p.suffix not in ('.gdextension','.svg'):continue
   dst=project/'addons'/Path(*parts);dst.parent.mkdir(parents=True,exist_ok=True)
   dst.write_bytes(z.read(info));installed.append({'path':dst.relative_to(project).as_posix(),'sha256':sha256(dst),'bytes':dst.stat().st_size})
 (project/'.godot').mkdir(exist_ok=True)
 (project/'.godot/extension_list.cfg').write_text('res://addons/godot-rapier2d/godot-rapier2d.gdextension\n')
 engine_path=None
 if engine:
  engine_archive=acquire(LOCK[host],cache)
  engine_dir=cache/('engine-'+host);engine_dir.mkdir(exist_ok=True)
  with zipfile.ZipFile(engine_archive) as z:
   for info in z.infolist():
    p=safe_name(info)
    if info.is_dir():continue
    dst=engine_dir/p.name
    dst.write_bytes(z.read(info))
    if host=='linux':dst.chmod(0o755)
  engine_path=engine_dir/('Godot_v4.7.2-stable_linux.x86_64' if host=='linux' else 'Godot_v4.7.2-stable_win64_console.exe')
 receipt={'schema_version':1,'reference':'ES007 planar','rapier_source_commit':'7bd25b62de20078419f059e6a157df5ded350902','archives':[LOCK['rapier']]+([LOCK[host]] if engine else []),'files':installed,'engine':str(engine_path) if engine_path else None,'engine_sha256':sha256(engine_path) if engine_path else None,'host':host,'qualified':False}
 (project/'native-runtime-install.json').write_text(json.dumps(receipt,indent=2)+'\n')
 return receipt

if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--project',type=Path,default=ROOT);p.add_argument('--cache',type=Path,default=ROOT/'.cache/es007-runtime');p.add_argument('--platform',choices=['linux','windows'],default='windows' if os.name=='nt' else 'linux');p.add_argument('--no-engine',action='store_true');a=p.parse_args()
 print(json.dumps(install(a.project,a.cache,a.platform,not a.no_engine),indent=2))

#!/usr/bin/env python3
"""Qualify, package and independently extract the exact published ES007 product."""
from __future__ import annotations
import argparse,hashlib,json,os,platform,shutil,subprocess,sys,tarfile,tempfile,time,zipfile
from pathlib import Path
from install_runtime import install,sha256
ROOT=Path(__file__).resolve().parents[2]

def write_json(path,value):
 path.parent.mkdir(parents=True,exist_ok=True);path.write_text(json.dumps(value,indent=2)+'\n',encoding='utf-8')

def git(*args):return subprocess.check_output(['git','-C',str(ROOT),*args],text=True).strip()

def run(command,log,timeout=300,env=None):
 started=time.monotonic();log.parent.mkdir(parents=True,exist_ok=True)
 with log.open('w',encoding='utf-8') as stream:
  try:
   result=subprocess.run([str(a) for a in command],stdout=stream,stderr=subprocess.STDOUT,timeout=timeout,env=env)
   code=result.returncode
  except subprocess.TimeoutExpired:
   code=124;stream.write('\nPROCESS_TIMEOUT\n')
 text=log.read_text(encoding='utf-8',errors='replace')
 errors=[line for line in text.splitlines() if line.startswith(('SCRIPT ERROR:','SHADER ERROR:','ERROR:'))]
 return {'command':[str(a) for a in command],'returncode':code,'seconds':time.monotonic()-started,'errors':errors,'log':log.name,'passed':code==0 and not errors}

def stage_source(project,commit):
 project.mkdir(parents=True,exist_ok=False)
 archive=project.parent/'source.tar'
 with archive.open('wb') as f:subprocess.run(['git','-c','core.autocrlf=false','-c','core.eol=lf','-C',str(ROOT),'archive','--format=tar',commit],stdout=f,check=True)
 with tarfile.open(archive) as tar:
  for member in tar.getmembers():
   p=Path(member.name)
   if p.is_absolute() or '..' in p.parts or member.issym() or member.islnk():raise RuntimeError('Unsafe source archive member')
  tar.extractall(project,filter='data')
 archive.unlink()
 # Compare immutable Git object bytes; Windows checkout/auto-CRLF is not source.
 tracked={}
 for record in subprocess.check_output(['git','-C',str(ROOT),'ls-tree','-r','-z',commit]).split(b'\0'):
  if not record:continue
  metadata,name=record.split(b'\t',1);mode,kind,blob=metadata.split()
  if kind!=b'blob':raise RuntimeError('Unsupported non-blob source tree entry')
  relative=name.decode('utf-8');data=(project/relative).read_bytes()
  actual=hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
  if actual!=blob.decode():raise RuntimeError('Staged bytes differ from published Git blob: '+relative)
  tracked[relative]=actual
 write_json(project.parent/'SOURCE-GIT-BLOBS.json',{'commit':commit,'files':tracked,'verification':'Every staged file compared to canonical Git blob bytes before import'})
 return {p.relative_to(project).as_posix():sha256(p) for p in project.rglob('*') if p.is_file()}

def preserve_source_bytes(project,sources):
 """Restore published import LF bytes only if newline conversion is the entire
 observed difference. All semantic metadata or source mutations remain fatal.
 """
 normalized=[]
 for relative,expected in sources.items():
  path=project/relative;actual=sha256(path)
  if actual==expected:continue
  canonical=path.read_bytes().replace(b'\r\n',b'\n')
  if relative.endswith('.import') and hashlib.sha256(canonical).hexdigest()==expected:
   path.write_bytes(canonical)
   normalized.append({'path':relative,'importer_sha256':actual,'published_sha256':expected,'change':'CRLF-to-LF only; exact published bytes restored'})
  else:raise RuntimeError('Staged source changed beyond import line endings: '+relative)
 return normalized

def local_runtime(project,engine,reference_project):
 receipt=json.loads((reference_project/'docs/development/es007/native-dependencies.json').read_text())
 for row in receipt['verified_files']:
  source=reference_project/row['path']
  if sha256(source)!=row['sha256']:raise RuntimeError('Local native hash mismatch: '+row['path'])
  target=project/row['path'];target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
 (project/'.godot').mkdir(exist_ok=True)
 (project/'.godot/extension_list.cfg').write_text('res://addons/godot-rapier2d/godot-rapier2d.gdextension\n')
 # Local Linux reference executable was independently checked in the exact004
 # package; Windows/local alternatives must be supplied by verified installer.
 if sys.platform.startswith('linux') and sha256(engine)!='8d106cbe6144c2dc7e881d61d2429c1a8a76e6b22ef48bd5e48dcf934953f71e':raise RuntimeError('Unqualified local engine bytes')
 return {'host':'windows' if os.name=='nt' else 'linux','engine':str(engine),'engine_sha256':sha256(engine),'files':receipt['verified_files'],'archives':[receipt['dependency']['archive']],'local_verified_custody':True}

def make_launchers(stage,host):
 (stage/'logs').mkdir(exist_ok=True)
 if host=='windows':
  text='''@echo off
setlocal
cd /d "%~dp0"
if not exist "%~dp0logs" mkdir "%~dp0logs"
"%~dp0engine\\Godot_v4.7.2-stable_win64_console.exe" --path "%~dp0project" --rendering-method gl_compatibility --log-file "%~dp0logs\\latest.log" %*
set "ES007_EXIT=%ERRORLEVEL%"
if not "%ES007_EXIT%"=="0" echo ENTROPY STATION exited with code %ES007_EXIT%. See logs\\latest.log.
exit /b %ES007_EXIT%
'''
  (stage/'000PLAY.bat').write_text(text.replace('\n','\r\n'),encoding='utf-8')
 else:
  text='''#!/bin/sh
set -eu
ES007_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
mkdir -p "$ES007_ROOT/logs"
exec "$ES007_ROOT/engine/Godot_v4.7.2-stable_linux.x86_64" --path "$ES007_ROOT/project" --rendering-method gl_compatibility --log-file "$ES007_ROOT/logs/latest.log" "$@"
'''
  launcher=stage/'000PLAY.sh';launcher.write_text(text);launcher.chmod(0o755)


def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--stage',type=Path,required=True);p.add_argument('--cache',type=Path,required=True);p.add_argument('--output',type=Path,required=True);p.add_argument('--engine',type=Path);p.add_argument('--reuse-native',type=Path);p.add_argument('--skip-route',action='store_true');p.add_argument('--no-package',action='store_true');a=p.parse_args()
 output=a.output.resolve();output.mkdir(parents=True,exist_ok=True)
 source={'commit':git('rev-parse','HEAD'),'tree':git('rev-parse','HEAD^{tree}'),'dirty':bool(git('diff','--name-only','HEAD'))}
 if source['dirty']:raise RuntimeError('Commit and publish tracked changes before packaging')
 stage=a.stage.resolve();stage.mkdir(parents=True,exist_ok=False);project=stage/'project'
 sources=stage_source(project,source['commit']);host='windows' if os.name=='nt' else 'linux'
 receipt=local_runtime(project,a.engine.resolve(),a.reuse_native.resolve()) if a.engine and a.reuse_native else install(project,a.cache.resolve(),host)
 engine=Path(receipt['engine']);env=os.environ.copy();env['PYTHONUTF8']='1'
 # Tests have isolated user data and cannot overwrite the user's ordinary slot.
 env['XDG_DATA_HOME']=str(stage/'test-user-data')
 if host=='windows':env['APPDATA']=str(stage/'test-user-data')
 results=[]
 def step(name,command,timeout=300):
  r=run(command,output/(name+'.log'),timeout,env);r['name']=name;results.append(r);write_json(output/'steps.json',results);print(json.dumps({'step':name,'passed':r['passed'],'returncode':r['returncode'],'seconds':round(r['seconds'],3)}),flush=True)
  return r['passed']
 try:
  if (project/'art_source/reclamation/bake_material_channels.gd').is_file():
   if not step('bake-material-channels',[engine,'--headless','--path',project,'--script','res://art_source/reclamation/bake_material_channels.gd'],600):raise RuntimeError('Estimated material-channel generation failed')
   if not step('configure-material-channels',[sys.executable,project/'tools/reclamation/configure_material_channels.py','--project',project]):raise RuntimeError('Derived channel import configuration failed')
  if not step('source-import',[engine,'--headless','--path',project,'--editor','--import','--quit'],600):raise RuntimeError('Exact staged source import failed')
  if (project/'art_source/reclamation/material_channels.json').is_file():
   if not step('derived-material-manifest',[sys.executable,project/'tools/reclamation/manifest_material_channels.py','--project',project,'--output',output/'derived-material-channels.json']):raise RuntimeError('Derived native material provenance failed')
  base=[engine,'--headless','--fixed-fps','60','--path',project]
  if not step('infrastructure',base+['--script','res://tests/reclamation/infrastructure_test.gd']):raise RuntimeError('Infrastructure qualification failed')
  if not step('physical-actors',base+['--script','res://tests/reclamation/physics_qualification_007.gd','--',str(output/'physics.json'),source['commit']],600):raise RuntimeError('Physical actor qualification failed')
  if not step('default-body-axis-approach',base+['--script','res://tests/reclamation/default_approach_007.gd','--',str(output/'default-approach.json')],300):raise RuntimeError('Default body-axis approach and physical landing failed')
  if not step('keyboard-routing',base+['--script','res://tests/reclamation/keyboard_routing.gd','--',str(output/'keyboard.json')]):raise RuntimeError('Ordinary keyboard routing failed')
  if not step('configuration-ui',base+['--script','res://tests/reclamation/configuration_ui_007.gd','--','--output='+str(output/'configuration-ui')]):raise RuntimeError('Ordinary configuration keyboard/restart review failed')
  if not a.skip_route and not step('cumulative-route',base+['--script','res://tests/reclamation/route_qualification.gd','--','--output='+str(output/'route.json')],600):raise RuntimeError('Ordinary cumulative route failed')
  if not a.skip_route and not step('district-contacts',base+['--script','res://tests/reclamation/district_contact_review_007.gd','--',str(output/'route-completed-save.json'),str(output/'district-contacts.json')],600):raise RuntimeError('Physical lift and registered clearance review failed')
  if (project/'tests/reclamation/fx_qualification_007.gd').is_file() and not step('causal-visual-fx',base+['--script','res://tests/reclamation/fx_qualification_007.gd'],300):raise RuntimeError('Causal presentation FX contract failed')
  if not step('ordinary-launch',[engine,'--headless','--path',project,'--','--es007-smoke','--es007-seconds=5','--es007-report='+str(output/'ordinary-launch.json')],120):raise RuntimeError('Ordinary main launch failed')
  engine_dir=stage/'engine';engine_dir.mkdir()
  if host=='windows':
   for name in ['Godot_v4.7.2-stable_win64.exe','Godot_v4.7.2-stable_win64_console.exe']:shutil.copy2(engine.parent/name,engine_dir/name)
  else:
   target=engine_dir/'Godot_v4.7.2-stable_linux.x86_64';shutil.copy2(engine,target);target.chmod(0o755)
  if not step('engine-notices',[engine,'--headless','--path',project,'--script','res://tools/reclamation/write_notices.gd','--',str(stage/'GODOT-AND-DEPENDENCY-NOTICES.txt')]):raise RuntimeError('Engine notices missing')
  import_line_endings=preserve_source_bytes(project,sources)
  receipt['qualification']={'scope':'Exact-product native headless runtime gates','source_commit':source['commit'],'hardware_acceptance':False}
  receipt['qualified']=True
  make_launchers(stage,host)
  for name in ['LICENSE_STATUS.md','THIRD_PARTY_NOTICES.md']:shutil.copy2(project/name,stage/name)
  owner_guide=project/'docs/development/es007/OWNER-GUIDE.md'
  if owner_guide.exists():shutil.copy2(owner_guide,stage/'README-START-HERE.md')
  # The generated import cache is included so launch is independent of an editor.
  # Transient test saves and shader/editor caches are not packaged.
  shutil.rmtree(stage/'test-user-data',ignore_errors=True)
  for part in ['editor','shader_cache']:
   shutil.rmtree(project/'.godot'/part,ignore_errors=True)
  runtime_resources={p.relative_to(project).as_posix():sha256(p) for p in (project/'.godot/imported').rglob('*') if p.is_file()}
  derived_files={p.relative_to(project).as_posix():sha256(p) for p in (project/'art_source/reclamation/channels').rglob('*') if p.is_file()}
  channel_receipt=project/'art_source/reclamation/material_channels.json'
  if channel_receipt.is_file():derived_files[channel_receipt.relative_to(project).as_posix()]=sha256(channel_receipt)
  metadata={'schema_version':1,'product':'ENTROPY STATION ES007 / The Mooring Loom','source':source,'source_files':sources,'derived_asset_files':derived_files,'runtime_resource_files':runtime_resources,'import_line_ending_normalization':import_line_endings,'runtime':receipt,'engine_files':{p.name:sha256(p) for p in engine_dir.iterdir()},'main_scene':'res://scenes/reclamation/mooring_loom.tscn','physics_domain':'2d','native_workers':1,'qualification':results,'hardware_acceptance':False,'disposition':'EXPERIMENTAL_DRAFT_HOLD'}
  write_json(stage/'DELIVERY.json',metadata)
  write_json(output/'delivery.json',metadata)
  if a.no_package:return 0
  archive=output/('ENTROPY-STATION-ES007-'+host+'-'+source['commit'][:12]+'.zip')
  with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
   for path in sorted(stage.rglob('*')):
    if path.is_file():z.write(path,path.relative_to(stage).as_posix())
  extracted=stage.parent/('Extracted '+host+' evaluator '+source['commit'][:12]);extracted.mkdir(exist_ok=False)
  with zipfile.ZipFile(archive) as z:z.extractall(extracted)
  if host!='windows':
   (extracted/'000PLAY.sh').chmod(0o755);(extracted/'engine/Godot_v4.7.2-stable_linux.x86_64').chmod(0o755)
  # Verify extracted source, engine and native bytes independently, then use the
  # shipped launcher itself. No path may point to the build or donor checkout.
  for path,digest in sources.items():
   if sha256(extracted/'project'/path)!=digest:raise RuntimeError('Extracted source custody mismatch: '+path)
  for path,digest in derived_files.items():
   if sha256(extracted/'project'/path)!=digest:raise RuntimeError('Extracted derived material mismatch: '+path)
  for path,digest in runtime_resources.items():
   if sha256(extracted/'project'/path)!=digest:raise RuntimeError('Extracted derived resource mismatch: '+path)
  for row in receipt['files']:
   if sha256(extracted/'project'/row['path'])!=row['sha256']:raise RuntimeError('Extracted native mismatch')
  for name,digest in metadata['engine_files'].items():
   if sha256(extracted/'engine'/name)!=digest:raise RuntimeError('Extracted engine mismatch')
  smoke_args=['--headless','--','--es007-smoke','--es007-seconds=5','--es007-report='+str(output/'extracted-launch.json')]
  command=['cmd','/d','/c',str(extracted/'000PLAY.bat'),*smoke_args] if host=='windows' else [str(extracted/'000PLAY.sh'),*smoke_args]
  if not step('extracted-launcher',command,120):raise RuntimeError('Actual extracted launcher failed')
  graphical_probe=None
  if host=='windows':
   if not step('windows-graphical-capability',[sys.executable,ROOT/'tools/reclamation/windows_graphics_probe.py','--product',extracted,'--output',output/'windows-graphics'],75):raise RuntimeError('Windows graphical capability probe itself failed')
   graphical_probe=json.loads((output/'windows-graphics/graphical-startup.json').read_text(encoding='utf-8'))
  delivered={'schema_version':1,'status':'PASS','source':source,'archive':archive.name,'sha256':sha256(archive),'bytes':archive.stat().st_size,'extracted_source_files_verified':len(sources),'extracted_launch':next(row for row in results if row['name']=='extracted-launcher'),'windows_graphical_probe':graphical_probe,'qualification_results':results,'hardware_acceptance':False,'disposition':'EXPERIMENTAL_DRAFT_HOLD'}
  write_json(output/'PACKAGE-RECEIPT.json',delivered)
  print(json.dumps({'status':'PASS','archive':archive.name,'sha256':delivered['sha256'],'bytes':delivered['bytes']}),flush=True)
  return 0
 except Exception as exc:
  write_json(output/'ADVERSE-RESULT.json',{'error':str(exc),'source':source,'steps':results,'disposition':'HOLD'})
  print(str(exc),file=sys.stderr);return 1

if __name__=='__main__':raise SystemExit(main())

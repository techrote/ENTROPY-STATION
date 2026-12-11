#!/usr/bin/env python3
"""Run the shipped Spatial Workbench in an isolated real Godot editor project."""
import argparse
import hashlib
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys

p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--godot',default='godot')
p.add_argument('--project',type=Path,default=Path('.'))
p.add_argument('--output',type=Path,required=True)
p.add_argument('--runner',type=Path,help='Optional Xvfb/software-renderer wrapper; omit on a normal desktop.')
a=p.parse_args()
project=a.project.resolve();output=a.output.resolve();isolated=output/'project'
if isolated.exists():raise SystemExit('Refusing to replace an existing isolated test project; use a fresh output directory.')
isolated.mkdir(parents=True)
directories = ['addons/environment_authoring_006', 'addons/entropy_authoring',
               'presentation/layered', 'presentation/machinery_006', 'presentation/spatial_006',
               'content/environments_006', 'content/spatial_006']
files = [source for directory in directories for source in (project/directory).rglob('*')
         if source.is_file() and not source.name.endswith('.import')]
files.append(project/'presentation/exhibition/preview_actor.gd')
identities=[]
for source in files:
 relative=source.relative_to(project);target=isolated/relative;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
 identities.append({'path':str(relative),'sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
probe=isolated/'addons/es006_spatial_probe';probe.mkdir(parents=True)
shutil.copy2(project/'tests/spatial006/editor_probe.gd',probe/'probe.gd')
(probe/'plugin.cfg').write_text('[plugin]\nname="ES006 qualification probe"\nauthor="ENTROPY STATION"\nversion="1"\nscript="probe.gd"\n')
(isolated/'project.godot').write_text('config_version=5\n[application]\nconfig/name="ES006 native spatial authoring qualification"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n[editor_plugins]\nenabled=PackedStringArray("res://addons/environment_authoring_006/plugin.cfg", "res://addons/es006_spatial_probe/plugin.cfg")\n')
(output/'source-identity.json').write_text(json.dumps({'files':identities,'probe_sha256':hashlib.sha256((probe/'probe.gd').read_bytes()).hexdigest()},indent=2)+'\n')
env=os.environ.copy();env['ES006_SPATIAL_PROBE_ACTIVE']='0'
with (output/'import.log').open('w') as log:
 imported=subprocess.run([a.godot,'--headless','--path',str(isolated),'--editor','--import','--quit'],stdout=log,stderr=subprocess.STDOUT,env=env,timeout=120)
error_markers = re.compile(r'^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:)', re.MULTILINE)
if imported.returncode or error_markers.search((output/'import.log').read_text()):
    raise SystemExit('Isolated editor import failed or emitted an engine error; see import.log')
env['ES006_SPATIAL_PROBE_ACTIVE']='1';env['ES006_SPATIAL_PROBE_OUTPUT']=str(output)
command=[a.godot,'--path',str(isolated),'--editor','--audio-driver','Dummy','--rendering-method','forward_plus','--rendering-driver','vulkan','--resolution','1920x1080']
if a.runner:command=[sys.executable,str(a.runner.resolve())]+command
with (output/'editor.log').open('w') as log:
 result=subprocess.run(command,stdout=log,stderr=subprocess.STDOUT,env=env,timeout=180)
editor_errors = error_markers.findall((output/'editor.log').read_text())
report_path=output/'editor.json'
report = {}
if report_path.exists():
 report=json.loads(report_path.read_text());print('Native spatial editor:',report['passed'],'passed;',report['failed'],'failed')
else:print('Native editor did not produce a receipt; inspect',output/'editor.log')
sys.path.insert(0,str(project/'addons/environment_authoring_006'))
from validate_spatial import inspect
saved_validation=inspect(isolated/'edited-layout.json',isolated,True)
(output/'saved-file-validation.json').write_text(json.dumps(saved_validation,indent=2)+'\n')
print('Saved editor file structural validation:',saved_validation['ok'])
if editor_errors:
    print('Native editor emitted', len(editor_errors), 'engine error markers; qualification rejected.')
passed = (result.returncode == 0 and not editor_errors and report.get('failed') == 0
          and report.get('passed', 0) > 0 and saved_validation['ok'])
raise SystemExit(0 if passed else 1)

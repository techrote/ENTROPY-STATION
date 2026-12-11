"""Run the real expedition's rendered evidence with an explicitly described GPU.

ES_XVFB and VK_ICD_FILENAMES may point at separately authenticated diagnostic
tools. They are not shipped as game dependencies. Software Vulkan timing is
functional/causal evidence, never owner-hardware acceptance.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

ROOT=Path(__file__).resolve().parents[2]

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',default='godot')
    parser.add_argument('--project',type=Path,default=ROOT)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--script',default='res://tests/expedition/presentation_render.gd')
    parser.add_argument('--timeout',type=int,default=900)
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    env=os.environ.copy()
    server=None
    server_log=None
    if sys.platform.startswith('linux') and not env.get('DISPLAY'):
        xvfb=env.get('ES_XVFB') or shutil.which('Xvfb')
        if not xvfb: raise RuntimeError('Rendered evidence requires an X11 display or Xvfb')
        server_log=(args.output/'display.log').open('w')
        # TCP loopback works in execution environments that disallow Unix sockets.
        server=subprocess.Popen([xvfb,':89','-screen','0','1920x1080x24','-listen','tcp',
            '-nolisten','unix','-nolisten','local','-ac'],stdout=server_log,stderr=subprocess.STDOUT)
        env['DISPLAY']='127.0.0.1:89'
        time.sleep(1)
        if server.poll() is not None: raise RuntimeError('Xvfb did not start')
    command=[args.godot,'--path',str(args.project),'--rendering-method','forward_plus','--rendering-driver','vulkan',
        '--audio-driver','Dummy','--resolution','1920x1080','--script',args.script,'--','--output='+str(args.output.resolve())]
    started=time.monotonic()
    try:
        with (args.output/'render.log').open('w',encoding='utf-8') as out:
            result=subprocess.run(command,env=env,stdout=out,stderr=subprocess.STDOUT,timeout=args.timeout)
        text=(args.output/'render.log').read_text(encoding='utf-8',errors='replace')
        errors=[line for line in text.splitlines() if line.startswith(('SCRIPT ERROR:','SHADER ERROR:','ERROR:'))]
        report={'returncode':result.returncode,'errors':errors,'seconds':time.monotonic()-started,
            'command':command,'classification':'rendered_functional','hardware_acceptance':False,
            'renderer_log':text[:3000]}
        (args.output/'render-receipt.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
        print(json.dumps(report,indent=2))
        return 0 if result.returncode==0 and not errors else 1
    finally:
        if server is not None:
            server.terminate()
            server.wait(timeout=10)
        if server_log is not None: server_log.close()

if __name__=='__main__':
    raise SystemExit(main())

#!/usr/bin/env python3
"""Rendered ordinary-application evidence, classified separately from hardware."""
from __future__ import annotations
import argparse,json,os,secrets,shutil,subprocess,time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
 p=argparse.ArgumentParser();p.add_argument('--godot',default='godot');p.add_argument('--project',type=Path,default=ROOT);p.add_argument('--output',type=Path,required=True);p.add_argument('--xvfb');p.add_argument('--xauth');p.add_argument('--script');p.add_argument('--duration',type=float,default=12);a=p.parse_args();a.output=a.output.resolve();a.output.mkdir(parents=True,exist_ok=True)
 env=os.environ.copy();server=None;server_log=None
 if os.name!='nt' and not env.get('DISPLAY'):
  xvfb=a.xvfb or os.environ.get('ES007_XVFB') or shutil.which('Xvfb');xauth=a.xauth or (str(Path(xvfb).with_name('xauth')) if xvfb else None) or shutil.which('xauth')
  if not xvfb or not xauth:raise RuntimeError('Xvfb and xauth or an existing display are required')
  display=':'+str(200+secrets.randbelow(300));auth=a.output/'display-auth';auth.touch();auth.chmod(0o600)
  subprocess.run([xauth,'-f',str(auth),'add','localhost'+display,'MIT-MAGIC-COOKIE-1',secrets.token_hex(16)],check=True)
  server_log=(a.output/'display.log').open('w')
  server=subprocess.Popen([xvfb,display,'-screen','0','1920x1080x24','-nolisten','unix','-nolisten','local','-listen','tcp','-auth',str(auth)],stdout=server_log,stderr=subprocess.STDOUT)
  env.update(DISPLAY='localhost'+display,XAUTHORITY=str(auth),LIBGL_ALWAYS_SOFTWARE='1');time.sleep(.8)
  if server.poll() is not None:raise RuntimeError('Xvfb startup failed')
 command=[a.godot,'--path',str(a.project.resolve()),'--rendering-method','gl_compatibility','--audio-driver','Dummy','--resolution','1920x1080']
 if a.script:command+=['--script',a.script,'--','--output='+str(a.output)]
 else:command+=['--','--es007-smoke','--es007-seconds='+str(a.duration),'--es007-capture-after='+str(min(9.0,a.duration-1.0)),'--es007-screenshot='+str(a.output/'application.png'),'--es007-report='+str(a.output/'application.json')]
 started=time.monotonic()
 try:
  with (a.output/'render.log').open('w') as log:r=subprocess.run(command,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=300)
  text=(a.output/'render.log').read_text(errors='replace');errors=[line for line in text.splitlines() if line.startswith(('ERROR:','SCRIPT ERROR:','SHADER ERROR:'))]
  receipt={'schema_version':1,'returncode':r.returncode,'errors':errors,'seconds':time.monotonic()-started,'command':command,'classification':'software_rendered_functional' if env.get('LIBGL_ALWAYS_SOFTWARE') else 'rendered_functional_hardware_unqualified','hardware_acceptance':False,'resolution':[1920,1080]}
  (a.output/'render-receipt.json').write_text(json.dumps(receipt,indent=2)+'\n');print(json.dumps(receipt,indent=2));return 0 if r.returncode==0 and not errors else 1
 finally:
  if server is not None:server.terminate();server.wait(timeout=5)
  if server_log is not None:server_log.close()
  auth=a.output/'display-auth'
  if auth.exists():auth.unlink()
if __name__=='__main__':raise SystemExit(main())

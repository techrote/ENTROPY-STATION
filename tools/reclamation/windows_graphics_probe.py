#!/usr/bin/env python3
"""Bounded graphical probe of the extracted Windows launcher, not a GPU benchmark."""
from __future__ import annotations
import argparse,json,os,struct,subprocess,time
from pathlib import Path

def main():
 parser=argparse.ArgumentParser(description=__doc__)
 parser.add_argument('--product',type=Path,required=True)
 parser.add_argument('--output',type=Path,required=True)
 args=parser.parse_args();product=args.product.resolve();output=args.output.resolve()
 output.mkdir(parents=True,exist_ok=True)
 source=json.loads((product/'DELIVERY.json').read_text(encoding='utf-8'))['source']
 application=output/'application.json';capture=output/'application.png'
 engine_log=output/'engine.log';console_log=output/'console.log'
 command=['cmd','/d','/c',str(product/'000PLAY.bat'),'--audio-driver','Dummy','--resolution','1920x1080','--log-file',str(engine_log),'--','--es007-smoke','--es007-seconds=6','--es007-capture-after=3','--es007-report='+str(application),'--es007-screenshot='+str(capture)]
 env=os.environ.copy();env['APPDATA']=str(output/'isolated-user-data')
 started=time.monotonic();timed_out=False
 with console_log.open('w',encoding='utf-8') as stream:
  process=subprocess.Popen(command,stdout=stream,stderr=subprocess.STDOUT,env=env)
  try:code=process.wait(timeout=45)
  except subprocess.TimeoutExpired:
   timed_out=True
   # Terminate only this launched command's descendants, including any graphics
   # failure dialog. Never kill unrelated runner processes by executable name.
   subprocess.run(['taskkill','/PID',str(process.pid),'/T','/F'],stdout=stream,stderr=subprocess.STDOUT,check=False)
   try:code=process.wait(timeout=5)
   except subprocess.TimeoutExpired:process.kill();code=124
 texts=[]
 for path in (console_log,engine_log):
  if path.exists():texts.append(path.read_text(encoding='utf-8',errors='replace'))
 combined='\n'.join(texts)
 errors=[line for line in combined.splitlines() if line.startswith(('ERROR:','SCRIPT ERROR:','SHADER ERROR:'))]
 observation=json.loads(application.read_text(encoding='utf-8')) if application.exists() else {}
 size=None
 if capture.exists():
  header=capture.read_bytes()[:24]
  if header[:8]==b'\x89PNG\r\n\x1a\n':size=list(struct.unpack('>II',header[16:24]))
 passed=bool(not timed_out and code==0 and not errors and observation.get('ready') and observation.get('physics_backend')=='RapierPhysicsServer2D' and observation.get('display_server')!='headless' and observation.get('renderer')=='gl_compatibility' and size==[1920,1080])
 result={'schema_version':1,'source':source,'status':'PASS' if passed else 'GRAPHICAL_STARTUP_UNQUALIFIED','scope':'Actual extracted 000PLAY.bat; shipped OpenGL compatibility renderer and default quality; bounded CI desktop probe','command':command,'returncode':code,'timeout':timed_out,'seconds':time.monotonic()-started,'errors':errors,'screenshot_size':size,'application':observation,'hardware_acceptance':False,'headless_native_qualification_unchanged':True,'limitation':None if passed else 'The hosted Windows runner did not complete the ordinary graphical launch and capture. Preserve its engine/console evidence; no owner GPU claim or default-renderer fallback is inferred.'}
 (output/'graphical-startup.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
 print(json.dumps({'windows_graphical_startup':result['status'],'renderer':observation.get('renderer'),'device':observation.get('renderer_device'),'seconds':round(result['seconds'],3),'returncode':code,'timeout':timed_out}),flush=True)
 # This is an observed platform capability probe. A failure is retained and
 # explicitly reported; it does not relabel already-passed headless gates.
 return 0

if __name__=='__main__':raise SystemExit(main())

from pathlib import Path
import json,os,sys,shutil,time
sys.path.insert(0,'tools/physical')
from native_compatibility_005 import command,write_json
from native_api_provenance import capture_api_inputs
from native_candidate import digest as sha256
r=Path('/tmp/es-momentum-002');out=r/'state-joints-package';work=r/'state-joints-build';wrapper=work/'wrapper';target=r/'wrapper-target'
receipt=json.loads((out/'native-build.json').read_text());shutil.copyfile(out/'native-build.json',out/'native-build-first-attempt-failed.json');shutil.copyfile(out/'build-3d-editor.log',out/'build-3d-editor-first-attempt-failed.log')
assert receipt['status']=='BUILD_FAILED' and len(receipt['native_files'])==3
for row in receipt['native_files']: assert sha256(out/row['path'])==row['sha256']
assert sha256(wrapper/'Cargo.lock')==receipt['resolved_cargo_lock_sha256']
native='/workspace/scratch/9e5d3d50aae9/native-toolchain'
os.environ.update(CARGO_HOME=native+'/cargo',RUSTUP_HOME=native+'/rustup',LIBCLANG_PATH='/usr/lib/llvm-19/lib',CARGO_NET_OFFLINE='true',CARGO_TARGET_DIR=str(target),CARGO_BUILD_JOBS='1',CARGO_INCREMENTAL='0',CARGO_PROFILE_DEV_DEBUG='0',CARGO_PROFILE_DEV_OPT_LEVEL='1',GDRUST_GODOT_BIN=receipt['environment']['GDRUST_GODOT_BIN'])
os.environ['PATH']=native+'/cargo/bin:'+os.environ['PATH']
receipt['resumption']={'scope':'Retry only resource-killed final3D editor compilation; same frozen native sources/features/API/profile, jobs2to1','first_attempt_receipt_sha256':sha256(out/'native-build-first-attempt-failed.json'),'original_failure_retained':True,'source_git_cache_retired':True,'native_source_changed':False,'script_sha256':sha256(Path(__file__))}
shutil.copyfile(__file__,out/Path(__file__).name)
start=time.monotonic()
command(['cargo','+1.94.0','build','--locked','--offline','--target','x86_64-unknown-linux-gnu','--features','serde-serialize,parallel,single-dim3,api-custom,register-docs'],'build-3d-editor-retry',out,receipt,wrapper,timeout=5400)
binary=target/'x86_64-unknown-linux-gnu/debug/libgodot_rapier.so';destination=out/'binaries/3d/editor/libgodot_rapier.so';destination.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(binary,destination)
receipt['native_files'].append({'dimension':'3d','role':'editor','path':destination.relative_to(out).as_posix(),'sha256':sha256(destination),'bytes':destination.stat().st_size})
assert len(receipt['native_files'])==4
assert sha256(wrapper/'Cargo.lock')==receipt['resolved_cargo_lock_sha256']
receipt['actual_generated_api_inputs']=capture_api_inputs(Path(os.environ['GDRUST_GODOT_BIN']),target,out/'Cargo.original.lock',out/'generated-api-inputs','x86_64-unknown-linux-gnu','dev',receipt['engine_binary_sha256'])
receipt.update(status='BUILT_NOT_QUALIFIED',retry_elapsed_s=time.monotonic()-start)
receipt.pop('failure',None);receipt.pop('traceback',None)
write_json(out/'native-build.json',receipt)
source_files=[{'path':p.relative_to(out).as_posix(),'sha256':sha256(p),'bytes':p.stat().st_size} for p in sorted(out.rglob('*')) if p.is_file() and 'binaries' not in p.parts and 'symbols' not in p.parts and p.suffix not in ('.log',) and not p.name.startswith('native-build')]
candidate={'schema_version':1,'candidate_id':receipt['candidate_id'],'engine_version':receipt['engine_version'],'platform':'linux','runtime_version':receipt['runtime_version'],'disposition':'EXPERIMENTAL_DRAFT_HOLD','status':'BUILT_NOT_QUALIFIED','native_physics_source_changed':receipt['native_physics_source_changed'],'wrapper_commit':receipt['wrapper_commit'],'native_scheduling_changed':True,'build_receipt':{'path':'native-build.json','sha256':sha256(out/'native-build.json')},'files':receipt['native_files'],'source_files':source_files}
write_json(out/'native-candidate.json',candidate)
print('Recovered all4 native libraries; manifest',out/'native-candidate.json')

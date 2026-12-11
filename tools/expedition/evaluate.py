"""Exact-source ES-004 evaluation, native portable delivery, and fresh-launch proof.

The executable is the authenticated official Godot runtime, shipped with its
project and imported resources. No installed engine or export templates needed.
This does not claim standalone export-template or owner GPU qualification.
"""
from __future__ import annotations
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'physical'))
from install_dependencies import install, sha256, extract_archive
from run_lab import run_logged, record_import_metadata
from stage_integrity import verify_stage
from source_texture_imports import capture_source_import_originals, record_source_import_metadata
import audit_licenses
from delivery_policy import delivery_decision

SCENE = 'res://scenes/expedition/anchorage.tscn'
MARKER = 'ES_EXPEDITION_SMOKE='
CONFIGURATION_MARKER = 'ES_EXPEDITION_NATIVE_CONFIGURATION='
DISPOSITION = 'EXPERIMENTAL_DRAFT_HOLD'
ERROR = re.compile(r'^(?:SCRIPT ERROR:|SHADER ERROR:|ERROR:)', re.MULTILINE)
DONOR_SUITES = [
    'tests/foundation/smoke.gd',
    *['tests/physical/' + s + '_test.gd' for s in ('engine','domains','interpolation','actors','spacecraft',
        'spacecraft_crew','spacecraft_state','spacecraft_assembly','spacecraft_hatch','spacecraft_scaling','expedition','expedition_variants')],
    'tests/physical/actors_lab_smoke.gd',
    *['tests/habitat/test_' + s + '.gd' for s in ('infrastructure','world','persistence','gameplay','expedition',
        'world_integration_edges','cascade_recovery','player_construction')],
    *['tests/visual/' + s + '.gd' for s in ('compositor-smoke','compositor-streaming','compositor-snapshots',
        'compositor-inspection-smoke','foundry_import_smoke','fx_smoke','fx_tug_smoke','exhibition_smoke','exhibition_tug_smoke')],
]

def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, default=str) + '\n', encoding='utf-8')

def identity():
    def git(*args):
        return subprocess.check_output(['git','-C',str(ROOT),*args], text=True).strip()
    return {'commit':git('rev-parse','HEAD'), 'tree':git('rev-parse','HEAD^{tree}'),
            'dirty':bool(git('status','--porcelain','--untracked-files=no'))}

def configure_native_workers(stage, threads):
    """Change only the freshly installed override's supported worker setting."""
    if type(threads) is not int or threads not in (1,2):
        raise ValueError('Native worker threads must be exactly 1 or 2')
    path=Path(stage)/'override.cfg'
    original=path.read_bytes()
    lines=original.splitlines(keepends=True)
    section=b''
    changed=[]
    matches=0
    for line in lines:
        value=line.rstrip(b'\r\n')
        if value.startswith(b'[') and value.endswith(b']'):
            section=value
        if value.startswith(b'rapier/solver/num_threads='):
            if section!=b'[physics]' or value!=b'rapier/solver/num_threads=2':
                raise ValueError('Fresh pinned installation has an unexpected native worker setting')
            matches+=1
            line=b'rapier/solver/num_threads='+str(threads).encode('ascii')+line[len(value):]
        changed.append(line)
    if matches!=1:
        raise ValueError('Fresh pinned installation must declare exactly one native worker setting')
    configured=b''.join(changed)
    if configured!=original:
        path.write_bytes(configured)
    return {'setting_key':'physics/rapier/solver/num_threads','default_threads':2,
        'requested_threads':threads,'only_setting_changed':configured!=original,
        'installed_override_sha256':hashlib.sha256(original).hexdigest(),
        'configured_override_before_scene_sha256':hashlib.sha256(configured).hexdigest()}

def native_configuration(log, profile):
    text=Path(log).read_text(encoding='utf-8',errors='replace')
    rows=[json.loads(line[len(CONFIGURATION_MARKER):]) for line in text.splitlines() if line.startswith(CONFIGURATION_MARKER)]
    if len(rows)!=1:
        raise RuntimeError('Expected one actual native worker configuration receipt')
    result=rows[0]
    if (result.get('failures')!=[] or result.get('checks',0)<23
            or result.get('profile_id')!=profile['id']
            or result.get('requested_threads')!=profile['requested_threads']
            or result.get('observed_threads')!=profile['requested_threads']
            or result.get('source_commit')!=profile['source']['commit']
            or result.get('backend_2d')!='RapierPhysicsServer2D'
            or result.get('backend_3d')!='RapierPhysicsServer3D'
            or result.get('physics_ticks_per_second')!=60):
        raise RuntimeError('Actual Godot native worker configuration differs from requested profile')
    return result

def stage_project(stage, cache, native_worker_threads=2):
    source = identity()
    if source['dirty']:
        raise RuntimeError('Publish a source checkpoint before exact-source evaluation')
    if stage.exists() and any(stage.iterdir()):
        raise RuntimeError('Use a fresh stage directory')
    stage.mkdir(parents=True, exist_ok=True)
    # Git archive also honours autocrlf for text=auto paths. Pin its export
    # policy so an SVG/import/script has the same canonical source bytes on
    # Windows and Linux before authenticated engine import begins.
    archive = subprocess.check_output(['git','-c','core.autocrlf=false','-c','core.eol=lf',
        'archive','--format=tar',source['commit']], cwd=ROOT)
    with tarfile.open(fileobj=io.BytesIO(archive)) as stream:
        stream.extractall(stage, filter='data')
    source_files = {p.relative_to(stage).as_posix():sha256(p) for p in stage.rglob('*') if p.is_file()}
    source_manifest=(json.dumps(source_files,sort_keys=True,separators=(',',':'))+'\n').encode('utf-8')
    (stage/'physical-source-files.json').write_bytes(source_manifest)
    source.update(content_sha256=hashlib.sha256(source_manifest).hexdigest(),file_count=len(source_files))
    installed = install(stage, cache_dir=cache)
    dependency = json.loads(Path(installed['receipt']).read_text(encoding='utf-8'))
    dependency['engine_binary_sha256']=sha256(Path(installed['engine']))
    worker_change=configure_native_workers(stage,native_worker_threads)
    # Explicit main scene selection; original laboratory launchers select theirs.
    with (stage / 'override.cfg').open('a', encoding='utf-8') as out:
        out.write('\n[application]\nrun/main_scene="' + SCENE + '"\n')
    profile={'schema_version':1,'id':'rapier-workers-'+str(native_worker_threads),
        'requested_threads':native_worker_threads,'default_threads':2,
        'experimental':native_worker_threads==1,'setting_key':'physics/rapier/solver/num_threads',
        'source':source.copy(),'engine_binary_sha256':dependency['engine_binary_sha256'],
        'rapier_tag':dependency['rapier_tag'],'rapier_source_commit':dependency['rapier_source_commit'],
        'generated_override_sha256':sha256(stage/'override.cfg'),'configuration_change':worker_change,
        'qualification_claim':'Not asserted by configuration; see exact-stage qualification results',
        'hardware_acceptance':False}
    write_json(stage/'native-worker-profile.json',profile)
    dependency['native_worker_profile']=profile
    write_json(Path(installed['receipt']),dependency)
    receipt = {'schema_version':2,'source':source, 'source_files':source_files, 'dependencies':dependency,
        'engine_version':'4.7.2-stable','scene':SCENE,'native_worker_profile':profile,
        'generated_configuration':{path:sha256(stage/path) for path in ('override.cfg','.godot/extension_list.cfg','native-worker-profile.json')},
        'application':SCENE, 'disposition':DISPOSITION,
        'hardware_acceptance':False, 'created_utc':time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())}
    write_json(stage / 'expedition-source.json', receipt)
    # Existing donor laboratories and F6 captures use this stable provenance
    # interface. Its source/dependencies describe this cumulative stage exactly.
    write_json(stage / 'physical-stage.json', receipt)
    capture_source_import_originals(stage)
    return installed['engine'], receipt

def checked(command, log, timeout=300, cwd=None):
    result = run_logged([str(x) for x in command], log, timeout=timeout, cwd=cwd, abort_on_script_error=True)
    result['pass'] = result['returncode']==0 and not result['script_errors']
    result['timeout_s'] = timeout
    print(json.dumps({'log':str(log),'pass':result['pass'],'seconds':result['elapsed_s']}), flush=True)
    return result

def inspect_smoke(log):
    text = Path(log).read_text(encoding='utf-8',errors='replace')
    rows = [json.loads(line[len(MARKER):]) for line in text.splitlines() if line.startswith(MARKER)]
    if len(rows)!=1:
        raise RuntimeError('Expected one cumulative application smoke receipt')
    receipt = rows[0]
    if receipt.get('failures') or receipt.get('checks',0)<9 or receipt.get('source_scene')!=SCENE:
        raise RuntimeError('Actual cumulative application failed: '+str(receipt.get('failures')))
    return receipt

def launchers(product, executable):
    windows = platform.system()=='Windows'
    engine = Path(executable).name
    normal = engine.replace('_console.exe','.exe') if windows else engine
    for name, scene in [('000PLAY',SCENE),('PHYSICAL_LAB','res://scenes/laboratories/physical/expedition.tscn'),
                       ('VISUAL_LAB','res://scenes/laboratories/visual/exhibition.tscn'),
                       ('HABITAT_LAB','res://scenes/laboratories/habitat/habitat_lab.tscn')]:
        if windows:
            script = ('@echo off\r\nsetlocal DisableDelayedExpansion\r\ncd /d "%~dp0"\r\n'
                'if "%~1"=="--portable-smoke" goto smoke\r\n'
                f'"engine\\{normal}" --path "project" --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 {scene} -- %*\r\n'
                'exit /b %errorlevel%\r\n:smoke\r\n'
                f'"engine\\{engine}" --headless --audio-driver Dummy --path "project" {SCENE} -- %*\r\n'
                'exit /b %errorlevel%\r\n')
            (product/(name+'.bat')).write_bytes(script.encode('utf-8'))
        else:
            script = ('#!/usr/bin/env sh\nset -eu\ncd -- "$(dirname -- "$0")"\n'
                'if [ "${1-}" = "--portable-smoke" ]; then\n'
                f'  exec "./engine/{engine}" --headless --audio-driver Dummy --path "project" {SCENE} -- "$@"\nfi\n'
                f'exec "./engine/{engine}" --path "project" --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 {scene} -- "$@"\n')
            target=product/(name+'.sh');target.write_text(script,encoding='utf-8');target.chmod(0o755)

def verify_archive(archive, output):
    # Use two spaces-bearing directories and a genuinely unrelated caller cwd.
    with tempfile.TemporaryDirectory(prefix='ES 004 fresh extraction ') as temporary:
        destination=Path(temporary)
        extract_archive(archive,destination)
        product=destination/'EntropyStation'
        manifest=json.loads((product/'MANIFEST.json').read_text(encoding='utf-8'))
        for path,expected in manifest['files'].items():
            if sha256(product/path)!=expected: raise RuntimeError('Archived byte mismatch: '+path)
        windows=platform.system()=='Windows'
        if windows:
            launcher=product/'000PLAY.bat'
            interpreter=Path(os.environ.get('SystemRoot',r'C:\Windows'))/'System32/cmd.exe'
            command=f'"{interpreter}" /d /s /c ""{launcher}" --portable-smoke "--launcher-witness=argument with spaces""'
        else:
            launcher=product/'000PLAY.sh'
            for script in product.glob('*.sh'): script.chmod(0o755)
            for binary in (product/'engine').glob('*'): binary.chmod(0o755)
            command=[str(launcher),'--portable-smoke','--launcher-witness=argument with spaces']
        with tempfile.TemporaryDirectory(prefix='ES 004 unrelated caller ') as unrelated:
            begin=time.monotonic()
            # A Windows launcher has cmd.exe and Godot descendants. The shared
            # guard terminates their process tree and writes directly to disk,
            # so a stalled child cannot keep a captured output pipe open.
            log=output/'fresh-launch.log'
            process=run_logged(command,log,timeout=180,cwd=Path(unrelated),abort_on_script_error=True)
            process['timeout_s']=180
            write_json(output/'fresh-launch-process.json',process)
            if (process['returncode'] or process['timed_out'] or process['aborted_script_error']
                    or process['script_errors'] or ERROR.search(log.read_text(encoding='utf-8',errors='replace'))):
                raise RuntimeError('Shipped launcher failed; see '+str(log))
            smoke=inspect_smoke(log)
            if smoke.get('user_arguments')!=['--portable-smoke','--launcher-witness=argument with spaces']:
                raise RuntimeError('Launcher argument forwarding failed')
            reported_project=Path(smoke.get('project_root',''))
            expected_project=product/'project'
            # Windows TEMP may contain a short 8.3 alias while Godot reports
            # the long path. Compare the actual directory identity, not one
            # normalized string against an unnormalized spelling.
            if not reported_project.is_dir() or not os.path.samefile(reported_project,expected_project):
                raise RuntimeError('Launcher selected the wrong project: reported='+str(reported_project)+' expected='+str(expected_project))
            receipt={'status':'PASS','platform':platform.system(),'archive_sha256':sha256(archive),
                'file_count':len(manifest['files']),'path_contains_spaces':True,'unrelated_working_directory':True,
                'shipped_launcher_executed':True,'elapsed_s':time.monotonic()-begin,'smoke':smoke,
                'process':process,
                'hardware_acceptance':False,'ordinary_rendered_gameplay':'NOT_MEASURED_BY_HEADLESS_PROBE',
                'project_directory_identity':{'reported':str(reported_project),'expected':str(expected_project),'same_directory':True}}
            write_json(output/'fresh-extraction.json',receipt)
            return receipt

def package(stage, executable, receipt, cache, output, qualification=None):
    notices=audit_licenses.build(stage,cache/'notices')
    receipt['native_notice_audit']=notices
    product=output/'EntropyStation';product.mkdir()
    project=product/'project'
    shutil.copytree(stage,project,ignore=shutil.ignore_patterns('.git','artifacts','logs'))
    # Keep only portable imported resources, never per-machine renderer caches.
    gd=project/'.godot'
    if gd.exists():
        for child in gd.iterdir():
            if child.name not in ('imported','extension_list.cfg','global_script_class_cache.cfg','uid_cache.bin'):
                if child.is_dir(): shutil.rmtree(child)
                else: child.unlink()
    engine_dir=product/'engine';engine_dir.mkdir()
    for binary in Path(executable).parent.iterdir():
        if binary.is_file(): shutil.copy2(binary,engine_dir/binary.name)
    launchers(product,executable)
    for path in ['docs/expedition/README.md','docs/expedition/controls.md','docs/expedition/walkthrough.md',
                 'docs/expedition/assets-selected.json','docs/expedition/physical-owner-guide.md',
                 'LICENSE_STATUS.md','THIRD_PARTY_NOTICES.md','presentation/exhibition/GODOT_LICENSE.txt',
                 'presentation/exhibition/GODOT_COPYRIGHT.txt']:
        source=stage/path
        if source.exists():
            if source.suffix == '.md' and path.startswith('docs/expedition/'):
                # Root convenience copies retain working links into the full
                # source documentation, including ../physics donor references.
                import posixpath
                def rebase(match):
                    target=match.group(2)
                    if target.startswith(('#','/')) or re.match(r'^[A-Za-z][A-Za-z0-9+.-]*:',target):
                        return match.group(0)
                    rooted=posixpath.normpath('project/'+posixpath.dirname(path)+'/'+target)
                    return match.group(1)+rooted+match.group(3)
                text=source.read_text(encoding='utf-8')
                text=re.sub(r'(\]\()([^\s)]+)(\))',rebase,text)
                (product/source.name).write_text(text,encoding='utf-8')
            else:
                shutil.copy2(source,product/source.name)
    if qualification is not None:
        write_json(product/'QUALIFICATION.json',qualification)
        write_json(product/'NATIVE-WORKER-PROFILE.json',{
            'configuration':receipt['native_worker_profile'],
            'actual_godot_observation':qualification.get('native_worker_configuration'),
            'qualification_status':qualification['status'],'hardware_acceptance':False})
        evidence=product/'qualification-evidence'
        evidence.mkdir()
        for log in output.glob('*.log'):
            shutil.copy2(log,evidence/log.name)
        import_diagnostics=output/'source-import-diagnostics.json'
        if import_diagnostics.exists(): shutil.copy2(import_diagnostics,evidence/import_diagnostics.name)
        outcome=qualification['delivery_decision']
        if outcome['classification']=='EARLY_EVALUATOR_WITH_RETAINED_NATIVE_STALL':
            start=product/'README.md'
            start.write_text('> **EARLY EVALUATOR — QUALIFICATION REMAINS FAIL.** The full ordinary expedition passed, but the unchanged five-vessel native process timed out. Intermittent native stalls remain unresolved. See [QUALIFICATION.json](QUALIFICATION.json) and the [physical owner guide](physical-owner-guide.md). No native correction or owner acceptance is claimed.\n\n'+start.read_text(encoding='utf-8'),encoding='utf-8')
        if receipt['native_worker_profile']['requested_threads']==1:
            start=product/'README.md'
            start.write_text('> **EXPERIMENTAL NATIVE WORKER PROFILE: 1.** This evaluator explicitly selects one worker for the unchanged stock Rapier backend. The default remains two workers. This configuration is not a native correction or physical owner acceptance; see [the bound profile and actual Godot observation](NATIVE-WORKER-PROFILE.json) and [qualification](QUALIFICATION.json). Historical two-worker failures remain retained.\n\n'+start.read_text(encoding='utf-8'),encoding='utf-8')
    write_json(product/'DELIVERY.json',receipt)
    files={p.relative_to(product).as_posix():sha256(p) for p in sorted(product.rglob('*')) if p.is_file()}
    write_json(product/'MANIFEST.json',{'schema_version':1,'source':receipt['source'],'files':files})
    profile_suffix='-workers1' if receipt['native_worker_profile']['requested_threads']==1 else ''
    archive=output/('ENTROPY-STATION-004-'+platform.system()+profile_suffix+'-'+receipt['source']['commit'][:12]+'.zip')
    try:
        with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED,compresslevel=5) as target:
            for path in sorted(product.rglob('*')):
                if path.is_file(): target.write(path,'EntropyStation/'+path.relative_to(product).as_posix())
    except Exception:
        rejected=archive.with_name('REJECTED-'+archive.name)
        if archive.exists(): archive.rename(rejected)
        # Only this run's reproducible product copy is removed; the exact
        # stage, raw logs and partial archive remain available for recovery.
        shutil.rmtree(product)
        write_json(output/'rejected-package.json',{'artifact':rejected.name,
            'source':receipt['source'],'owner_deliverable':False,
            'reason':'Archive creation failed; partial bytes are not an evaluator'})
        raise
    # Fresh extraction needs a second complete product. Retire the generated
    # packing copy first so both uncompressed copies never coexist.
    shutil.rmtree(product)
    try:
        fresh=verify_archive(archive,output)
    except Exception:
        # Keep failure evidence and bytes without leaving a normal-named
        # evaluator that could be mistaken for an admitted portable product.
        rejected=archive.with_name('REJECTED-'+archive.name)
        archive.rename(rejected)
        write_json(output/'rejected-package.json',{'artifact':rejected.name,
            'sha256':sha256(rejected),'source':receipt['source'],
            'owner_deliverable':False,'reason':'Fresh extracted shipped-launcher verification failed'})
        raise
    write_json(output/'delivery-receipt.json',{'source':receipt['source'],'artifact':archive.name,
        'bytes':archive.stat().st_size,'sha256':sha256(archive),'fresh_extraction':fresh,'disposition':DISPOSITION,
        'native_worker_profile':receipt['native_worker_profile'],
        'delivery_decision':qualification.get('delivery_decision') if qualification is not None else None})
    return archive

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage',type=Path,required=True)
    parser.add_argument('--cache',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--package',action='store_true')
    parser.add_argument('--early-evaluator',action='store_true',help='Permit a labelled package only if all complete expedition gates pass and the sole failure is the retained five-vessel native timeout. Qualification still fails.')
    parser.add_argument('--donors',action='store_true')
    parser.add_argument('--native-worker-threads',type=int,choices=(1,2),default=2,
        help='Explicit stock Rapier worker profile; default 2 is unchanged. Profile 1 is independently qualified and distinctly labelled.')
    parser.add_argument('--suite',action='append',default=[])
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    report={'status':'RUNNING','disposition':DISPOSITION,'platform':platform.platform(),'results':[],
            'hardware_acceptance':False}
    try:
        executable,receipt=stage_project(args.stage,args.cache,args.native_worker_threads)
        report['source']=receipt['source']
        report['native_worker_profile']=receipt['native_worker_profile']
        assets=checked([sys.executable,args.stage/'tools/expedition/inventory_assets.py'],args.output/'selected-assets.log',120)
        report['results'].append(assets)
        report['selected_assets_verified']=assets['pass']
        if not assets['pass']: raise RuntimeError('Selected artwork inventory failed')
        base=[executable,'--headless','--audio-driver','Dummy','--path',str(args.stage)]
        imported=checked(base+['--editor','--import'],args.output/'import.log',600)
        report['results'].append(imported)
        if not imported['pass']: raise RuntimeError('Cumulative native import failed')
        # Persist original/generated bytes and exact field deltas before any
        # refusal. The canonical source manifest remains byte-for-byte intact.
        report['source_import_metadata']=record_source_import_metadata(
            args.stage,args.output/'source-import-diagnostics.json')
        record_import_metadata(args.stage)
        report['stage_integrity']=verify_stage(args.stage)
        suites=args.suite or [p.relative_to(args.stage).as_posix() for p in sorted((args.stage/'tests/expedition').glob('*.gd')) if 'render' not in p.name]
        if args.donors: suites+=DONOR_SUITES
        for suite in suites:
            log=args.output/(suite.replace('/','_')+'.log')
            campaign=suite in ('tests/expedition/habitat_native_campaign.gd','tests/expedition/habitat_application_campaign.gd')
            result=checked(base+['--script','res://'+suite],log,900 if campaign else 360)
            result['suite']=suite
            if suite=='tests/expedition/native_configuration_test.gd' and result['pass']:
                try:
                    report['native_worker_configuration']=native_configuration(log,receipt['native_worker_profile'])
                except (ValueError,KeyError,TypeError,RuntimeError) as error:
                    result['pass']=False
                    result['configuration_receipt_error']=str(error)
            report['results'].append(result)
            write_json(args.output/'qualification-progress.json',report)
        result=checked(base+[SCENE,'--','--expedition-smoke'],args.output/'application.log',180)
        report['results'].append(result)
        if result['pass']: report['application_smoke']=inspect_smoke(args.output/'application.log')
        # A test must not mutate source/native/config bytes and then have the
        # product manifest bless the changed stage as the tested candidate.
        report['stage_integrity_after_tests']=verify_stage(args.stage)
        if report['stage_integrity_after_tests'] != report['stage_integrity']:
            raise RuntimeError('Stage integrity changed while qualifying the application')
        report['status']='FAIL' if any(not x['pass'] for x in report['results']) else 'PASS'
        report['delivery_decision']=delivery_decision(report,args.early_evaluator)
        if args.package:
            if not report['delivery_decision']['allowed']:
                raise RuntimeError(report['delivery_decision']['reason'])
            receipt['delivery_decision']=report['delivery_decision']
            report['archive']=str(package(args.stage,executable,receipt,args.cache,args.output,report))
        if report['status']=='FAIL':
            report['error']='One or more qualification gates failed; any early evaluator preserves that disposition'
    except Exception as error:
        report['status']='FAIL';report['error']=str(error)
        import traceback
        traceback.print_exc()
    write_json(args.output/'qualification.json',report)
    print(json.dumps({k:v for k,v in report.items() if k!='results'},indent=2),flush=True)
    return 0 if report['status']=='PASS' else 1

if __name__=='__main__':
    raise SystemExit(main())

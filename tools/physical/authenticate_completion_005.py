"""Authenticate completed 005 CI reports and portable payloads without rerunning suites."""
from __future__ import annotations
import argparse
from datetime import datetime, timezone
import gzip
import hashlib
import io
import json
from pathlib import Path
import sys
import zipfile


def digest(data):
    return hashlib.sha256(data).hexdigest()


def checked(z, name, expected):
    data = z.read(name)
    assert digest(data) == expected['sha256'], name
    if 'bytes' in expected:
        assert len(data) == expected['bytes'], name
    return {'path': name, 'sha256': digest(data), 'bytes': len(data)}


def run(metadata, archive_root, output):
    output.mkdir(parents=True, exist_ok=True)
    result = {'schema_version': 1, 'recorded_utc': datetime.now(timezone.utc).isoformat(),
              'scope': 'Fresh byte and provenance authentication of completed CI; CI suite results are not new local replays',
              'disposition': 'EXPERIMENTAL_DRAFT_HOLD', 'owner_hardware_acceptance': 'NOT_RUN', 'artifacts': []}
    for a in metadata['artifacts']:
        p = archive_root / (str(a['id']) + '.zip')
        assert p.stat().st_size == a['size_in_bytes']
        with p.open('rb') as f:
            actual = hashlib.file_digest(f, 'sha256').hexdigest()
        assert actual == a['digest'].removeprefix('sha256:')
        row = {'artifact_id': a['id'], 'artifact_name': a['name'], 'artifact_sha256': actual,
               'source_commit': a['workflow_run']['head_sha'], 'run_id': a['workflow_run']['id'],
               'artifact_url': f"https://github.com/techrote/ENTROPY-STATION/actions/runs/{a['workflow_run']['id']}/artifacts/{a['id']}"}
        dst = output / str(a['id'])
        dst.mkdir(exist_ok=True)
        with zipfile.ZipFile(p) as z:
            ns = z.namelist()
            native = json.loads(z.read('native/native-candidate.json'))
            assert {(v['dimension'], v['role']) for v in native['files']} == {('2d','runtime'),('2d','editor'),('3d','runtime'),('3d','editor')}
            row['native_manifest_sha256'] = digest(z.read('native/native-candidate.json'))
            row['native_build'] = checked(z, 'native/' + native['build_receipt']['path'], native['build_receipt'])
            row['native_libraries'] = [checked(z, 'native/' + v['path'], v) for v in native['files']]
            row['source_witnesses_verified'] = len([checked(z, 'native/' + v['path'], v) for v in native['source_files']])
            build = json.loads(z.read('native/' + native['build_receipt']['path']))
            row.update(candidate=native['candidate_id'], runtime_version=native['runtime_version'], platform=native['platform'])
            app_name = 'application/core/qualification.json' if 'application/core/qualification.json' in ns else 'application/qualification.json'
            app = json.loads(z.read(app_name))
            assert app['source']['commit'] == row['source_commit']
            row['source_tree'] = app['source']['tree']
            row['core'] = {'status': app['status'], 'checks': sum(s['result']['checks'] for s in app['suites']),
                           'failures': sum(s['result']['failures'] for s in app['suites']),
                           'native_identity': [s['result'] for s in app['native_identity']]}
            collision = json.loads(z.read('collision/collision005-qualification.json'))
            assert collision['source']['commit'] == row['source_commit']
            row['full_collision'] = {k: collision[k] for k in ('checks','failures','incoming_velocity_failures')}
            oracle = json.loads(z.read('native-oracle/momentum-qualification.json'))
            row['native_original120'] = {k: oracle.get(k) for k in ('ccd_mode','checks','failed_checks','nominal_cases_pass','gyro_enabled_free_control_pass','gyro_disabled_negative_control_retained')}
            if 'application/momentum-runtime.json' in ns:
                m = json.loads(z.read('application/momentum-runtime.json'))
                assert m['native_candidate_sha256'] == row['native_manifest_sha256']
                assert m['core']['sha256'] == digest(z.read(app_name))
                row['actual_application'] = {'status': m['status'], 'required_failures': m['required_failures'],
                    'cases': [{'suite':c['suite'],'reciprocal':c['reciprocal_support'], 'checks':c['result']['checks'],
                               'failures':c['result']['failures'], 'required':c['required_zero_failures']} for c in m['cases']]}
            if 'support/support-native-matrix.json' in ns:
                support = json.loads(z.read('support/support-native-matrix.json'))
                row['support_matrix'] = {k:support.get(k) for k in ('status','checks','numerical_failures','incomplete')}
            export = json.loads(z.read('portable/export-qualification.json'))
            assert export['source']['commit'] == row['source_commit']
            portable_name = next(n for n in ns if n.endswith(export['archive']['file']))
            row['portable_archive'] = checked(z, portable_name, export['archive'])
            row['export_ci'] = {k:export.get(k) for k in ('status','extracted_from_zip','extracted_path_contains_spaces','exported_result','reciprocal_exported_result')}
            with zipfile.ZipFile(io.BytesIO(z.read(portable_name))) as package:
                mn = next(n for n in package.namelist() if n.endswith('/MANIFEST.json'))
                prefix = mn.removesuffix('MANIFEST.json')
                manifest = json.loads(package.read(mn))
                assert manifest['source']['commit'] == row['source_commit'] and manifest['source']['tree'] == row['source_tree']
                payload = [checked(package,prefix+n,e) for n,e in manifest['files'].items()]
                row['portable_payload_files_verified'] = len(payload)
                row['portable_executable_and_libraries'] = [v for v in payload if v['path'].endswith(('.exe','.x86_64','.so','.dll','.pck'))]
                row['launchers'] = [n for n in package.namelist() if n.endswith(('.bat','.sh')) and '/notices/' not in n]
            retained = []
            suffixes = ('/qualification.json','/momentum-runtime.json','/collision005-qualification.json','/native-candidate.json',
                        '/native-build.json','/momentum-qualification.json','/momentum-build.json','/support-native-matrix.json','/export-qualification.json')
            for n in ns:
                if n.endswith(suffixes):
                    data = z.read(n)
                    target = n.replace('/', '__') + '.gz'
                    (dst/target).write_bytes(gzip.compress(data, mtime=0))
                    retained.append({'original_path':n, 'sha256':digest(data),'bytes':len(data),'retained_gzip':str(a['id'])+'/'+target})
            row['retained_reports'] = retained
            row['authentication'] = 'PASS'
        result['artifacts'].append(row)
        (output/'authentication.json').write_text(json.dumps(result,indent=2)+'\n')
        print(json.dumps({'id':a['id'],'candidate':row['candidate'],'core':row['core']['checks'],
                          'collision':row['full_collision'],'actual':row.get('actual_application'),'original120':row['native_original120'],
                          'payload_files':row['portable_payload_files_verified']}),flush=True)
    return result


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--metadata',type=Path,required=True)
    p.add_argument('--archive-root',type=Path,required=True)
    p.add_argument('--output',type=Path,required=True)
    a=p.parse_args()
    run(json.loads(a.metadata.read_text()),a.archive_root,a.output)

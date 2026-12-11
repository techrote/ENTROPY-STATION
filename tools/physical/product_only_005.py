"""Repackage authenticated evaluator bytes as a directly runnable product artifact."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import urllib.error
import urllib.request
import zipfile


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def sha(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def api(path):
    return urllib.request.Request('https://api.github.com/repos/techrote/ENTROPY-STATION/' + path,
        headers={'Accept': 'application/vnd.github+json', 'Authorization': 'Bearer ' + os.environ['GITHUB_TOKEN'],
                 'X-GitHub-Api-Version': '2022-11-28'})


def download(config, output):
    with urllib.request.urlopen(api(f"actions/artifacts/{config['artifact_id']}")) as response:
        metadata = json.load(response)
    assert metadata['id'] == config['artifact_id'] and not metadata['expired']
    assert metadata['workflow_run']['id'] == config['run_id']
    assert metadata['workflow_run']['head_sha'] == config['source_commit']
    assert metadata['digest'] == 'sha256:' + config['sha256']
    assert metadata['size_in_bytes'] == config['bytes']
    try:
        response = urllib.request.build_opener(NoRedirect).open(api(f"actions/artifacts/{config['artifact_id']}/zip"))
    except urllib.error.HTTPError as error:
        if error.code != 302:
            raise
        # A fresh unauthenticated request avoids forwarding the GitHub token to blob storage.
        location = error.headers['Location']
        assert location.startswith('https://')
        response = urllib.request.urlopen(location)
    with response, output.open('wb') as stream:
        shutil.copyfileobj(response, stream, 1024 * 1024)
    assert output.stat().st_size == config['bytes'] and sha(output) == config['sha256']
    return metadata


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--config', type=Path, required=True)
    parser.add_argument('--platform', choices=['linux', 'windows'], required=True)
    parser.add_argument('--work', type=Path, required=True)
    parser.add_argument('--product', type=Path, required=True)
    parser.add_argument('--reports', type=Path, required=True)
    args = parser.parse_args()
    config = json.loads(args.config.read_text())[args.platform]
    assert config['global_physics_qualified'] is False and config['owner_hardware_acceptance'] == 'NOT_RUN'
    for directory in (args.work, args.product, args.reports):
        assert not directory.exists() or not any(directory.iterdir()), str(directory)
        directory.mkdir(parents=True, exist_ok=True)
    outer = args.work / 'upstream.zip'
    metadata = download(config, outer)
    (args.reports / 'upstream-artifact-metadata.json').write_text(json.dumps(metadata, indent=2) + '\n')
    with zipfile.ZipFile(outer) as archive:
        export = json.loads(archive.read('portable/export-qualification.json'))
        assert export['source']['commit'] == config['source_commit']
        assert export['platform'] == args.platform and export['status'] == 'PASS'
        ordinary = export['exported_result']
        reciprocal = export['reciprocal_exported_result']
        assert ordinary['checks'] == reciprocal['checks'] == 7
        assert ordinary['failures'] == reciprocal['failures'] == 0
        assert ordinary['reciprocal_support_active'] is False and reciprocal['reciprocal_support_active'] is True
        application = json.loads(archive.read('application/momentum-runtime.json'))
        collision = json.loads(archive.read('collision/collision005-qualification.json'))
        assert application['status'] == 'RUNTIME_REQUIRED_PASS'
        assert collision['checks'] == 3737 and collision['failures'] == config['retained_collision_failures']
        native_oracle = json.loads(archive.read('native-oracle/momentum-qualification.json'))
        assert native_oracle['checks'] == 120 and native_oracle['failed_checks'] == 2
        assert native_oracle['nominal_cases_pass'] and native_oracle['gyro_enabled_free_control_pass']
        assert native_oracle['gyro_disabled_negative_control_retained']
        names = [name for name in archive.namelist() if name.endswith(export['archive']['file'])]
        assert len(names) == 1
        inner = args.work / 'validated-portable.zip'
        with archive.open(names[0]) as source, inner.open('wb') as target:
            shutil.copyfileobj(source, target, 1024 * 1024)
        assert sha(inner) == export['archive']['sha256'] and inner.stat().st_size == export['archive']['bytes']
    with zipfile.ZipFile(inner) as package:
        manifests = [name for name in package.namelist() if name.endswith('/MANIFEST.json')]
        assert len(manifests) == 1
        manifest_name = manifests[0]
        prefix = manifest_name.removesuffix('MANIFEST.json')
        manifest = json.loads(package.read(manifest_name))
        assert manifest['source']['commit'] == config['source_commit']
        assert manifest['source']['tree'] == export['source']['tree']
        expected = set(manifest['files']) | {'MANIFEST.json'}
        actual = {name.removeprefix(prefix) for name in package.namelist() if not name.endswith('/')}
        assert actual == expected
        for name in sorted(expected):
            path = PurePosixPath(name)
            assert not path.is_absolute() and '..' not in path.parts
            data = package.read(prefix + name)
            if name != 'MANIFEST.json':
                entry = manifest['files'][name]
                assert hashlib.sha256(data).hexdigest() == entry['sha256']
                assert len(data) == entry['bytes']
            target = args.product / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            target.chmod(0o644)  # Match GitHub artifact's documented permission normalization.
    launcher = 'PLAY-RECIPROCAL-SUPPORT.bat' if args.platform == 'windows' else 'play-reciprocal-support.sh'
    executable = 'EntropyStation.exe' if args.platform == 'windows' else 'EntropyStation.x86_64'
    assert '--es-reciprocal-support' in (args.product / launcher).read_text()
    # The original Windows launcher waits for the GUI executable, whose stdout is
    # not a console pipe. Ask that same child to write its own engine log instead.
    engine_log = (args.reports / 'product-engine.log').resolve()
    smoke_args = ['--headless', '--fixed-fps', '60', '--log-file', str(engine_log), '--', '--physical-export-smoke']
    guide = '# ENTROPY STATION — scoped physical evaluator\n\nExperimental / Draft / HOLD. Owner hardware acceptance has not been run.\n\n'
    guide += 'Qualification smoke runs use headless mode. Visual/rendering observation and owner hardware acceptance have not been run.\n\n'
    guide += '## Run reciprocal support\n\n'
    if args.platform == 'windows':
        guide += 'Double-click **PLAY-RECIPROCAL-SUPPORT.bat** in this folder. Keep all files and folders together.\n\n'
        assert (args.product / launcher).read_bytes() == b'@echo off\r\ncd /d "%~dp0"\r\nstart "" /wait "%~dp0EntropyStation.exe" %* -- --es-reciprocal-support\r\n'
        command = ['cmd.exe', '/d', '/c', launcher, *smoke_args]
    else:
        guide += 'GitHub artifact ZIPs normalize file permissions. In this extracted folder run:\n\n```sh\nchmod +x EntropyStation.x86_64 play-reciprocal-support.sh\n./play-reciprocal-support.sh\n```\n\n'
        (args.product / executable).chmod(0o755)
        (args.product / launcher).chmod(0o755)
        command = ['./' + launcher, *smoke_args]
    guide += 'The ordinary 000PLAY.bat / play.sh launcher retains the unpaired support control. The reciprocal launcher enables the support mode used by the scoped application checks.\n\n'
    guide += ('## Known qualification boundary\n\nThe actual support population passes. The unchanged full application collision population retains '
              + str(config['retained_collision_failures']) + ' of 3737 adverse checks. '
              + config['additional_scientific_limits'] + '\n\nThis product is not globally physics-qualified. No tolerance or negative control was changed. '
              + 'Repackaging does not create a new physics result.\n\n')
    guide += 'Exact source, original artifact and payload hashes are in EVALUATOR-PROVENANCE.json. The original MANIFEST.json remains byte-for-byte unchanged. Full scientific evidence: ' + config['science_url'] + '\n'
    (args.product / '000-START-HERE.md').write_text(guide, encoding='utf-8')
    provenance = {'schema_version': 1, 'operation': 'PRODUCT_ONLY_REPACKAGING_NO_NATIVE_REBUILD',
        'disposition': 'EXPERIMENTAL_DRAFT_HOLD', 'physics_source': config['physical_source'],
        'upstream_source': export['source'], 'upstream_artifact': config,
        'original_portable_archive': export['archive'], 'original_manifest_sha256': sha(args.product / 'MANIFEST.json'),
        'original_payload_files_verified': len(manifest['files']), 'original_payload_bytes_changed': False,
        'packaging_source_commit': os.environ.get('GITHUB_SHA', 'LOCAL'),
        'required_launcher': launcher, 'linux_permission_restore_required': args.platform == 'linux',
        'qualification_scope': config['qualification_scope'],
        'campaign': config['campaign'], 'global_physics_qualified': False,
        'supplementary_scientific_evidence': config.get('supplementary_scientific_evidence', []),
        'owner_hardware_acceptance': config['owner_hardware_acceptance'],
        'launch_qualification_mode': 'HEADLESS_EXPORTED_ACTUAL_RECIPROCAL_LAUNCHER',
        'gui_rendering_observation': 'NOT_RUN'}
    (args.product / 'EVALUATOR-PROVENANCE.json').write_text(json.dumps(provenance, indent=2) + '\n')
    completed = subprocess.run(command, cwd=args.product.resolve(), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)
    (args.reports / 'product-reciprocal-launch.log').write_bytes(completed.stdout)
    attempt = {'command': command, 'cwd': str(args.product.resolve()), 'launcher_sha256': sha(args.product / launcher),
               'returncode': completed.returncode, 'windows_child_wait': args.platform == 'windows',
               'engine_log_exists': engine_log.is_file(), 'stdout_bytes': len(completed.stdout)}
    (args.reports / 'launch-attempt.json').write_text(json.dumps(attempt, indent=2) + '\n')
    assert engine_log.is_file(), 'The actual exported child did not write its requested engine log'
    engine_output = engine_log.read_bytes()
    rows = [json.loads(line.split(' ', 1)[1]) for line in engine_output.decode(errors='replace').splitlines()
            if line.startswith(('ES_PHYSICAL_RESULT ', 'ES_EXPORTED_RESULT '))]
    results = [row for row in rows if row.get('suite') == 'export']
    assert completed.returncode == 0 and len(results) == 1, engine_output.decode(errors='replace')
    result = results[0]
    assert result['checks'] == 7 and result['failures'] == 0 and result['reciprocal_support_active'] is True
    assert result['rapier_version_3d'] == reciprocal['rapier_version_3d']
    for name, expected_entry in manifest['files'].items():
        assert sha(args.product / name) == expected_entry['sha256'], 'Payload mutated by launch: ' + name
    files = {str(path.relative_to(args.product)).replace('\\', '/'): {'bytes': path.stat().st_size, 'sha256': sha(path)}
             for path in sorted(args.product.rglob('*')) if path.is_file()}
    product_manifest = {'schema_version': 1, 'original_manifest_unchanged': True,
        'provenance': 'EVALUATOR-PROVENANCE.json', 'files': files}
    (args.product / 'EVALUATOR-PRODUCT-MANIFEST.json').write_text(json.dumps(product_manifest, indent=2) + '\n')
    receipt = {'schema_version': 1, 'status': 'PRODUCT_REPACK_AND_LAUNCH_PASS', 'platform': args.platform,
        'upstream': config, 'product_manifest_sha256': sha(args.product / 'EVALUATOR-PRODUCT-MANIFEST.json'),
        'payload_files': len(files), 'source_payload_files': len(manifest['files']),
        'source_payload_bytes_changed': False, 'reciprocal_launcher': launcher,
        'launch_command': command, 'launch_result': result, 'returncode': completed.returncode,
        'headless': True, 'actual_reciprocal_launcher_used': True, 'ordinary_launcher_freshly_executed': False,
        'gui_rendering_observation': 'NOT_RUN', 'owner_hardware_acceptance': 'NOT_RUN',
        'launch_log_sha256': sha(args.reports / 'product-reciprocal-launch.log'),
        'engine_log_sha256': sha(engine_log),
        'qualification_scope': 'Packaging layout and unchanged launcher only; no new physics qualification'}
    (args.reports / 'repackage-receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
    print(json.dumps({key: receipt[key] for key in ('status', 'platform', 'source_payload_bytes_changed', 'payload_files')}))


if __name__ == '__main__':
    main()

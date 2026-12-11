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



def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + '\n', encoding='utf-8')


def extract_checked(archive_path, destination):
    destination.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive_path) as archive:
        for info in archive.infolist():
            relative = PurePosixPath(info.filename)
            if relative.is_absolute() or '..' in relative.parts:
                raise RuntimeError('Unsafe archive path')
        archive.extractall(destination)


def main():
    parser = argparse.ArgumentParser(description='D048 exact-source Windows native replay; no wrapper rebuild')
    parser.add_argument('--config', type=Path, required=True)
    parser.add_argument('--work', type=Path, required=True)
    parser.add_argument('--reports', type=Path, required=True)
    args = parser.parse_args()
    config = json.loads(args.config.read_text())
    root = args.work.resolve()
    if root.exists() and any(root.iterdir()):
        raise RuntimeError('Replay work must start empty')
    root.mkdir(parents=True, exist_ok=True)
    output = root / 'reports'
    output.mkdir()
    receipt = {'schema_version': 1, 'status': 'INCOMPLETE',
        'operation': 'D048_METADATA_ONLY_REPLAY_NO_WRAPPER_REBUILD',
        'disposition': 'EXPERIMENTAL_DRAFT_HOLD', 'upstream': config,
        'replay_checkout': os.environ.get('GITHUB_SHA', 'LOCAL'),
        'original_oracles_changed': False, 'native_selectors_reapplied': False,
        'owner_hardware_acceptance': 'NOT_RUN', 'commands': []}
    try:
        metadata = download(config, root / 'science.zip')
        write_json(output / 'upstream-artifact-metadata.json', metadata)
        upstream = root / 'upstream'
        extract_checked(root / 'science.zip', upstream)
        manifest = upstream / 'native/native-candidate.json'
        source_zip = upstream / 'native-source-work.zip'
        if sha(manifest) != config['native_candidate_sha256'] or sha(source_zip) != config['source_archive_sha256']:
            raise RuntimeError('Native manifest or source archive differs from authenticated D047 Windows artifact')
        shutil.copytree(upstream / 'advanced', output / 'original-windows-metadata-failure')
        for name in ('native-candidate.json', 'native-build.json', 'native-source-inventory.json'):
            path = upstream / 'native' / name
            if path.exists():
                shutil.copy2(path, output / name)
        source = root / 'source-work'
        extract_checked(source_zip, source)
        from native_momentum_binding_005 import authenticate_binding, canonical_rows, source_rows
        binding = authenticate_binding(manifest, source)
        if binding['build']['source']['commit'] != config['source_commit']:
            raise RuntimeError('Native build receipt names a different checkout')
        native = json.loads(manifest.read_text())
        for name in ('empty_contact_recycle', 'capsule_support_3d', 'capsule_empty_scope', 'ccd_spin_transport_3d', 'native_scheduling_changed'):
            if native[name] is not True:
                raise RuntimeError('Missing selected native flag: ' + name)
        for name in ('relative_rotation_3d', 'gap_continuation_3d'):
            if native[name] is not False:
                raise RuntimeError('Excluded native flag present: ' + name)
        expected = json.loads(Path(config['source_preparation']).read_text())['scoped-spin']
        actual = {name: {row['path']: row['sha256'] for row in binding['inventory'][name]} for name in expected}
        if actual != expected:
            raise RuntimeError('D047 generated native source differs from selected1039-file inventory')
        receipt['source_files_verified'] = sum(map(len, actual.values()))
        receipt['binding'] = binding['receipt']
        receipt['canonical_order_difference_only'] = {
            name: {'original_order_equal': source_rows(binding['roots'][name]) == rows,
                   'canonical_identity_equal': source_rows(binding['roots'][name]) == canonical_rows(rows)}
            for name, rows in binding['inventory'].items()}
        driver = Path(__file__).with_name('native_collision_operational_005.py')
        if sha(driver) != config['corrected_driver_sha256']:
            raise RuntimeError('Unexpected D048 driver source')
        receipt['corrected_driver_sha256'] = sha(driver)
        work = root / 'oracle-work'
        target = root / 'native-target'
        command = [os.sys.executable, str(driver), '--mode', 'capsule-bvh', '--cohort', 'operational',
            '--native-candidate', str(manifest), '--native-source-work', str(source),
            '--work', str(work), '--output', str(output / 'operational'), '--target', str(target),
            '--cache', str(root / 'cache'), '--jobs', '2']
        from run_lab import run_logged
        result = run_logged(command, output / 'driver.log', cwd=Path(__file__).resolve().parents[2], timeout=1800)
        receipt['commands'].append(result)
        report = json.loads((output / 'operational/operational-observations.json').read_text())
        if report.get('status') not in ('COMPLETE_ADVERSE', 'COMPLETE_BOUNDED_PASS') or report.get('checks') != 990 or report.get('scenario_count') != 198:
            raise RuntimeError('Original198/990 did not complete')
        if result['timed_out'] or result['returncode'] not in (0, 1) or report['incoming_control_failures']:
            raise RuntimeError('Original198/990 infrastructure or incoming-control failure')
        if (result['returncode'] == 0) != (report['failures'] == 0):
            raise RuntimeError('Original198/990 numerical ledger and exit disagree')
        receipt['operational'] = {k: report[k] for k in ('status', 'scenario_count', 'checks', 'failures', 'incoming_control_failures')}
        from native_collision_extra_cohorts_005 import run_additional_cohorts
        from native_collision_derived_geometry_005 import run_derived_geometry
        receipt['additional'] = run_additional_cohorts(work, output / 'operational', output / 'additional')
        receipt['geometry'] = run_derived_geometry(work, output / 'operational', output / 'geometry', target, 2)
        raw_paths = {'operational': output / 'operational/raw.log',
                     **{name: output / 'additional' / name / 'raw.log' for name in ('phase', 'support', 'frame')},
                     'capsule298': output / 'geometry/capsule298-raw.log'}
        receipt['cross_os_raw_equality'] = {}
        for name, path in raw_paths.items():
            actual_sha = sha(path)
            receipt['cross_os_raw_equality'][name] = {'sha256': actual_sha,
                'linux_sha256': config['linux_raw_sha256'][name],
                'equal': actual_sha == config['linux_raw_sha256'][name]}
        if not all(row['equal'] for row in receipt['cross_os_raw_equality'].values()):
            raise RuntimeError('Cross-OS selected raw trace differs; retain for scientific review')
        after = authenticate_binding(manifest, source)
        if after['receipt'] != binding['receipt']:
            raise RuntimeError('Upstream native source or libraries changed during replay')
        receipt['upstream_authenticated_unchanged_after'] = True
        failures = report['failures'] + sum(r['failures'] for r in receipt['additional']) + sum(r['failures'] for r in receipt['geometry'])
        receipt['status'] = 'COMPLETE_ADVERSE' if failures else 'COMPLETE_BOUNDED_PASS'
        receipt['failed_checks_across_separate_populations'] = failures
        write_json(output / 'replay-receipt.json', receipt)
        print(json.dumps({k: receipt[k] for k in ('status', 'source_files_verified', 'operational', 'additional', 'geometry')}, sort_keys=True))
        return int(failures > 0)
    except Exception as error:
        import traceback
        receipt['failure'] = str(error)
        (output / 'failure-traceback.txt').write_text(traceback.format_exc(), encoding='utf-8')
        raise
    finally:
        write_json(output / 'replay-receipt.json', receipt)
        args.reports.parent.mkdir(parents=True, exist_ok=True)
        shutil.copytree(output, args.reports, dirs_exist_ok=True)


if __name__ == '__main__':
    raise SystemExit(main())

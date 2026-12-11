"""Independent native identity, alpha and registered-clearance validation."""
from pathlib import Path
import hashlib
import json
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
manifest = json.loads((ROOT / 'world/districts/mooring_loom/assets.json').read_text())
geometry = json.loads((ROOT / manifest['geometry']).read_text())
checks = []
def check(name, passed, detail):
    checks.append({'name': name, 'pass': bool(passed), 'detail': detail})

check('geometry_identity', hashlib.sha256((ROOT / manifest['geometry']).read_bytes()).hexdigest() == manifest['geometry_sha256'], manifest['geometry'])
for asset in manifest['assets']:
    path = ROOT / asset['path']
    image = Image.open(path)
    check(asset['path'] + ':identity', hashlib.sha256(path.read_bytes()).hexdigest() == asset['sha256'], asset['sha256'])
    check(asset['path'] + ':native_dimensions', list(image.size) == asset['native_dimensions'], list(image.size))
    if asset['mode'] == 'RGBA':
        histogram = image.getchannel('A').histogram()
        check(asset['path'] + ':real_transparency', histogram[0] > 1000 and sum(histogram[128:]) > 1000, {'transparent_pixels': histogram[0], 'opaque_half_pixels': sum(histogram[128:])})
machines = {x['id']: x for x in geometry['machines']}
envelopes = geometry['actor_envelopes_px']
check('drone_duct_admission', envelopes['drone'][1] + 12 < 64 < envelopes['gyrocrate'][1], {'duct': 64, 'drone': envelopes['drone'][1], 'gyrocrate': envelopes['gyrocrate'][1]})
check('main_gate_actor_admission', envelopes['buggy'][1] + 12 < 160 < envelopes['spacecraft'][1], {'aperture': 160, 'buggy': envelopes['buggy'][1], 'spacecraft': envelopes['spacecraft'][1]})
lift = machines['salvage_lift']
check('lift_deck_registration', lift['closed_position'][1] - lift['size'][1]/2 == 1792 and lift['open_position'][1] - lift['size'][1]/2 == 1280, {'closed_top': lift['closed_position'][1] - 12, 'open_top': lift['open_position'][1] - 12})
check('two_real_pressure_openings', all(machines[x]['compartments'] == ['berth','gallery'] for x in ['main_gate','service_shutter']), 'Main gate and service shutter both link the same pressure graph')
check('inside_and_outside_controls', all(x in geometry['anchors'] for x in ['gate_control','gate_control_inside','service_control','service_control_inside']), 'All four side-specific anchors present')
check('qualified_gravity_metadata', next(x for x in geometry['regions'] if x['id']=='landing_field')['gravity_mps2']==[0,1.1] and next(x for x in geometry['regions'] if x['id']=='gallery')['gravity_mps2']==[0,3.2], 'Canvas m/s2; app maps to SI +y up')
result = {'schema':'es007.environment-source-validation.v1','pass':all(x['pass'] for x in checks),'passed':sum(x['pass'] for x in checks),'total':len(checks),'scope':'Native source identity/alpha and authored clearance contract, not actual gameplay traversal or hardware performance','checks':checks}
(ROOT / 'docs/reclamation/asset-validation.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({k: result[k] for k in ['pass','passed','total','scope']}))
raise SystemExit(0 if result['pass'] else 1)

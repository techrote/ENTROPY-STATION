"""Record native art and geometry identities without editing raster pixels."""
from pathlib import Path
import hashlib
import json
import subprocess
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
assets = []
for path in sorted((ROOT / 'art_source/reclamation').rglob('*.png')):
    image = Image.open(path)
    histogram = image.getchannel('A').histogram() if image.mode == 'RGBA' else None
    assets.append({
        'path': path.relative_to(ROOT).as_posix(),
        'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
        'git_blob': subprocess.check_output(['git', 'hash-object', str(path)], text=True).strip(),
        'native_dimensions': list(image.size), 'mode': image.mode,
        'alpha_zero_pixels': histogram[0] if histogram else 0,
        'alpha_nonzero_pixels': image.width * image.height - histogram[0] if histogram else image.width * image.height,
        'alpha_at_least_half_pixels': sum(histogram[128:]) if histogram else image.width * image.height,
        'bytes': path.stat().st_size,
    })
geometry = ROOT / 'world/districts/mooring_loom/geometry.json'
document = {
    'schema': 'es007.native-assets.v1',
    'art_direction_commit': 'af214954af2af851931a38e8d6fc15e8d0d3d7ca',
    'geometry': geometry.relative_to(ROOT).as_posix(),
    'geometry_sha256': hashlib.sha256(geometry.read_bytes()).hexdigest(),
    'asset_generation_record': 'art_source/reclamation/generation.json',
    'assets': assets,
    'normal_channel': 'shader image-space slope estimate; live 3D spindle uses geometric mesh normals',
    'emissive_channel': 'shader luminance/chroma proxy and explicitly authored live lamps; not calibrated photometry',
    'alpha_notes': 'Native generated RGBA preserved; runtime actor alpha cutoff 0.12 rejects low-opacity matte noise. No collision is inferred from alpha.',
    'gameplay_depth': 'none; background/foreground z are draw order only',
    'admission': 'experimental; actual cumulative qualification and owner acceptance separate',
}
(ROOT / 'world/districts/mooring_loom/assets.json').write_text(json.dumps(document, indent=2) + '\n')
print(json.dumps({'assets': len(assets), 'native_bytes': sum(x['bytes'] for x in assets), 'true_alpha_assets': sum(x['mode'] == 'RGBA' for x in assets)}))

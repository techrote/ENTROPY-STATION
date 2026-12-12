# The Fossil Exchange - optional external donor laboratory

This package contains three unchanged PNGs from [techrote/entsta-maps at f282718d1e9c7c8b7d2036788542c5c8253f7fd7](https://github.com/techrote/entsta-maps/tree/f282718d1e9c7c8b7d2036788542c5c8253f7fd7). It is an optional concept-art inspection fixture and remains outside the five selected exhibition environments.

The native canvas is 1536 x 1024 (3:2). The two game manifests use a 30 x 20 orthographic frame with a camera at (0,0,32). Every placement is **artistic and unmeasured**. The donor supplies no calibrated source camera, physical dimensions or geometric model.

## Load either art state

- [intact.json](intact.json): unchanged clean backing with the intact RGBA transit bridge.
- [breached.json](breached.json): the same backing with the breached RGBA transit bridge.
- [provenance.json](provenance.json): exact source paths, blobs, SHA-256 hashes, header facts, donor alpha receipts and retained limitations.
- [asset_index.json](asset_index.json): byte sizes and SHA-256 for all seven other package files.

Use the ordinary layered renderer's load_manifest API with either res://content/architecture/donor_fossil_exchange/intact.json or res://content/architecture/donor_fossil_exchange/breached.json. No renderer source change is required.

Both layers use unlit baked sRGB artwork. The backing is opaque at depth12/parallax0.35. The bridge is cutout at depth-1.2/parallax1.12 with threshold0.42. Neither bridge PNG contains any alpha255 pixels, so explicit coverage mode matters. The comparison probe also renders the original straight-alpha blend behavior.

There are no normal, depth, emissive, roughness, material-mask or ambient-occlusion maps. There are no colliders, doors, machinery anchors, traversal connections or authoritative events. A visually continuous deck does not establish a traversable surface.

## Keep the adverse art results visible

The extracted bridge adds a left ramp compared with the original flattened concept. The clean backing reconstructs hidden structure by inference. The breached edit redraws details at both terminal connections and retains the ramp discrepancy. Independent plane parallax can expose these registration seams further.

This is suitable for an art-state comparison, not a qualified seamless structural-damage swap. These files have not been warped, cropped, resized, repaired or repainted during game intake. The donor's exact prompts and comparison records remain available at the pinned source links in provenance.json.

## Validate bytes and actual rendering

Validate both real manifests explicitly; the validator's ordinary environment.json discovery intentionally does not select this optional package:

~~~sh
python addons/entropy_authoring/validate_environment.py --project . --verify-index \
  content/architecture/donor_fossil_exchange/intact.json \
  content/architecture/donor_fossil_exchange/breached.json
~~~

After the ordinary Godot import step, run the actual rendered probe with a display backend:

~~~sh
ES_VISUAL_EVIDENCE_DIR=/absolute/output/donor \
godot --path . --audio-driver Dummy --rendering-method forward_plus \
  --rendering-driver vulkan --script tests/visual/compositor-donor-render.gd
~~~

The probe authenticates exact Git blob bytes, recounts alpha coverage, selects eroded body/aperture sample points, and checks genuine 3D markers behind and in front of the bridge. It saves ten full-frame images, five side-by-side comparison plates and compositor-donor-render.json. Blend/cutout, black/white mattes and artistic parallax retain useful adverse evidence. Headless mode exits2 with SKIP. Software Vulkan can qualify pixel behavior; it does not qualify the target hardware frame rate.

Detailed probe design: [compositor donor notes](../../../presentation/layered/donor-fossil-exchange.md).

## Provenance and rights

The donor identifies its originals and edits as ImageGen output, with exact prompts preserved upstream. This intake is authorized by the project's owner. No general public LICENSE file exists at the pinned donor revision; no additional redistribution license is asserted here.

PNG source bytes total 4,478,614 bytes. Native image dimensions and byte hashes were checked during intake. Runtime rendered qualification is recorded separately with its exact game source commit and adapter.

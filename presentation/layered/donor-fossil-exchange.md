# Independent art donor: Fossil Exchange rendering probe

This optional laboratory fixture exercises three exact PNGs from [techrote/entsta-maps at f282718d1e9c7c8b7d2036788542c5c8253f7fd7](https://github.com/techrote/entsta-maps/tree/f282718d1e9c7c8b7d2036788542c5c8253f7fd7). It is outside the five selected exhibition environments. The donor calls the result a concept study; its source plates remain unchanged.

## Compatibility decision

The 1536×1024 canvases have a 3:2 aspect ratio. The game fixture places them on 30×20 planes with an orthographic camera at (0,0,32). These are **unmeasured artistic coordinates**, not physical dimensions recovered from the image. Backing depth12/parallax0.35 and bridge depth−1.2/parallax1.12 create a useful composition experiment; neither establishes true architecture or traversal. There are no collision proxies, authoritative doors or machinery, normal maps, reconstructed depth maps, or invented emissive channels.

Both bridge PNGs have genuine transparency but **no fully opaque alpha255 pixels**. The intact plate has 1,385,860 alpha0 pixels and 187,004 partial-alpha pixels. The breached plate has 1,391,991 alpha0 pixels and 180,873 partial-alpha pixels. Structural occlusion uses an explicit cutout threshold0.42. An ordinary opaque material would fill the entire canvas, while blended transparency has different edge coverage and ordering behavior. The laboratory saves a cutout/blend comparison instead of silently treating them as equivalent.

The source is baked artwork, so the fixture uses unlit sRGB colour. It does not claim a physical light response. Exact independent Blender exemplars exercise the calibrated normal/depth/emissive pipeline elsewhere.

## Exact bytes and rights record

| Game fixture asset | Donor source Git blob |
|---|---|
| clean_backing.png | 7a40857a35f618e15418d4742dcf81dd5c4bce5b |
| bridge_intact.png | f969c223931dfb18c39828a5f037e88322b484f0 |
| bridge_breached.png | a6df858a4ae26adbd8e40587a83631c72bbbe37d |

The test computes SHA1 over the exact Git blob header plus file bytes, rather than trusting renamed files or a manifest's stated provenance. A re-encoded, resized, edited, or differently sourced file fails authentication.

The donor identifies the artwork as original ImageGen output and retains its exact prompts. Its revision has no general public LICENSE file. Project-authorized donor intake must retain that truthful provenance; this test does not invent a redistribution license or certify rights beyond the owner's project authorization.

Primary donor records:

- [Layer separation and alpha verification](https://github.com/techrote/entsta-maps/blob/f282718d1e9c7c8b7d2036788542c5c8253f7fd7/experiments/layer-separation/2026-12-11T0020Z-fossil-exchange/README.md).
- [Breached variant and retained discrepancies](https://github.com/techrote/entsta-maps/blob/f282718d1e9c7c8b7d2036788542c5c8253f7fd7/experiments/layer-variations/2026-12-11T0040Z-fossil-exchange-bridge-breach/README.md).

## Retained adverse results

The extracted intact bridge adds a visible left ramp relative to the original flattened concept. The clean backing reconstructs previously concealed architecture by inference. The breached variant changes details at both terminal connections despite the original edit prompt. These deviations are visible in the donor's comparison sheets and remain present in this fixture.

The variant is therefore suitable for a diagnostic art toggle, **not a proven seamless damage-state transition**. The probe records left/right terminal differences and saves actual pan comparisons that may expose the registration seam. It does not repair or crop away these results. The deck's visual continuity does not establish a traversable surface.

## Reproducible rendered probe

Run from the project with an actual display backend:

~~~sh
ES_VISUAL_EVIDENCE_DIR=/absolute/output/donor \
godot --path . --audio-driver Dummy \
  --script tests/visual/compositor-donor-render.gd
~~~

A software Vulkan/Xvfb run qualifies pixel behavior only. Headless mode exits2 with SKIP and generates no rendered-pass claim. A 120-second internal watchdog records the current capture phase if the suite stalls.

Required fixture files live in content/architecture/donor_fossil_exchange: the three PNGs above and intact.json/breached.json. The PNG source bytes are immutable. The two manifests are game-side artistic placement records.

The test:

- Authenticates the exact three Git blobs and both native canvas dimensions.
- Recounts source alpha values and verifies the donor's 120×55 opening region: zero pixels below alpha16 intact, 5,720 breached.
- Erodes the source masks to choose robust body and aperture sample positions, away from filtered edges or thin mullions.
- Loads the real JSON paths into the reusable compositor; checks native aspect, two layers, no colliders, no auxiliary maps and unlit art.
- Renders intact/breached composites, actors behind the bridge, then actors in front. Five readback samples per target check actual depth rejection and visibility.
- Compares upper architecture, records terminal differences, and saves cutout/blend and black/white alpha-matte comparisons.
- Captures both directions of artistic parallax and checks a 0.001-unit continuous camera increment.
- Records engine, display, renderer, source identities, source alpha statistics, exact sample coordinates and all assertions in compositor-donor-render.json.

The ordinary renderer supplies the actual depth testing. Test markers are plain 3D boxes and never collision bodies. Camera logical coordinates are normalized into actual capture dimensions before pixel sampling.

## Evidence inventory and status

The suite produces ten full-frame PNGs, five side-by-side readback plates and one JSON receipt:

| Captures | Purpose |
|---|---|
| 01–02; comparison-variants | Intact/breached artwork with no markers |
| 03–05; comparison-actor-depth | Body occlusion, aperture visibility and front actor depth |
| 06; comparison-cutout-blend | Explicit alpha coverage alternatives |
| 07–08; comparison-alpha-mattes | Genuine transparent coverage against black and white |
| 09–10; comparison-artistic-parallax | Independent plane motion and retained connection seams |

This source checkpoint introduces the probe while the executor is offline. **Execution is pending integration of the exact donor fixture and an actual rendered CI run.** A later result must identify the game source commit, donor revision, renderer and retained JSON receipt. No hardware frame-rate result follows from this test.

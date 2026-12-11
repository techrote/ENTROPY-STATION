# ES-006 registered layer foundry

The **Places That Remember** collection adds five original locations at their native
source resolutions. Two are deliberately intimate interiors. The selected output is a
combination of recovered backing, a registration-locked stationary occluder and
independently presented machinery. The ES-002 collection and its geometric auxiliary
maps remain intact.

This is a reproducible *asset construction* pipeline, followed by independent pixel
validation and a separate runtime qualification. It is not an automatic conversion of
an image into physical geometry. The supplied traversal metres, layer distances and
machinery pivots are authored stage data. The generated source paintings have no
calibrated metric depth or recovered normal maps.

## Selected locations

| ID | Native frame | Authored extent | Principal interaction | Static foreground |
|---|---:|---:|---|---|
| `low_bell_bunks` | 1774 × 887 | 8.87 × 4.435 m | Source-registered privacy cloth | Stair banisters |
| `inversion_clinic` | 1536 × 1024 | 12.8 × 8.533333 m | Rolling metal divider and genuine partial-coverage glass | Near cutaway hull rim |
| `white_keel_yard` | 1672 × 941 | 41.8 × 23.525 m | Original crane components articulated about authored pivots | Near service guardrail |
| `brine_conservatory` | 1536 × 1024 | 15.36 × 10.24 m | Dry/frost colour state with invariant coverage | Near workbench and cloth |
| `cartographers_wake` | 1752 × 897 | 17.52 × 8.97 m | Open, smoked and covered instrument inserts | Doorway trim |

The authored scale is chosen for legible characters and sensible location contrast. It
is not an observation of physical dimensions in an unknown source camera. Low-Bell's
upper sleeping tier genuinely has low screen-space clearance; the traversal sidecar
uses a crouching fixture rather than making the whole room implausibly large.

## Exact inputs and reproducibility

The selected atlas is `techrote/entsta-maps` at commit
`b869b974a8019cb95cbaee1d43e79c7a55f35321`, tree
`9c7b4b6463b29422937ca12d57f313078ed1f7b1`. It contains the later Violet Weir separation
study as well as the 17 concepts observed at mission intake. Each `source.png` is a
byte-for-byte copy of its selected atlas original. Its Git blob and SHA-256 appear in
the package's `production.json`.

The three new generated repair donors are retained in `art_source/006_donors/`, together
with their exact input crop bytes, prompts, native dimensions and SHA-256 values. Two
repair the hidden surfaces beneath the human-room props. The third removes the Clinic
partition's cast shadow, which extends beyond the first prop crop. The generator was
the built-in ImageGen tool; it did not expose a model revision. The stochastic image
generation itself is not claimed byte reproducible. Selection of the retained donor
and its deterministic bounded compositing are reproducible.

Run from the game repository root with Python, Pillow 13.0.0 and NumPy 2.3.5:

```sh
python3 tools/art006_build.py --atlas /path/to/pinned/entsta-maps
python3 tools/art006_validate.py --output evidence/es006-assets.json --previews evidence/es006-assets
```

`--only low_bell_bunks` (or another stable ID) rebuilds one pack. The builder authenticates
every selected source blob before use. A successful rebuild does not overwrite the
independently owned machinery or spatial sidecars. It preserves later authored camera,
extent, anchor, connection and lighting metadata in an existing environment manifest.

The native source and runtime layers are retained at the original dimensions. Contact
sheets under `art_source/006_qa/` are intentionally reduced *diagnostic* images; they are
never runtime textures. `asset_index.json` authenticates the curated PNG files.

## Layer construction and registration

**Direct source extraction** is used for the two human-room carriers, the White Keel
crane components, Cartographer's hardware and stationary occluders. Their RGB comes
from the original source pixels at their original coordinates. Hand-authored coverage
mattes delimit the silhouettes. Cartographer's cool slate contamination is rejected
with a bounded colour selection and connected-component cleanup; small enclosed metal
rivets are retained. Its intentional ring and inset apertures are explicitly clear.

Independent interior texture witnesses verify the extracted pixels against the source.
They are not the edge vertices used to draw masks and are not residuals measured on an
affine transform's fitting points. There is no affine fit in the selected crane or
instrument. This proves source-frame correspondence; it does **not** prove perfect
matting, inferred 3D shape or camera calibration.

The earlier White Keel donor's 2.77 px training-landmark RMS is retained as rejected
registration evidence in the atlas. ES-006 does not promote it to independent accuracy.
Instead, the selected mechanism uses the original deployed image, divided into base,
inner boom, outer boom, cylinder and hook. Authored image pivots are `(237,803)`,
`(371,671)` and `(569,707)`. Runtime motion is a bounded planar presentation rig with
explicit mechanical interface state; it is not a recovered 3D crane or a Rapier solver.
The atlas folded endpoint is not used to claim continuous interpolation.

Brine's dry/frost pair deliberately retains the atlas's common-coverage donor. The
original branch shape was redrawn by that donor; native framing does not make it exact
source registration. The package says **approximate**, preserves the protected pot and
lower stem, and makes no independent source-silhouette qualification claim. Specks
outside the documented component window are removed identically from both states.

**Stationary source occluders** are a distinct case. Their pixels remain in the backing
painting and are also drawn at the foreground depth with identical projection and
parallax. This restores correct occlusion of live actors at a fixed source registration.
It must not be advertised as a movable extracted object. Independent offset, camera
orbit and layer parallax are forbidden until a hidden backing is authored. The
metadata records that limitation. The controlled camera translates continuously within
an inset source window; it does not expose invented overscan.

## Local backing and shadow policy

Every package publishes `repair_coverage.png`. Outside its nonzero support,
`backing.png` must be byte-identical to `source.png`. The validator checks every pixel,
not a few favourable samples. Targeted donor crops are placed into their original
source-frame rectangles and used only within the silhouette/shadow support and its
finite blending collar. Boundary blending is calculated in linear light. The remainder
of each environment is not regenerated.

The concealed surface is an artistic reconstruction. Existing seams and texture in
the protected region stay exact; the hidden floor, wall or furniture under the removed
object cannot be called recovered geometry. The art leaves suitable exposed material
for the selected bounded transforms, but does not establish arbitrary parallax.

Shadows are separate from movable colour. The selected White Keel runtime uses
pose-dependent planar shadow projections. The other contact plates are labelled
artistic approximations. No sun-position reconstruction, physically calibrated shadow,
glass refraction, pressure membrane simulation or measured material optics is claimed.
The Clinic's old baked divider shadow is actually removed; its replacement is a
separate layer that can follow the accepted graphical position.

## Alpha, material state and auxiliary channels

PNG colour is sRGB with straight alpha. Colour beneath exactly zero alpha is cleared to
zero, preventing hidden matte colour from leaking through filtered sampling. Static
opaque carriers use their native-frame silhouette; translucent inserts use explicit
coverage. Fine crane wires and Brine foliage retain fractional edges. Dark and light
matte contact sheets are supplied for visual review alongside the numerical checks.

Brine colour states use one common alpha mask. At a midpoint, interpolate the two RGB
values in linear light and composite the result exactly once. Drawing two half-opacity
near-opaque sprites is an intentional regression control: it reduces coverage by nearly
one quarter. The selected policy preserves coverage and the protected pot/low stem.

Cartographer's ring is fully open in every state. Its separate insert can be open,
opaque or approximately half-coverage. Black/white and shifted-background controls
measure the digital source-over backdrop response in linear RGB. This is a coverage
measurement, not a physical transmission experiment. The Clinic wire glass is likewise
an authored digital coverage texture inside the original panel opening; its diamond
wire pattern is explicitly procedural, not an inferred optical surface.

No generated imagery receives a metric depth channel or a recovered geometric normal
map. The ES-002 Blender foundry remains the route for geometric normals and positions:
render all passes from the same authored camera, record scene and recipe identity, and
validate the maps with the existing importer.

These five packs instead carry explicit **artist-authored planar response controls**.
`art_source/006_controls.json` describes broad source-frame regions, chosen unit vectors,
roughness values, categorical material colours and local lamp ellipses. The deterministic
`tools/art006_controls.py` renders those declarations at the native source dimensions.
It never estimates geometry from source RGB. Soft region boundaries avoid false fine
surface detail; roughness and emission are artistic gains, not measured materials or
radiance. Material regions are available in diagnostics and assign no physical material.

Both static planes preserve the full baked beauty (`baked_preserve=1`) and add a modest
0.20–0.28 light response. The additive compositor `set_relight_strength` API controls
that response independently of normal slope and leaves pre-existing defaults unchanged.
Set its multiplier and the emission multiplier to zero for the neutral source reference;
specular response also becomes zero. A moving light can then be compared with the same
unchanged source texture. `auxiliary_controls.json` records the exact recipe and renderer
hashes and the artistic classification. There is deliberately no metric depth map.

## Qualification and integration

`tools/art006_validate.py` reads the shipped bytes independently of the builder. It
checks original identity, dimensions, hashes, alpha and invisible RGB, protected-region
changes, stationary registration constraints, interior source witnesses, coverage
invariance, material endpoints and optical-insert backdrop response. It records every
failure. The first 128/130 run caught a one-pixel hidden RGB contaminant and an inset
antialias collar outside its declared mutation window; the failed receipt is preserved
as `art_source/006_qa/assets-initial-fail.json`. The corrective change clips the mutation
to the inset and clears RGB after coverage quantization.

`content/environments_006/catalogue.json` joins each existing v2 environment manifest to
its machinery and spatial sidecars. The original compositor requires no environment-
specific implementation change. All accepted commands and snapshots enter through the
machinery presentation interface; presentation never becomes the habitat authority.
The separate spatial fixture supplies independently authored collision and navigation,
explicitly labelled as built-in Godot evaluation geometry.

Offline asset results, native runtime tests, software-rendered captures and physical
owner hardware acceptance are separate gates. A green pixel receipt is not a shipping
game or a hardware frame-time claim. The disposition remains **Experimental / Draft /
HOLD**.

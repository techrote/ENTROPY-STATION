# Selected orbital collection — foundry qualification

**Disposition: Experimental / Draft / HOLD.** Five original environment packs have been rendered at 1920×1080 with the same frozen Blender recipe, validated against their actual source files, converted to qualified float depth textures, and imported by the pinned Godot 4.7.2 toolchain. This report records the foundry boundary. The integrated exhibition's rendered appearance, streaming behavior and hardware performance remain separate qualification results.

The machine-readable companion is [selected_collection.json](evidence/selected_collection.json). It binds each pack to its immutable Git commit and tree, manifest and asset-index blobs, exact rendering recipe, camera calibration and Actions receipts. The [environment art bible](../content/architecture/README.md) describes the original locations and their accumulated construction histories; the [authoring instructions](../addons/entropy_authoring/README.md) explain how to introduce another pack without editing renderer source.

## Selected source and artwork

The selected recipe is `art_source/build_orbitals.py`, revision **ES-FOUNDRY-002.3**, SHA-256 `8f22307a33a49cc2fc27d8fb6a937bf28fb82a1a61fac9fa4de640c4953ae5a6`. The frozen source checkpoint is [bb5c5f6](https://github.com/techrote/ENTROPY-STATION/commit/bb5c5f6c333699015a2ab8d150c62fc48eb3079a). Its data-output correction precedes every selected full-HD render.

All selected renders used official Blender 4.3.2, Cycles CPU, two render threads, 32 samples and OpenImageDenoise. The official archive SHA-256 is `4da1c956673c0485e63054e563ee69198cc8f80d8157dd7592dffc8a6a5592e6`. Rendering times below are offline production timings for one complete five-layer environment; they say nothing about game frame rate.

| Original location | Source camera | Authored source objects | Offline seconds | Indexed pack bytes | Immutable art commit |
| --- | --- | ---: | ---: | ---: | --- |
| The Ossuary Conduit | Side orthographic | 506 | 311.735 | 15,488,505 | [a6b0290](https://github.com/techrote/ENTROPY-STATION/commit/a6b02901901a040fff07a7f11016947f89b95792) |
| The Weight of Lost Suns | Side orthographic | 556 | 286.777 | 13,781,706 | [e1d99d3](https://github.com/techrote/ENTROPY-STATION/commit/e1d99d37f69e09f6bdd3a78062f2281b1d6a9485) |
| A House Without Breath | Side orthographic | 408 | 198.594 | 16,422,164 | [d5c7502](https://github.com/techrote/ENTROPY-STATION/commit/d5c75023f8bdc723a411d5cd62f324de3999128e) |
| The Unwritten Organ | Oblique orthographic | 265 | 174.124 | 18,181,730 | [b3e955d](https://github.com/techrote/ENTROPY-STATION/commit/b3e955de21f9b53e527c548f75eda136bb61e138) |
| The Broken Meridian | Perspective | 540 | 196.421 | 13,200,361 | [0cf9207](https://github.com/techrote/ENTROPY-STATION/commit/0cf920767e069a24bf7db906e2914214dbf31766) |

Each environment contains one independently supplied original AI-assisted radiance painting and four independently rendered Blender collections: remote structure, architecture, infrastructure and foreground. The paintings retain their native 1672×941 dimensions and exact SHA-256 provenance. They are unlit remote imagery; there are no invented geometric auxiliary maps for those paintings.

The twenty Blender colour layers are genuine RGBA images at 1920×1080. Each has a camera-space RGB normal map, authored geometric depth, emissive texture and roughness AOV. Each pack also contains collision/proxy geometry, entry and exit anchors, light descriptors, spatial FX descriptors, a traversal envelope and links to its two adjacent locations. The five connection graphs form a reversible exhibition circuit. Traversal and FX source identities explicitly say `visual_mock`; these descriptors do not claim integration with authoritative physics or habitat simulation.

Three interiors use an orthographic camera at [0, 0, 32] aimed at the origin. The Vault uses the actual Blender camera at [7.5, 3, 32], with its normal export transformed into that camera's orthonormal basis. The exterior is actually rendered in perspective with a vertical field of view of 31.417275658 degrees, rather than merely receiving a perspective label. All target-plane extents are 32×18 metres. Per-layer plane positions and parallax remain authored display quantities; the geometry-derived depth maps have separately declared offset ranges.

The selected artifacts are from [run 48685014961](https://github.com/techrote/ENTROPY-STATION/actions/runs/48685014961) and [recovery run 48686497702](https://github.com/techrote/ENTROPY-STATION/actions/runs/48686497702). The first run's overall result is **failure** because Hangar and Vault could not fetch the upstream checksum text (HTTP 403); its three completed art jobs succeeded. Recovery used the independently authenticated archive digest and reran only the two missing environments. Both recovery jobs succeeded. Every selected job completed render, actual-file validation, depth conversion, import presets, native engine import and isolated artifact publication.

Each art commit preserves six JSON receipts under `art_source/evidence/foundry-RUN_ID/ENVIRONMENT_ID/`: toolchain acquisition, source intake, render timing, depth conversion, import presets and manifest/index validation. The native import console log is retained by Actions, not as a tracked file in those Git trees.

## Image correctness and precision

The beauty channel is explicitly `baked_lit_color`: Cycles illumination and AgX tone mapping are already present. It is not pure albedo. The renderer can add controlled dynamic response from the normal and roughness channels, but cannot undo baked lights or reconstruct hidden surfaces. Emissive PNGs are tone-mapped sRGB emission with separately authored runtime gain, not radiometric HDR measurements.

Data passes use an explicitly neutral transform: **Raw, look None, exposure 0, gamma 1**. An independent probe of the earlier recipe found that selecting Raw alone inherited scene contrast and exposure, turning the intended encoded normal (0.5, 0.5, 1) into bytes (172, 172, 189). That result was rejected. The selected recipe produces (128, 128, 255), and the material witness (0.65, 1, 0) produces (166, 255, 0). Both adverse and corrected PNGs and numeric receipts are retained in the compositor evidence directories.

| Boundary | Observed result | Evidence |
| --- | --- | --- |
| Blender PNG alpha | Raw RGB (179,31,11) remains unchanged at alpha 255 and 64; AgX differs by at most one code value. Straight-alpha PNG output is correct. | [Alpha witness](../tests/visual/compositor-evidence/alpha-probe/alpha-file-witness.json) |
| Earlier non-neutral data transform | Maximum error 67 byte values; explicitly failed. | [Adverse data receipt](../tests/visual/compositor-evidence/data-output-before-neutralization/verified-pixels.json) |
| Selected neutral data transform | Exact expected rounded RGB values; maximum half-code rounding difference. | [Corrected data receipt](../tests/visual/compositor-evidence/data-output-neutral/verified-pixels.json) |
| Actual oblique camera normals | World X, Y and Z surfaces map to expected camera-basis RGB within one byte. | [Oblique basis receipt](../tests/visual/compositor-evidence/oblique-normal-basis/verified-pixels.json) |
| Godot PNG16 import | Adjacent 16-bit source depth values collapse into RGB8 steps. It cannot support a range/65535 runtime precision claim. | [Native texture witness](evidence/texture_precision_godot_4_7_2.json) |
| Godot float EXR import | Single-channel Image FORMAT_RF (8), with mipmaps, preserves adjacent 32768/65535 and 32769/65535 values. Witness maximum absolute float error: 3.492510725067177e-10. | [Native texture witness](evidence/texture_precision_godot_4_7_2.json) |
| Full-RGB normal import | The intentionally non-reconstructible witness (31,113,59) survives all three channels. Automatic RG normal compression is disabled. | [Native texture witness](evidence/texture_precision_godot_4_7_2.json) |

The independent compositor receipts above are present at exact integration commit [6d9340c](https://github.com/techrote/ENTROPY-STATION/tree/6d9340c8f93c60e07857b0e63bd4e10a71578b00/tests/visual/compositor-evidence). They test actual Blender file output and actual Godot image import. They do not measure sustained hardware rendering.

`art_source/convert_depth.py` decodes the retained PNG16 values and writes their normalized values into lossless ZIP OpenEXR FLOAT R. Its source SHA-256 is `b88ba395f84e456101074df0cb6c57f4d5459ce2fa31d8b59e601006dc0cf5d0`. It performs no geometric inference, resampling or colour conversion. Every selected manifest references these EXRs and records the original PNG and resulting EXR hashes. Depth precision is bounded first by the authored metre range divided by 65535 and then by float32 rounding. Texture filtering, finite mesh subdivision and layer-edge coverage still limit any displayed displacement.

Optional `extract_auxiliary.py` extraction adds source-derived AO and material masks without rerendering the beauty recipe or pretending the radiance painting has geometry. A 640×360, eight-sample pilot extracted all four Blender collections in 15.317 seconds and passed index validation. Material R stores shader metalness; G is the emissive-material flag; B is the calcium/ceramic-material flag. AO sees only its independently rendered collection. This optional workflow is qualified separately in [optional_auxiliary_qualification.json](evidence/optional_auxiliary_qualification.json); these extra maps are not silently added to every selected pack.

## Import, authoring and publication

The additive version 2 schema leaves the shared baseline schema intact and retains version 1 support. The Python validator checks actual image headers and dimensions, declared colour spaces, channel alignment, numeric bounds, cameras, auxiliary provenance, lights, FX, traversal and proxy references. Asset-index verification checks every referenced asset against bounded local paths, byte lengths and SHA-256 hashes. Encoded traversal, malformed paths, symlink escapes and unsafe metadata destinations are rejected.

The Godot authoring dock provides a single viewport for the whole environment, a validated manifest loader, layer visibility and solo controls, auxiliary-channel views, continuous camera pan and moving-light controls. Invalid preview requests preserve the last valid environment. Loading a manifest, authoring its descriptors and adding a catalogue row are sufficient to introduce another environment; no renderer code is required.

The committed source follow-up is [aaac09f](https://github.com/techrote/ENTROPY-STATION/commit/aaac09fb5c0f3c726dcab099451840bb1565b116). Before the executor outage, the corresponding local implementation passed 35 Python validation tests, 12 data-pipeline tests and 29 native Godot importer checks. The connector recovery reproduces those changes, with two GDScript helpers placed at file end; the parent integration reruns its gates on the exact committed source. These local counts are not a substitute for that final source-bound receipt.

Import presets preserve full RGB camera normals and linear data. They enable mipmaps, disable automatic 3D policy changes and normal RG reconstruction, and use lossless PNG import and uncompressed float EXR import. Alpha-border correction applies to colour/emissive textures, not to numeric data. Presets update only the metadata parameter section, preserving existing resource UIDs and remap paths. Source image bytes stay unchanged.

The integration order is: apply reviewed presets, perform native engine import, check presets for drift, run functional/render tests, and verify the source commit/tree and tracked dirty state again. At parent checkpoint 8afdbd0, the only tracked shared painting metadata was the original orbital vista and it still carried default importer settings. That file must be pinned to the reviewed policy before a clean source qualification. The other four shared painting remaps can be generated before import; publishing their completed remaps also makes the imported layout easier to reproduce.

The portable packager reads project files from canonical Git blobs with `git cat-file --batch`, which avoids Windows newline conversion. It verifies each copied blob after the portable smoke, rejects changed source identity, and hashes generated native import caches in the package manifest. Those caches are generated inputs, not claimed Git source bytes. The engine is re-extracted from the verified official archive. The evaluator's source commit, tree, qualification status and target-hardware status remain explicit.

## Storage and visual review

The five pack indexes total **77,074,466 bytes** across 130 files. The five shared paintings add **12,329,085 bytes**: **89,403,551 bytes** combined (about 85.3 MiB), excluding import metadata and evidence. This deliberately exceeds the initial soft 60 MB aim. Twenty full-HD colour plates, eighty selected auxiliary maps and twenty retained depth witnesses provide a useful five-environment collection and a reproducible precision boundary.

Retained PNG16 depth sources occupy 4,296,838 bytes; the selected float EXRs occupy 4,558,316 bytes. The source PNGs need not be decoded during gameplay. No temporary Blender caches or intermediate full-scene files are included. Editable procedural recipes and seeds reproduce the source geometry; optional `--save-blend` output belongs in an authoring archive rather than the normal game tree.

The validator's conservative all-RGBA-with-mipmaps estimate is 229,575,211 bytes per fully loaded environment. It is an estimate, not measured VRAM residency: actual channel formats, active quality, cache policy and engine resources affect residency. Streaming and resource retirement should be judged through the integrated renderer's counters and a native hardware run. Reducing artwork or removing depth-aware features solely because software rendering is slow is not supported by these measurements.

The initial 480-pixel procedural corridor had repetitive panels and ribs with insufficient focal hierarchy. Its adverse rendered revision remains available at [51662f2](https://github.com/techrote/ENTROPY-STATION/tree/51662f2d5c06bfd2548f2cffc678f043186e3d04/content/architecture). Subsequent work opened large asymmetrical apertures, added damaged nested seals and retrofit clusters, reduced blanket foreground obstruction and integrated separately authored radiance vistas. A later wood-grain appearance came from object-normalized texture coordinates; world-metre Geometry.Position coordinates, smaller pitting and cooler graphite surfaces replaced it. Earlier source checkpoints remain in Git for comparison.

The full-HD Ossuary alpha composite and individual Habitat, Hangar, Vault and exterior source layers have been visually inspected. The foregrounds contain real openings and sparse independent occluders. The remaining art review must use the integrated captures: the Habitat's regular remote cell frame may compete with its vista, and the Vault's large radial mechanism needs assessment at actual presentation lighting and actor scale. A clean alpha layer alone does not establish that the final composition is successful.

No foundry timing qualifies the Windows 11 / Ryzen 5600X / TITAN RTX 1080p target. The draft keeps that hardware acceptance open and preserves the distinction between offline CPU production, native headless correctness, software-rendered comparisons and actual accelerated game-frame measurements.

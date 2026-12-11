# Selected orbital collection — foundry qualification

**Disposition: Experimental / Draft / HOLD.** Five original layered environment packs are selected. Ossuary, Hangar and Exterior use the frozen ES-FOUNDRY-002.3 recipe; Habitat and Vault use the additive, authenticated ES-FOUNDRY-002.4-HV1 refinement. All Blender plates are 1920×1080, rendered with 32 samples and qualified linear auxiliary output. The two refinements were selected after the parent and foundry specialist independently reviewed actual Godot before/after captures.

The machine-readable [selected_collection.json](evidence/selected_collection.json) binds the current packs to exact commits, trees, manifest/index blobs, recipe hashes, camera calibration and receipts. It preserves the superseded Habitat/Vault selection separately. The [environment art bible](../content/architecture/README.md) describes the original locations; the [authoring instructions](../addons/entropy_authoring/README.md) explain how to introduce another pack without changing renderer source.

## Selected source and artwork

The frozen base is `art_source/build_orbitals.py`, **ES-FOUNDRY-002.3**, SHA-256 `8f22307a33a49cc2fc27d8fb6a937bf28fb82a1a61fac9fa4de640c4953ae5a6`, source checkpoint [bb5c5f6](https://github.com/techrote/ENTROPY-STATION/commit/bb5c5f6c333699015a2ab8d150c62fc48eb3079a). Its neutral data-output correction precedes every selected full-HD render.

Habitat and Vault use `art_source/refine_habitat_vault.py`, **ES-FOUNDRY-002.4-HV1**, SHA-256 `cf47954bdbf8a8e9dcc9b34d4ff7843f2682abcacc7f03baf2c960738ce64675`, source checkpoint [9b63e55](https://github.com/techrote/ENTROPY-STATION/commit/9b63e55a6ebc0fb0d877ee2c2350e1e1cbae7cae). The wrapper authenticates the frozen base before importing it. It changes source geometry, local materials and artistic lighting while retaining exact camera, straight-alpha and neutral normal/depth export. The base and wrapper remain unchanged after selection.

All selected renders used official Blender 4.3.2, Cycles CPU, two render threads, 32 samples and OpenImageDenoise. The archive digest is `4da1c956673c0485e63054e563ee69198cc8f80d8157dd7592dffc8a6a5592e6`. The following times measure offline production, not game frame rate. The recipe's object counter counts mesh constructions; it excludes curve primitives, cameras and lights.

| Original location | Source camera | Recipe-counted meshes | Offline seconds | Indexed pack bytes | Selected asset commit |
| --- | --- | ---: | ---: | ---: | --- |
| The Ossuary Conduit | Side orthographic | 506 | 311.735 | 15,488,505 | [a6b0290](https://github.com/techrote/ENTROPY-STATION/commit/a6b02901901a040fff07a7f11016947f89b95792) |
| The Weight of Lost Suns | Side orthographic | 556 | 286.777 | 13,781,706 | [e1d99d3](https://github.com/techrote/ENTROPY-STATION/commit/e1d99d37f69e09f6bdd3a78062f2281b1d6a9485) |
| A House Without Breath | Side orthographic | 205 | 136.934 | 12,829,462 | [fb21505](https://github.com/techrote/ENTROPY-STATION/commit/fb215057c7260e44eb1716f6933f0d48859183aa) |
| The Unwritten Organ | Oblique orthographic | 194 | 166.131 | 14,463,871 | [fb21505](https://github.com/techrote/ENTROPY-STATION/commit/fb215057c7260e44eb1716f6933f0d48859183aa) |
| The Broken Meridian | Perspective | 540 | 196.421 | 13,200,361 | [0cf9207](https://github.com/techrote/ENTROPY-STATION/commit/0cf920767e069a24bf7db906e2914214dbf31766) |

Each environment contains one original AI-assisted radiance painting and four independently rendered Blender collections: remote structure, architecture, infrastructure and foreground. Paintings retain their native 1672×941 pixels and exact provenance; they receive no inferred normals or metric depth. The twenty Blender colour plates are genuine transparent RGBA at 1920×1080, each with camera-space RGB normals, authored geometric depth, emissive and roughness channels.

Each pack includes independent proxy geometry, anchors, local lights, spatial FX regions, traversal bounds and links to adjacent locations. The exhibition circuit is reversible. Traversal and FX identities explicitly say `visual_mock`; no authoritative physics or habitat integration is asserted.

Three interiors use orthographic cameras at [0,0,32]. The Vault uses the actual oblique camera at [7.5,3,32], with normals transformed into its orthonormal basis. Exterior geometry is actually rendered in perspective at vertical FOV 31.417275658 degrees. Target-plane extents are 32×18 metres. Plane positions and parallax are authored display quantities; geometric depth offsets have independent declared ranges.

## Artistic review and preservation of adverse results

The original Habitat's regular hexagonal grid obscured its refuge vista. The original Vault's bright radial wheel and repeated lamps read as decorative machinery. Their exact actual-Godot images remain at [6967b614](https://github.com/techrote/ENTROPY-STATION/tree/6967b6148d8f93e7a39e0bd6e6fc142c4469b4ce/presentation/exhibition/evidence/run-48689913664/exhibition), with original pack commits retained in `superseded_packs`.

The selected Habitat uses broken offset pressure fragments, sparse mismatched service repairs and mineral growth around broad openings. The selected Vault uses unequal shadowed cradle limbs, spalled lamellae and localized failed service harnesses. The large luminous wheel and repeating button array are removed. The cold focal aperture remains in the original radiance painting, without invented auxiliary geometry.

| Comparison | Selected exact image | Actual preview source |
| --- | --- | --- |
| Habitat | [Full-HD Godot capture](evidence/refinement-48693282954/pressure_habitat/godot-comparison/03-pressure_habitat.png) | `aaed3eba361d833589998d0e393383569ee6abae`, tree `6153e79db624a4a07841e411a3e2c8894760993b` |
| Vault | [Full-HD Godot capture](evidence/refinement-48693282954/biomechanical_vault/godot-comparison/04-biomechanical_vault.png) | `971746791ba8124a138cccc84501075bbd2c91f9`, tree `384a590eecbc72bfa1e8ee0c9ff2b16894a9a74d` |

Both captures are actual Godot 4.7.2 Forward+ through Mesa llvmpipe Vulkan at 1920×1080. Each capture receipt reports five layers, 21 textures, ten plane triangles, no per-layer full-resolution viewports and zero render-suite failures. This is software-rendered artistic evidence, not hardware performance acceptance. Captures precede the metadata-only anchor correction; their layer pixels, lights and projection are unchanged by that correction.

The parent and foundry specialist selected both revisions after viewing the full-resolution frames. Their dark edges preserve the distant focal composition. Procedural foreground surfaces still have less microdetail than the painted radiance; this remains an artistic limitation. No foreground brightening was applied merely to reveal source geometry.

Earlier adverse corridor art at [51662f2](https://github.com/techrote/ENTROPY-STATION/tree/51662f2d5c06bfd2548f2cffc678f043186e3d04/content/architecture) preserves the repetitive low-detail first pass. A later wood-grain defect caused by object-normalized texture coordinates was corrected using world-metre Geometry.Position coordinates, finer pitting and cooler graphite surfaces. Those source checkpoints remain in Git.

## Image correctness and precision

Beauty is explicitly `baked_lit_color`: Cycles lighting and AgX tone mapping are already present. Dynamic normal/roughness response is an artistic relighting approximation. It does not undo baked illumination or recover hidden surfaces. Emissive PNGs are tone-mapped sRGB with independent runtime gain, not calibrated HDR radiometry. Separate collections do not receive cross-collection baked shadows.

Data output is explicitly **Raw, look None, exposure 0, gamma 1**. An independent earlier probe showed that Raw alone inherited scene contrast/exposure and corrupted RGB normals. The incorrect outputs are preserved alongside the corrected witness.

| Boundary | Observed result | Evidence |
| --- | --- | --- |
| Blender PNG alpha | Raw RGB (179,31,11) remains unchanged at alpha 255 and 64; AgX differs by at most one code. PNG output is straight alpha. | [Alpha witness](../tests/visual/compositor-evidence/alpha-probe/alpha-file-witness.json) |
| Rejected data transform | Intended encoded normal (0.5,0.5,1) became (172,172,189); maximum error 67 byte values. | [Adverse data receipt](../tests/visual/compositor-evidence/data-output-before-neutralization/verified-pixels.json) |
| Neutral data transform | Encoded normal becomes (128,128,255); material witness (0.65,1,0) becomes (166,255,0). | [Corrected data receipt](../tests/visual/compositor-evidence/data-output-neutral/verified-pixels.json) |
| Oblique camera normals | Authored world X/Y/Z planes match expected camera-basis values within one byte. | [Oblique basis receipt](../tests/visual/compositor-evidence/oblique-normal-basis/verified-pixels.json) |
| PNG16 native import | Adjacent source depth values collapse into RGB8 steps. | [Godot texture witness](evidence/texture_precision_godot_4_7_2.json) |
| Float EXR native import | Image FORMAT_RF (8) with mipmaps preserves adjacent 32768/65535 and 32769/65535 values; maximum witness error 3.492510725067177e-10. | [Godot texture witness](evidence/texture_precision_godot_4_7_2.json) |
| RGB normal import | Deliberately non-reconstructible RGB (31,113,59) survives all three channels; automatic RG normal compression is disabled. | [Godot texture witness](evidence/texture_precision_godot_4_7_2.json) |

`convert_depth.py`, SHA-256 `b88ba395f84e456101074df0cb6c57f4d5459ce2fa31d8b59e601006dc0cf5d0`, converts retained PNG16 integers divided by 65535 to lossless ZIP FLOAT-R OpenEXR. It performs no geometric inference, resampling or colour transform. Every selected manifest references EXR and retains source/destination digests. Precision is bounded by source range/65535, float32 rounding, filtering and coverage. Runtime tessellated displacement remains an optional diagnostic approximation, disabled in the ordinary exhibition.

Optional AO/material extraction was qualified separately on a 640×360 eight-sample pilot: four collections in 15.317 seconds with validated indices. Material R is shader metalness, G the emissive-material flag and B the calcium/ceramic flag; AO sees only its own collection. The [optional auxiliary receipt](evidence/optional_auxiliary_qualification.json) does not claim these additional channels were generated for the refined full-HD packs.

## Authoring metadata and independent proxies

`finalize_refinement_selection.py` authenticates the frozen recipes and every indexed file before editing. It changes only `environment.json` and its index entry, recording 25 unchanged non-manifest indexed files per refined pack. The updated selected receipt binds the resulting metadata to an exact committed tree. Re-running calibration is idempotent.

| Authoring reference | Habitat | Vault |
| --- | --- | --- |
| Machinery service-controller origin | [-11.8,-2.91,0.02] m | [-10.7,-3.7,-0.15] m |
| Catwalk deck center | [0,-5.8,-0.6] m | [0,-5.8,-0.4] m |
| Nominal deck size | [32,0.38,1.2] m | [32,0.38,1.2] m |
| Nominal deck top | Y = -5.61 m | Y = -5.61 m |
| Grating nominal top | Y = -5.545 m | Y = -5.545 m |
| Explicit visual-mock floor | Y = -5.5 m | Y = -5.5 m |
| Visual clearance above grating | 0.045 m | 0.045 m |

These are authored source dimensions before edge bevel, not measurements inferred from pixels. Each catwalk has 96 grating bars at 0.33 m spacing, nominal size [0.09,0.07,0.1] m. The floor remains a free-float/visual-mock reference. Existing independent proxies are approximate authoring intent; no authoritative collision/contact simulation is claimed.

The additive environment v2 schema preserves shared baseline v1 compatibility. Validation covers actual image headers/dimensions, colour spaces, data alignment, finite numeric bounds, cameras, provenance, lights, FX, traversal and proxy references. Indexed file verification checks paths, byte counts and SHA-256. Malformed paths, encoded traversal, symlink escapes and unsafe metadata destinations are rejected. Invalid Godot authoring-preview requests preserve the last valid environment.

The dock uses one viewport for the whole environment, with layer solo/visibility, auxiliary views, continuous camera pan, local lighting and statistics. Another environment requires a manifest, assets and a catalogue row; it does not require renderer changes.

## Import and publication qualification

Reviewed import presets preserve full RGB camera normals and linear data, enable mipmaps, disable automatic 3D overrides, use lossless PNG and uncompressed float EXR, and apply alpha-border correction only to colour/emissive data. They preserve native UID/remap sections and never alter source pixels.

The first three selected original art jobs and the two-job recovery completed actual-file validation, conversion, presets and native Godot import. The selected refinement run [48693282954](https://github.com/techrote/ENTROPY-STATION/actions/runs/48693282954) completed the same gates plus actual Godot comparison for both packs. Its evidence directories force-commit native import/render logs and complete intake receipts.

Earlier failures remain documented: initial archive requests returned HTTP 403; a bounded prefetch with a transparent project User-Agent and the same authenticated digest resolved acquisition. The next run rendered both packs successfully but Godot scanned Blender startup `.blend` files in the temporary tool cache. Creating `out/.gdignore` before acquisition corrected this pipeline defect. No rendered layer or map was discarded to conceal a data failure.

The parent native pipeline at [6ec2fd6](https://github.com/techrote/ENTROPY-STATION/commit/6ec2fd6cc1343fe866edc85b5ae132d78b790e9e) passed Windows and Linux with the prior art selection. The final combined refined selection must receive its own parent source-bound qualification and package receipt; these foundry gates do not substitute for it.

Windows diagnosis established that 137 `.import` files could appear modified in Git status despite identical raw bytes, canonical Git blob IDs, index entries and empty diffs. Both index-refresh attempts retained that false stat result. The [complete byte proof](https://github.com/techrote/ENTROPY-STATION/tree/a236ab2424a0f06763b5d51e26d5b1f6c2e0ff69/art_source/evidence/windows-import-48691109465/windows-import-diagnosis) is preserved. The parent now checks canonical hashes of every tracked source file against HEAD, independently verifies the index, and retains status as an observation. This enforces source integrity rather than accepting dirty source.

Portable packaging reads canonical Git blobs through `git cat-file --batch`, verifies copied blobs, retains generated-cache hashes and re-extracts the authenticated engine archive. This avoids Windows newline conversion and keeps source identity distinct from native generated imports.

## Storage and remaining boundaries

The current selection contains 69,763,905 indexed pack bytes plus 12,329,085 shared radiance bytes: **82,092,990 bytes** combined (78.29 MiB), excluding native import metadata and evidence. It contains 130 indexed files, twenty transparent Blender plates and five shared paintings. The revised Habitat/Vault reduce stored art size while retaining full-HD maps and independent layers. This remains above the initial soft 60 MB aim.

Depth storage is 3,493,715 source PNG16 bytes and 3,475,211 selected float EXR bytes. Retained PNG sources need not be decoded during gameplay. No temporary Blender cache or intermediate scene dump is committed; the authenticated recipes and seeds remain editable/reproducible. Optional `.blend` archives can be retained separately by authors.

The conservative RGBA-with-mipmaps estimate is about 229,575,211 bytes per environment; actual native formats and cache policy affect residency. It is not driver-reported VRAM. Parent integration owns texture residency, transition pacing, retirement and long-duration presentation qualification.

The reference Windows 11 / Ryzen 5600X / TITAN RTX 1080p 60 FPS target and scaling toward 120 FPS remain unqualified by foundry CPU production, headless import or llvmpipe comparison. These evidence classes remain explicitly separate. The draft preserves visual features and exposes quality controls for a genuine accelerated hardware run.

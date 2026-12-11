# ENTROPY STATION — ES-LAYERED-VISUAL-RENAISSANCE-002

## Delivered candidate

**The Sepulchral Anchorage is a functioning five-location visual exhibition with a reusable layered renderer, an original art collection, an authoring/import workflow, live actors and spatial effects.** The selected product remains **Experimental / Draft / HOLD** in [draft PR #2](https://github.com/techrote/ENTROPY-STATION/pull/2). No merge is authorized or performed.

| Identity | Selected value |
| --- | --- |
| Product branch | `renaissance/layered-visual-002` |
| Product commit | [5bfd274c4b246b636493f83805b0adccfd10a3c1](https://github.com/techrote/ENTROPY-STATION/commit/5bfd274c4b246b636493f83805b0adccfd10a3c1) |
| Product tree | `b5435d71d769793507e77a0de493beb6ae2f362e` |
| Shared baseline | `fec78b6c98a73dccdd9aba3788146ea461a96e4c` |
| Baseline tree | `cb54ad3a2e657c4a6f86ae836f1ad038da82a2b5` |
| Engine | Official Godot 4.7.2, `ed1daf0bf001b61586d9930840f2f1394092c079` |
| Canonical source inventory | 716 tracked files; SHA256 `fc0a4f455d9b007bc9595a83d7b9e2fa336a3f06981cacd6f2358cb6d3fb7ea5` |
| Product source copied into each evaluator | 696 files, canonical Git content |
| Owner performance target | Windows 11, Ryzen 5 5600X, TITAN RTX, 1920×1080, Forward+/Vulkan; sustained 60 FPS and scaling toward 120 FPS |
| Hardware acceptance | **Not measured or granted** by these CI results |

This report and its consolidated evidence live on a separate recovery branch. They do not move or change the selected product. The product source archive is [available at the exact selected commit](https://github.com/techrote/ENTROPY-STATION/archive/5bfd274c4b246b636493f83805b0adccfd10a3c1.zip).

Exactly three specialists contributed: compositor/relighting, foundry/authoring, and spatial FX/performance. The parent integrated the exhibition, selected and reviewed the artwork, qualified source and packages, and reconciled delivery. Work remained within the visual mission; shared engine/backend ownership remains with mission 001.

## Portable evaluators

The [final native delivery run](https://github.com/techrote/ENTROPY-STATION/actions/runs/48704471111) passed on both operating systems.

| Package | Download | Download size | Fresh verified payload |
| --- | --- | ---: | ---: |
| Windows x64 | [Artifact 16482414487](https://github.com/techrote/ENTROPY-STATION/actions/runs/48704471111/artifacts/16482414487) | 290,683,446 bytes | 1,024 files / 608,224,760 bytes |
| Linux x64 | [Artifact 16483216934](https://github.com/techrote/ENTROPY-STATION/actions/runs/48704471111/artifacts/16483216934) | 282,574,069 bytes | 1,023 files / 573,559,797 bytes |

The payload counts exclude `MANIFEST.json` itself. Download sizes refer to GitHub's outer artifact; the evaluator is an inner ZIP in its `delivery/` directory. Extract that ZIP completely, then run `000PLAY.bat` or `000PLAY.sh`. The package includes the authenticated native engine, source project, native imports and notices. Godot, Blender and export templates need not be installed.

The Windows inner file is `ENTROPY-STATION-Visual002-Windows-x64-5bfd274c4b24.zip`, SHA256:

```text
0236595ef2faf17703cdd819399dd500211e672e2058f4828ab3eb8faac13244
```

The Linux inner file is `ENTROPY-STATION-Visual002-Linux-x64-5bfd274c4b24.zip`, SHA256:

```text
c8efd897124d21322548916ad6ce375a44facd671baa194923dd8fdf10f8d6f3
```

Both native jobs passed 21 qualification groups with zero engine errors. The verifier then freshly extracted each archive into a path containing spaces and invoked the actual shipped launcher from an unrelated working directory. All five argument witnesses survived unchanged; six actual packaged scene/streaming checks passed. The root and embedded project identities match the selected source/tree. All 696 selected source files have matching SHA256s between platforms.

These actual launcher witnesses use the fixed `--portable-smoke` diagnostic path. Windows ran on Windows Server 2022. They establish native loading, extraction, quoting and scene availability; they do not establish ordinary graphical Windows startup or TITAN RTX frame rate. The ordinary launcher retains the graphical executable, Forward+/Vulkan and the exhibition scene. [Launcher scope and reproduction](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/exhibition/PORTABLE-LAUNCHER-QUALIFICATION.md).

## Original environmental collection

Each selected location has five independently composited layers: one original painted radiance background and four transparent Blender-derived structural layers. The structural layers carry registered colour, camera-space normals, emission, roughness and float depth. Their positions, projections and auxiliary data come from authored source geometry. The painted radiance background supplies no invented normal, emissive or metric-depth channel.

| Location | Projection | Selected visual identity |
| --- | --- | --- |
| The Ossuary Conduit | Side orthographic | Ancient pressure-service ribs, cable routes and repairs around machinery of uncertain purpose |
| The Weight of Lost Suns | Side orthographic | A monumental salvage hangar, large machinery and later infrastructure attached to much older structures |
| A House Without Breath | Side orthographic | A deserted, overgrown refuge framed by a broken pressure diaphragm and mineralized repairs |
| The Unwritten Organ | Authored oblique orthographic | An asymmetric machinery cradle inside an unfamiliar biomechanical vault |
| The Broken Meridian | Perspective | A fractured docking spur and open view across immense orbital ruins, with sparse trusses and couplings |

The collection contains twenty independently rendered transparent structural plates at 1920×1080 and five retained original AI radiance images at 1672×941. The source images are not upscaled and presented as higher-resolution originals. Their native dimensions remain in the manifests. Registered pack assets occupy 67,728,636 bytes; shared paintings occupy 12,329,085 bytes; the combined selected art is 80,057,721 bytes, excluding import metadata and review evidence. This exceeds the initial soft 60 MB aim, with the actual cost explicitly retained.

The recipes use Blender 4.3.2, 32 samples and OIDN with two threads. The base recipe is frozen; additive recipes reproduce the selected Habitat/Vault and exterior refinements without rewriting the base. Seeds, source camera calibration, physical reference dimensions, manifests, index hashes and before/after captures are retained. Reproducible recipe inputs do not imply byte-identical denoised output on every CPU/toolchain.

The refinement passes made substantive compositional changes: repeated habitat framing and lamps gave way to broken pressure structure and open domestic space; the vault's bright radial motif became a darker asymmetric cradle; the exterior's dense vertical fence became sparse fractured docking structure. Matched captures preserve the earlier versions. The foreground pieces remain simpler than the painted vistas, and the live astronaut/tug remain presentation exemplars.

[Exact selected pack trees and recipes](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/exhibition/ASSET_SELECTION.json), [foundry qualification](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/art_source/QUALIFICATION-002.md), [Habitat/Vault refinement](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/art_source/HABITAT-VAULT-REFINEMENT.md), [exterior refinement](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/art_source/APPROACH-REFINEMENT.md).

Four generated backgrounds retain their full prompts. The exterior's exact original prompt was not recoverable; its provenance explicitly says `summary_only`, preserves the original PNG and its hashes, and does not claim deterministic regeneration from a paraphrase. Public project licensing remains unselected; the provenance records are not a substitute for a licence grant.

## Renderer and visual behaviour

The selected architecture uses depth-tested textured 3D carriers. Environmental detail remains predominantly pre-rendered while live models, particles, lights and proxy geometry share the scene depth buffer. No full-resolution SubViewport is allocated for each environmental layer. A selected ordinary scene uses five carriers, ten carrier triangles and 21 unique textures; these figures exclude live actors, FX and other scene geometry.

Opaque, cutout and blended coverage are explicit. Cutout foregrounds write ordinary depth: a solid bulkhead hides a character or plume, while an aperture reveals it. Ordering is deterministic. The selected structural packs use cutout coverage; their painted backgrounds are opaque. The shader discards rejected cutout pixels before auxiliary-map fetches. The ordinary Lit path does not fetch the optional depth texture per fragment. These are verified source properties, not unmeasured GPU speedup claims.

Sector space uses metres, +X right, +Y up and +Z out of the XY plane. Carrier depth is defined in the authored camera frame. Side and oblique environments use authenticated orthographic camera calibration; the exterior uses its authored perspective FOV and carrier scaling so separately rendered layers register at the reference camera. Camera and parallax transforms stay floating-point. The rendered fractional-motion witness distinguishes all sixteen positions at 0.1 source-pixel increments (0.0016666667 m per step; 0–0.025 m total); its deliberately rounded control holds thirteen steps.

Normal response, emissive strength, ambient fill, local illumination and approximate proxy shadows are adjustable. Colour is declared sRGB; normals, masks and depth use linear data handling. The art contains baked illumination, so dynamic relighting is an artistic approximation rather than recovered physical reflectance. Emission textures are tone-mapped sRGB with authored gain, not calibrated radiometric HDR.

Optional depth reconstruction is experimental and disabled in normal presentation. Linear signed offsets are encoded with declared ranges and references. The renderer reconstructs a bounded tessellated surface along the authored camera rays. It cannot recover hidden geometry, repair every silhouette or make monocular estimates metric. Independent collision and interaction proxies remain separate.

Source PNG16 depth is retained for provenance. The actual native precision work found that source PNG bit depth alone did not preserve runtime channel precision. The foundry therefore converts exact integer/65535 values to single-channel float32 ZIP EXR and pins an uncompressed float import. Native tests check adjacent depth samples, all normal channels and mipmaps.

[Renderer contract and alternatives](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/layered/README.md), [selected shader work review](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/layered/SHADER-WORK-REVIEW-002.md).

The architecture comparison distinguishes implemented evidence from design assessment. Rendered probes compare coverage modes, relighting, data spaces, plain carriers versus reconstructed depth and shadow proxies. Per-layer full-resolution viewports and fragment-written depth impostors were assessed but not implemented and benchmarked as full competing products.

## Exhibition, laboratory and authoring

The ordinary exhibition has accessible passage controls and a quality selector. Diagnostic controls are optional. The visual laboratory exposes individual layers, auxiliary views, normal/emission response, exposure, ambient light, zoom, survey light, experimental depth, effect families, resource estimates and frame observations.

| Control | Behaviour |
| --- | --- |
| A/D or Left/Right | Horizontal traversal |
| W/S or Up/Down | Vertical float |
| Z/X | Actor movement through the authored depth interval |
| Mouse | Survey-light aim |
| Q/E | Previous/next environment |
| F1 or Tab | Visual laboratory |
| L | Survey light toggle |
| Space | Pause visual fixtures |
| C | Presentation chrome |
| Escape | Close lab or cancel a benchmark safely |

`VISUAL_LAB.bat` / `.sh` starts with diagnostics open. The astronaut is an explicit visual fixture; its movement does not resolve the collision proxies. Those proxies are integration data for the physical mission.

Non-Lit inspection uses a neutral display with unit exposure, linear tone mapping and no glow, fog or colour adjustment. Actors and FX are hidden during inspection. Returning to Lit restores the user's requested quality, exposure and effects. Actual normal/depth readbacks match independent neutral references byte-for-byte. Views remain composited and filtered, not a raw texel inspector. Emissive inspection shows the scaled response and can clip above display white; depth codes use each layer's declared range.

The Entropy Orbital Foundry EditorPlugin has one shared preview viewport with its own World3D. Its actual map selector follows the same reversible neutral-display principle, without a hard dependency on the presentation module. Valid reloads, rejected unsafe input and Clear preserve the selected control state appropriately. A vertical scroll container makes the final layer rows and complete report reachable at the default narrow dock size. Shared `project.godot` is unchanged.

An additional environment requires reviewed assets, a versioned manifest and a catalogue entry, not renderer source edits. The v2 schema is addon-owned, preserving the shared baseline schema. Validation checks dimensions, alpha and colour-space declarations, projection/calibration, references, layers, anchors, FX/traversal metadata, indexes and provenance. Unsafe paths and invalid input are rejected while the last valid preview survives.

[Authoring guide](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/addons/entropy_authoring/README.md), [actual EditorPlugin qualification](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/addons/entropy_authoring/QUALIFICATION-002.md), [exhibition usage](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/exhibition/README.md).

## Spatial FX and sibling interfaces

The augmentation system includes sparks and arcs, gas/steam, smoke and fog, thrusters, plasma-like emission, debris, holograms, distortion, dust and machinery light pulses. These are spatial effects with declared regions and budgets. Quality changes preserve every selected artwork layer and original resolution, while reducing optional effect/shadow work. Full enables the most expensive authored options, including local volumetric atmosphere, refraction and 2× MSAA.

SILT-9 is an original live survey/salvage tug in the exterior: 44 mesh instances, 37 unique mesh resources, eight explicit materials, one label and one work lamp. Its two exhaust regions use 192/124/66 particles at Full/Balanced/Performance, with two nozzle lights plus the work lamp. Effects-off keeps the hull and disables nozzle emission and illumination, including luminous lamp glass. Inspection hides the complete craft. Leaving the exterior retires the model, pose and exhaust resources.

The real exhibition exposes source configuration, completed hull snapshot submission and separate tug statistics. Completed positions/orientations are already in sector space. Explicit entity and actuator bindings avoid guessing physical nozzle identity; actual `thruster:N` identifiers can be mapped to the two visual nozzles. Interpolation is bounded and does not extrapolate. Invalid/stale records do not retire a valid fixture, and a valid completed physical snapshot can take over presentation.

The physical implementation was reviewed through `a93d8aa87a9941dba20f68c15c483c2a569a5f19`; its snapshot function remained byte-identical to the previously observed `beb3691f…` boundary. The final read also inspected PR #1 at `d8ffd76e46248f51ccffbf2d2e2f374ec29ae956`: its four intervening commits change documentation, test instrumentation and packaging only; no physical runtime file changed. This is source compatibility review, not cumulative physical gameplay qualification.

An isolated actual habitat donor run at `12ad0396b05654d37366b87aebfe781201632dbc` executed real pressure-flow and machine-state output. The unchanged presentation adapter consumed those outputs with explicit aperture placement and tick/generation/sequence fences. The expanded adapter suite passed 440 checks and the actual donor probe passed 71. Only two authenticated donor files were staged in a temporary project and removed; no habitat solver was merged into this product.

The ordinary exhibition's autonomous paths and fixture events remain labelled mocks. Presentation does not invent authoritative forces, pressure or collisions. [Sibling compatibility](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/exhibition/SIBLING-COMPATIBILITY-002.md), [actual habitat boundary evidence](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/fx/SIBLING_RUNTIME_QUALIFICATION.md), [survey-tug integration](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/exhibition/SURVEY_TUG_INTEGRATION.md).

## Qualification and rendered evidence

| Evidence | Result | Scope |
| --- | --- | --- |
| [Selected Windows and Linux delivery](https://github.com/techrote/ENTROPY-STATION/actions/runs/48704471111) | 21/21 groups on each OS, zero engine errors | Native imports, source integrity, validation, functional contracts and packaging |
| Fresh packaged launchers | Six scene/streaming assertions on each OS | Actual shipped launcher, spaces/unrelated cwd, argument preservation; headless diagnostic |
| [Selected rendered qualification](https://github.com/techrote/ENTROPY-STATION/actions/runs/48704471103) | 31/31 groups, zero engine errors | Forward+/Vulkan on explicit Linux software renderer |
| Selected evidence gallery | 117 original PNGs and 11 comparisons | Actual runtime, data views, motion, occlusion, tug, authoring and retained artistic alternatives |
| [Selected baseline foundation](https://github.com/techrote/ENTROPY-STATION/actions/runs/48704471414) | Both jobs PASS | Shared foundation on Linux and Windows |
| Actual authoring EditorPlugin | 74 checks PASS | Real editor loading, map controls, neutral reference and lifecycle |
| Actual authoring scroll/lifecycle | 37 checks PASS | Last foreground control/report reachable, real visibility toggle and cleanup |
| Standalone authoring addon | 21 checks PASS | Actual EditorPlugin with compositor absent |
| Integrated tug component | 84 lifecycle + 44 rendered checks PASS | Real exhibition path; inspection and retirement |
| Inspection/motion components | 120 lifecycle + 61 rendered + 201 motion checks PASS | Explicit component scopes; not independent hardware measurements |

The selected rendered run is [artifact 16481634972](https://github.com/techrote/ENTROPY-STATION/actions/runs/48704471103/artifacts/16481634972), 141,918,028 bytes. Extract it and open `visual-evidence/gallery/index.html`. It has comparison sliders, an intentionally manual motion viewer, image hashes and links to raw reports. The gallery copies source PNGs unchanged. Its runtime evidence is committed at `cf297cfff8079a894c5c85113804561a92f96543`.

The selected short rendered benchmark also passed independent full-history analysis: 294 raw frames in six indexed chunks, continuous serials, JSON/CSV hashes and reconciled wall intervals. These counts are the final selected run, not the slightly different earlier candidate. The renderer was llvmpipe through software Vulkan. The source-checkout runner records `UNRECORDED_SOURCE_CHECKOUT`; the analyzer transparently binds it to the qualified exact source through the matching wrapper output directory, labelled `MATCHED_WRAPPER_OUTPUT_DIRECTORY`.

## Sustained lifecycle campaign

[Run 48705197798](https://github.com/techrote/ENTROPY-STATION/actions/runs/48705197798) completed successfully on the same selected source/tree. The final raw evidence is committed at `e0eb6d13719354fa0fc5bc1cb4a50d479e53c45a` and available as [artifact 16484301340](https://github.com/techrote/ENTROPY-STATION/actions/runs/48705197798/artifacts/16484301340), 4,274,936 bytes.

| Observation | Actual result |
| --- | --- |
| Planned coverage | Five environments × Full/Balanced/Performance = 15 distinct pairs |
| Requested sustained dwell | 900 seconds total |
| Sum of actual scenario dwell | 902.447277 seconds |
| Complete capture wall duration | 1,113.273404 seconds |
| Acquisition process elapsed | 1,121.6439 seconds; native import was a separate 30.2207-second gate |
| Actual readback | 1920×1080, Forward+/Vulkan, explicit llvmpipe software renderer |
| Raw history | 2,867 frames, 16 chunks, serials 0–2866; zero missing/duplicate frames or archive-write failures |
| Sustained-motion population | 2,425 frames |
| Archive analysis | VERIFIED_COMPLETE_OBSERVATION; every JSON/CSV hash, serial and wall interval reconciled |
| Engine errors / source mutation | Zero errors; identical 716-file canonical inventory before/after |
| Hardware performance acceptance | Not claimed |

The independent spatial reviewer separately fetched all 32 raw JSON/CSV files, recomputed their SHA256s, reconciled every frame and 75 immutable contexts, verified the runner and five manifest hashes against selected Git source, and matched 228 distribution comparisons against the production analyzer. [SUSTAINED-RESULTS.json](SUSTAINED-RESULTS.json) retains a compact parent rollup; the complete raw archive and analyzer outputs are consolidated unchanged under `presentation/telemetry/evidence/sustained-48705197798/`.

All 15 scenarios retained five artwork layers, 21 unique artwork textures and zero per-layer full-resolution viewports. Requested effects remained enabled and below their budgets. Across 32 sparse streamer observations, the controller was idle with no in-flight requests, prepared texture references or prepared bytes. High-water requests were 4 against a configured limit of 4. These are reference/request lifecycle observations; they do not establish driver residency reclamation.

The tug appeared only in the three exterior scenarios. Its fixture advanced within the same generation during each dwell: tick 64→1200 at Full, 65→1433 at Balanced and 65→1497 at Performance. The generations were 1, 2 and 3 respectively. Its two exhaust regions used 192/124/66 particles and 2 nozzle lights plus 1 work lamp, with fixed 44 mesh instances, 37 unique mesh resources and 8 explicit materials. All 12 interior scenario receipts had empty tug model/pose records and zero exhaust capacity. Both departures are established by lifecycle receipts; dedicated earlier rendered probes supply the visual retirement and occlusion comparisons. The long-run screenshots show only its initial interior and final exterior. Its 2,867 frames fit inside the 36,000-frame live ring, so this run did not exercise ring overflow; earlier reduced-capacity orchestration tests cover that behaviour.

Fixture ticks are presentation records under the engine's delta policy, not physical wall-clock simulation. All recorded tug bodies/authority/extrapolation remain zero/false. Within each dwell the engine's texture counter was unchanged. The first dwell's buffer estimate increased 3,672 bytes; the remaining dwell buffer estimates were unchanged. Observed texture estimates ranged 347,713,792–385,622,528 bytes and video estimates 425,490,112–463,675,040 bytes. These observations do not prove absence of all leaks or measure real driver residency.

### Retained software frame observations

The following exact per-environment distributions are computed from verified `sustained_motion` frames. Each cell is **wall p50 / p99 in milliseconds**. These measurements describe this software Vulkan host; they are not estimates of TITAN RTX performance and were not used to remove artwork or effects.

| Environment | Full | Balanced | Performance |
| --- | ---: | ---: | ---: |
| Ossuary Conduit | 442.252 / 460.711 | 364.897 / 391.502 | 346.843 / 377.009 |
| Weight of Lost Suns | 448.770 / 472.678 | 365.798 / 398.455 | 348.561 / 372.325 |
| House Without Breath | 405.173 / 436.886 | 338.792 / 368.379 | 325.161 / 345.484 |
| Unwritten Organ | 443.956 / 468.631 | 342.414 / 369.926 | 329.960 / 354.053 |
| Broken Meridian | 420.390 / 450.354 | 345.720 / 376.632 | 332.961 / 364.119 |

The complete sustained population has wall p50/p95/p99/max 359.528/450.920/462.111/489.322 ms. All adverse phases remain in the archive:

| Phase | Frames | Summed frame intervals, seconds | Maximum wall interval, ms |
| --- | ---: | ---: | ---: |
| capture_boundary | 6 | 3.385 | 1179.107 |
| capture_export | 30 | 11.346 | 455.442 |
| initial_warmup | 9 | 32.804 | 27206.890 |
| sustained_motion | 2425 | 902.408 | 489.322 |
| transition | 341 | 141.926 | 5318.802 |
| transition_boundary | 56 | 21.075 | 466.801 |

Initial warmup observed at least 8 drawn frames; the first capture boundary observed 4; all 14 transition boundaries observed 3. Raw phase populations also include sampler boundary intervals, so their frame counts need not equal those observer minima. The retained warmup maximum is 27.207 seconds and transition maximum 5.319 seconds. These observations are reported separately from sustained work; initial compilation was not made an optimization objective. Two GPU/render-CPU samples remain unavailable rather than being replaced with zero.

GPU/render-CPU timestamp retrieval can lag wall intervals. No same-row causal alignment, utilization or bandwidth claim is made. The raw runner continues to say `UNRECORDED_SOURCE_CHECKOUT`; the analyzer explicitly binds the qualified commit/tree through the wrapper's matching original output directory (`MATCHED_WRAPPER_OUTPUT_DIRECTORY`). Fifteen minutes of requested dwell is a bounded lifecycle observation, not an hours-long soak or owner-hardware admission.


## Retained adverse results and limitations

The report preserves failed or inferior observations rather than treating successful successors as their replacement history.

- The initial full-editor observer timed out after five reference captures. A test-only draw request corrected idle-editor observation without extending its 240-second deadline or changing product map code. The focused successor passed.
- Earlier neutral-map inspection retained Filmic rendering and distorted the displayed data. The corrected actual lab and authoring controls now match independent references; former captures remain in the comparisons.
- The first tug version left luminous lamp glass on when effects were disabled. The corrected emission policy and actual hull-preserving effects-off captures are retained.
- The first final packaging pass omitted standalone receipt copies because a directory-name glob had become stale. Product ZIPs and fresh extraction were valid. The selected successor changed only the delivery workflow, discovered the actual package directory, retained and hash-compared all four metadata files, and passed both explicit retention gates.
- An earlier timing study exposed a delayed GPU timestamp at the capture boundary. All original observations remain. The runner now retains initial warmup and conservative drawn-frame boundaries, and the analyzer reports their populations separately. It does not claim exact per-row GPU/wall alignment.
- Artistic comparisons retain earlier repeated habitat elements, the radial vault motif and crowded exterior posts. The selected refinements improve composition but do not make the procedural foreground as intricate as the distant paintings.
- Optional depth reconstruction can stretch silhouettes and cannot reconstruct hidden surfaces. Baked lighting and tone-mapped emission limit physical relighting.
- Logical texture totals and engine memory counters are not driver residency, bandwidth or utilization. A stable counter does not prove reclamation; a rising counter alone does not prove a leak.
- Fifteen minutes of observed presentation is not an hours-long soak. Cumulative physical/habitat gameplay, target-GPU throughput, ordinary Windows graphical startup and broad driver coverage remain outside this delivery's measured claims.

The independent artwork repository was inspected and left untouched. The optional Fossil Exchange donor study authenticates three unchanged source plates (one RGB backing and two RGBA bridge images) at `f282718d1e9c7c8b7d2036788542c5c8253f7fd7`, outside the five-location catalogue. Its known redraw seams and illustrative placement remain declared. Later donor work was reviewed through `a0946b365c5940e4b3b16c7825b2fbb2ea44f5f7`. The newest Tattered Orrery concept and sail-separation comparison were read and visually inspected. Their own record declares registration drift, altered adjoining structures and uncalibrated projection; the cutout remains a study, not a selected replacement. Registration mismatches and RGB-only reskins were not promoted into qualified geometry or auxiliary data. [Donor review](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/exhibition/DONOR-REVIEW-002.md).

## Hardware evaluation and recovery

For the owner machine, begin with the ordinary exhibition at 1920×1080 Forward+/Vulkan. Traverse all five locations, inspect slow camera motion, foreground coverage, the survey light and exterior tug, then compare the accessible quality profiles. The primary performance questions are sustained frame pacing, visible quality and transition behaviour. Initial shader compilation remains secondary.

`RUN_BENCHMARK.bat` requests 300 seconds total Balanced dwell across five locations. For a matched fifteen-pair sweep, use:

```bat
RUN_BENCHMARK.bat --seconds=900 --sweep-quality
```

Loading, warmup, transitions and checkpoint work add wall-clock time and remain in the raw record. Captures are preserved beside the launcher under `captures/`. Preserve the complete directory, especially `benchmark_index.json` and every indexed JSON/CSV chunk; the bounded live ring's tail is not the whole history. The optional Python analyzer recomputes exact distributions from all raw frames and rejects missing/corrupt/contradictory history. It never automatically grants a 60/120 FPS acceptance result. [Telemetry guide](https://github.com/techrote/ENTROPY-STATION/blob/5bfd274c4b246b636493f83805b0adccfd10a3c1/presentation/telemetry/README.md).

[RECOVERY-INDEX.json](RECOVERY-INDEX.json) identifies the selected source, baseline, native packages, complete source inventory, final raw evidence, recipes, component receipts and remaining acceptance boundaries. [SOURCE-INVENTORY.json](SOURCE-INVENTORY.json) lists every selected tracked path, Git blob, mode and byte size. [INDEPENDENT-DELIVERY-AUDIT.md](INDEPENDENT-DELIVERY-AUDIT.md) records the separate manifest and receipt reconciliation.

The evidence branch consolidates the final native, rendered and sustained evidence trees without rewriting their raw contents. It is a recovery/documentation successor, not a newly qualified product. Use the selected source archive or its evaluator for product reproduction. Native artifact records expire on 11 March 2027; the rendered and sustained Actions artifacts have thirty-day retention. Committed source, recipes, indexed screenshots and raw receipts remain recoverable through their immutable Git commits.

Windows textual receipt copies in Git are canonical LF, whereas raw package/artifact copies retain CRLF. The independent review proved that LF→CRLF reconstruction reproduces all four recorded raw-package byte counts and SHA256s exactly. Linux Git copies match directly. Retention hashes authenticate the raw ZIP/`delivery-receipts` bytes; Git stores their text-equivalent canonical representation. This distinction does not affect the product source or ZIP integrity.

Shared contracts, schemas, project settings, core/simulation files and foundation tests remain byte-identical to the supplied baseline. Among original baseline files, only README and .gitignore changed. The separate mission branches and main were not merged or altered. Draft/HOLD remains the delivery disposition.

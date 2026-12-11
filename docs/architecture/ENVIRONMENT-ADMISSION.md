# ES-DESIGN-002 — Environment admission and perspective

**Normative for ENTROPY STATION playable levels.** See [ES-DESIGN-002](../design/ES-DESIGN-002.md) and [unified 2D gameplay](2D-GAMEPLAY.md). Companion atlas: https://github.com/techrote/entsta-maps.

## 1. Owner reference decisions (11 December 2026)

Immutable atlas commit: `f3444f32bd0faa855bf49df677c2a8a22b5f9a86`. The owner supplied the following **positive and negative examples of perspective suitability**. All eight paths and Git blob identities were verified against that commit's tree. Dimensions below are the owner-supplied native dimensions; the owner judgement is authoritative, not a claim of independent image analysis, authored collision or runtime qualification.

| Source image | Owner classification | Dimensions | Git blob SHA |
|---|---|---|---|
| [The Buried Lock](https://raw.githubusercontent.com/techrote/entsta-maps/f3444f32bd0faa855bf49df677c2a8a22b5f9a86/batches/orbital-approach/es-002-the-buried-lock.png) | Owner-approved level-basis candidate | 1536×1024 | `241d033ebe60544202474afa8199f770c0c6ed74` |
| [The Fossil Exchange](https://raw.githubusercontent.com/techrote/entsta-maps/f3444f32bd0faa855bf49df677c2a8a22b5f9a86/batches/interior-districts/es-004-the-fossil-exchange.png) | Owner-approved level-basis candidate | 1536×1024 | `9c22fae5485a5a45710b3fd0bc0170c0da867886` |
| [The Glass Sluice](https://raw.githubusercontent.com/techrote/entsta-maps/f3444f32bd0faa855bf49df677c2a8a22b5f9a86/batches/ongoing-concepts/2026-12-11T1900Z-glass-sluice/the-glass-sluice.png) | Owner-approved level-basis candidate | 1774×887 | `114efabea64150548087dc6d336d11d2ee3a8a1b` |
| [The Mooring Loom](https://raw.githubusercontent.com/techrote/entsta-maps/f3444f32bd0faa855bf49df677c2a8a22b5f9a86/batches/ongoing-concepts/2026-12-11T1800Z-mooring-loom/the-mooring-loom.png) | Owner-approved level-basis candidate | 1774×887 | `773cd836a5cd1ee960858a5bb5d655070385cd49` |
| [The Inversion Clinic](https://raw.githubusercontent.com/techrote/entsta-maps/f3444f32bd0faa855bf49df677c2a8a22b5f9a86/batches/ongoing-concepts/2026-12-11T1410Z-inversion-clinic/the-inversion-clinic.png) | Owner-rejected as direct level basis | 1536×1024 | `1b77763c839a7edd6a709c40c604e9565d3abcde` |
| [The White Keel Yard](https://raw.githubusercontent.com/techrote/entsta-maps/f3444f32bd0faa855bf49df677c2a8a22b5f9a86/batches/ongoing-concepts/2026-12-11T1300Z-white-keel-yard/es-018-the-white-keel-yard.png) | Owner-rejected as direct level basis | 1672×941 | `4e15aa33b17e7414382ae316daa03446d3fdb475` |
| [The Brine Conservatory](https://raw.githubusercontent.com/techrote/entsta-maps/f3444f32bd0faa855bf49df677c2a8a22b5f9a86/batches/ongoing-concepts/2026-12-11T1100Z-brine-conservatory/es-016-the-brine-conservatory.png) | Owner-rejected as direct level basis | 1536×1024 | `8a386f227353ff4cfb8044ccb775edaa4f2bc5f4` |
| [The Violet Weir](https://raw.githubusercontent.com/techrote/entsta-maps/f3444f32bd0faa855bf49df677c2a8a22b5f9a86/batches/ongoing-concepts/2026-12-11T1400Z-violet-weir/es-019-the-violet-weir.png) | Owner-rejected as direct level basis | 1672×941 | `319679415ce7e3208cd941895b65325a61201b39` |

The four positive references are preferred source concepts for playable levels, **not already admitted runtime levels**. The four negative references are not suitable as direct level bases; they remain valuable concepts, cinematic/scenic material, machinery or surface donors, or candidates for side-on reauthoring. Their perspective is the issue, not artistic quality. They are not automatically production levels because an earlier evaluator contained them. The owner liked the ES-006 evaluation: preserve its graphical technique and successful interactions, not its unsuitable level perspective or independent actor controller. Other atlas and ES-002/006 locations remain unclassified until evaluated; do not infer admission from age, aesthetics or existing implementation.

## 2. Perspective and composition

- Side-on gameplay plane with legible 2D flight and ground routes; orthographic reference projection is the normal authoring target. A shallow oblique or deep-looking background is acceptable when the gameplay cross-section remains spatially coherent, legible and registered. No need for flattened-looking art.
- Design the **cross-section**, not a camera looking down a hallway, across a floor, or around a 3D corner that the player is expected to navigate in depth. Background vistas may show enormous perspective, vanishing points, remote structures and nontraversable surfaces.
- Do not require movement toward/away from the camera to enter a door, reach a landing pad, pass a crane, drive along a floor or follow an apparent route. If a connection goes to a different planar sector, make the explicit portal and its transition readable; no free-axis traversal.
- Make routes, clearances, doors, landing surfaces, vehicle-sized shafts, docking anchors, overhead obstacles and foreground occlusion read consistently at ordinary gameplay scale. Decorative depth must not masquerade as accessible geometry.
- Design multiscale districts for spacecraft **and indoor drones/ground vehicles**, with legible usable volumes and silhouettes. Do not assume every door, floor, machine or traversal proof uses a single human capsule. Provide appropriate space and routes for the intended actor envelopes; some passages may deliberately restrict larger forms.
- Retain ancient industrial/biomechanical atmosphere, scale, contrasting epochs, original material detail and strong light/dark composition. Avoid baked UI/text and permanent reference figures in production art.

## 3. Hybrid authoring sequence

1. Select a suitable concept, explicitly classify the perspective and outline the intended gameplay path.
2. Author the planar geometry, actor envelopes, physical scale, intended flight region, landing/secure points, passages, platforms, interactions, hazards and sector links.
3. Refine or regenerate artwork to that geometry. Preserve selected native source artwork where compatible; do not warp gameplay into a perspective-dependent picture.
4. Produce registered transparent layers, backing, occluders, movable components, shadows and appropriate auxiliary maps. Keep a coherent reference camera/frame. Treat estimated maps as estimates, not measured metric depth.
5. Bind accepted machinery states to actual geometry, collision and interaction admission. Use clean backing and stable anchors; preserve alpha coverage across material swaps; requalify shadows, depth and registration throughout motion. Physical clearance depends on the actual selected actor.
6. Verify in the real 2D gameplay application: flight and vehicle movement, visible-to-physical surface agreement, traversal and occlusion, interaction reach, continuous camera/parallax, streaming, state/persistence, native-resolution presentation and practical performance. A visual fixture or standalone editor proof is not this final gate.

## 4. Admission states and catalogue

- `owner_level_basis_candidate`: positive source concept; runtime geometry and all admission tests still pending.
- `not_direct_level_basis`: original perspective explicitly rejected for direct gameplay. Preserve as art/reference; a separately reauthored derivative can be independently admitted. No silent reclassification of original.
- `unreviewed`: any other concept. Do not treat as approved.
- `runtime_level_qualified`: only a specific manifest/source revision with demonstrated compatible planar physical traversal, camera/visual registration, machinery/interaction, appropriate persistence and real application evidence. Record source/asset hashes, geometry and actor envelopes, actual test scope, adverse cases and review. Owner artistic approval and runtime qualification are separate.

Keep source concepts, reconstructed layers, experimental states, authored physical geometry, runtime packs and final qualification distinct. Use explicit source references and provenance. Never force a level into the game merely to preserve an environment count.

## 5. First product milestone

First build one exceptional flyable and explorable district from the approved reference families, proving physical gameplay and perspective. The Buried Lock, Fossil Exchange, Glass Sluice and Mooring Loom are the preferred eventual expansion set; the exact first selection is a proposed implementation decision. No four-level quota before the first coherent route succeeds. See [007 brief](../development/ES-007-RECLAMATION.md).

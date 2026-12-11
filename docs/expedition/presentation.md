# Integrated layered presentation — ES-EXPEDITION-CONVERGENCE-004

**Disposition: experimental cumulative game; Draft / HOLD for physical owner acceptance.**

The expedition uses the selected visual donor as its renderer and art library. A new presentation adapter reads the physical explorer, vessel, objects and habitat together. It does not run the exhibition's autonomous walker, route selector or environmental event fixtures. The independent exhibition remains available with its original qualifications and authoring facilities.

## Selected source and preservation

The selected visual implementation is commit `5bfd274c4b246b636493f83805b0adccfd10a3c1`, tree `b5435d71d769793507e77a0de493beb6ae2f362e`, from PR #2. Its historical workflow runs are `48704471103`, `48704471111` and `48705197798`. Those results belong to that donor; they are not the cumulative expedition's results.

The integration does not modify `content/architecture`, `art_source`, `presentation/exhibition`, `presentation/layered` or `presentation/fx`. Comparing those paths against the selected commit yields no differences at the initial presentation checkpoint. All twenty original transparent structural plates, five radiance backgrounds, registered auxiliary maps, depth reconstruction, source dimensions, layer ordering and parallax values remain intact. Every selected pack still contains all five layers, including at performance quality. Structural plates are 1920 × 1080 and the supplied radiance layers are 1672 × 941; the adapter does not downsample them.

The original SILT-9 model is reused as a visual subtree. Existing visual authoring, surface inspection and source recovery material remain in the donor paths. The new adapter only changes an in-memory copy of each manifest's `fx_regions`, replacing exhibition events with integrated producers.

## Application boundary

`presentation/expedition/expedition_view.gd` is a `Node3D`. The application attaches one instance and submits:

```gdscript
view.submit_state(
    physical.presentation_state(Engine.get_physics_interpolation_fraction()),
    habitat.presentation_state()
)
```

The physical envelope contains a completed `tick` and `sequence`, the explorer's canonical `actor_record`, the vessel's runtime `ship` snapshot, physical `location`, `layout`, `hatches`, `cargo`, accepted `placements`, and supplied tether/grip state. The habitat envelope contains the generated world, current compartment, simulation snapshot, survival/gameplay status and reachable interaction anchors.

The selected `ship.snapshot()` interface uses `Vector3` positions and velocities and a `Quaternion` hull orientation. `_canonical_ship()` explicitly converts those typed values into the JSON-shaped presentation record. It does not substitute `ship.entity_record()`'s principal-inertia frame for the visible hull frame. Original actor and hull values are validated before view-frame conversion; malformed rotations are rejected before normalization could hide an invalid producer record.

The public result contains `ok`, the accepted physical counters, environment identity and registration key. Missing or invalid explorer/vessel poses, stale counters, a counter advancing without its partner, and absent environment registration return `ok: false` and emit `presentation_rejected`. The last completed frame remains available. A later valid frame clears the current error. `snapshot()` exposes accepted/rejected counts, actor and vessel interpolation statistics, active layers, actual object counts and the current error.

`reset_session()` is required after the application commits a new game or recovered save. It rebinds internal dictionary references and clears presentation fences; it never calls `clear()` on a producer's shared snapshot. Generation changes still originate in the physical coordinator. A regression test preserves this distinction.

Ordinary gameplay can call `set_quality`, `set_debug_view`, `set_exposure`, `set_effects_enabled`, `set_survey_enabled`, `set_occlusion_assist`, `set_geometry_debug`, `set_layer_visible` and `set_camera_zoom`. `export_capture()` writes a viewport PNG, presentation state and frame trace. Headless execution refuses to claim rendered pixels.

## Metres, projections and actual room geometry

`registration.gd` defines a read-only transform from physical metres into the authored view. Planar native physics remains at the selected donor's 64 px/m convention; no renderer coordinate is written into a body.

| Actual place | Selected architecture | Projection |
| --- | --- | --- |
| Departure, berth and exterior EVA | The Broken Meridian | Perspective |
| Mooring vestibule, inner vestibule, coolant gallery | The Ossuary Conduit | Side |
| Workshop and switchroom | The Weight of Lost Suns | Side |
| Archive and machine vault | The Unwritten Organ | Oblique |
| Refuge and service bypass | A House Without Breath | Side |
| Breach scar | The Broken Meridian | Perspective |

The ten rooms retain the habitat generator's unequal widths, eight-room main route, upper service bypass and lower scar. They are not rescaled into a fictitious ten-room straight corridor. Interior registration centres the actual compartment, translates its physical floor to the authored `y = -5.5 m` plane, and preserves metre scale. Wide bypass rooms are divided into presentation bays of at most 24 m. Crossing a bay cuts the view frame while the body continues at its actual global position. It does not unload or freeze the connected physical or habitat network.

The exterior frame rotates the entire physical metre frame by −90° around Y and translates by `(-13.5, -2, 0)`. Thus the real −Z approach reads from left to right, while lateral EVA motion retains its actual depth. The berth and airlock are drawn at their registered physical positions. Camera motion follows completed actor or vessel presentation with a bounded exponential blend. Exterior follow was increased after rendered review because the reachable entrance was too close to the screen edge. That change affects the camera alone.

A room-frame cut now initializes the camera from the already accepted physical position. This matters at the lower scar: membership changes just below the main deck, while the scar floor lies fourteen metres lower. Easing from that room's floor baseline briefly put the explorer outside the screen. The boundary regression checks the first projected frame directly, and the real scar rendered route subsequently recorded zero outside frames across 1,389 visible actor samples. That route also retained a separate physical hatch refusal; its camera result is not a claim that the whole walkthrough passed.

Actual divided collider spans are shown as industrial decks and ceiling members. Real shaft openings remain open in the visual geometry. Rails are drawn at the physical shaft centre ±1.35 m, with repeated handholds and an ordinary control cue. The cue describes the existing climb action; it does not add a hidden ladder controller. Pressure hatch panels follow the accepted physical open state. Optional translucent collider diagnostics use the same supplied endpoints and dimensions.

The added deck mesh has a static metre-scale steel patina and varied roughness, plus panel edges and trim. It uses the same mesh and geometry count, receives actual scene lighting, and has no animated or emissive term. This material does not edit any of the selected structural plates.

The selected donor's older visual proxy walkway had a top surface at approximately −5.8 m despite its traversal metadata using −5.5 m. The cumulative route follows the actual physical collider registration and shows its deck surface explicitly. The source proxy and imagery are preserved as historical artwork, not silently redefined as new collision authority.

## Actor, vessel, salvage and constructed equipment

The original detailed astronaut model is attached to `HybridActorPresenter`. The presenter's interpolation is a one-shot arrival blend of completed snapshots: it holds when updates stop and never extrapolates into a collision. Physical generation or view-frame cuts explicitly clear the previous pose buffer. The visual model's soles are placed at the physical capsule's lower extent and scaled from the supplied settled geometry height. Grounded gait follows actual motion; EVA uses the physical body attitude. Foreground plates retain their depth test and can occlude the actor naturally.

An optional restrained sensor silhouette makes an obscured explorer readable. It is a second material pass on the same existing actor mesh, not a duplicate avatar. The pass compares scene depth with the fragment's actual view-space distance and discards itself wherever the normal model is already unobscured. Nearer opaque geometry retains its original depth and appearance; only hidden parts of the actor receive the faint cyan indication. The ordinary graphics panel can disable it. A paused actual-airlock comparison changed 1,879 pixels, entirely inside the actor's footprint, with unchanged physical pose, generation and habitat time. The capture pair and loaded source hashes are retained in the rendered evidence. Camera follow also handles both upward and downward service shafts; a dead zone preserves stable ordinary deck framing.

The physical vessel's bow is −Z, whereas SILT-9 was authored with its nose along +X. The visual hull subtree rotates +90° around Y and scales to the chosen physical vessel dimensions. All twenty-four actual thruster mounts receive their own nozzle and emitter at the definition's metre offset, with exhaust opposite the actuator force direction. The selected model's two cosmetic exhaust cores are disabled. The emitters inherit the same interpolated hull transform, avoiding detached exhaust during motion.

Nozzle intensity comes from the current completed actuator fractions. The physical adapter now explicitly reports zero live actuation while its authoritative body is docked, frozen or inactive, retaining the earlier allocator result separately for diagnostics. A rendered review exposed the stale allocator being displayed as continuing thrust after docking; the correction belongs to the physical publisher, not a renderer-only concealment. The vessel lamp requires available vessel energy. Suit illumination requires available suit battery energy and the ordinary lamp toggle.

Rigid cargo is shown only in its actual current physical domain. A recoverable source container is rendered once from its physical body; its interaction entry contributes the reachable label. Labels follow the real moving container instead of the original authored pickup point. When contents have been paid into the inventory, the finite source ledger supplies the claimed state and the empty container can remain visible. The renderer does not create or destroy inventory.

Nearby labels use actual actor-to-anchor distance, prioritizing the closest apparatus. Their projected text bounds avoid earlier labels and the explorer's silhouette; text can move upward above its own registered anchor, but apparatus cannot move. Distant labels fade while the real fittings remain visible. Collider diagnostics retain all bindings for author review. Depth testing still applies to the labels, and the ordinary field-work panel supplies the complete action names and availability reasons.

Accepted construction records are presented from the physical coordinator's completed placements. Shelter, storage and beacon fittings use distinct small silhouettes at their accepted mounts. An unused construction slot is an empty mounting bracket, not an apparently already built console. The shelter visual represents its compact controller and packed enclosure within the qualified physical footprint; it does not invent a walk-in tent with absent collision geometry.

## Live habitat effects

Atmosphere and machinery displays read the completed habitat snapshot. None of these graphical mappings integrates an independent environmental quantity.

| Display | Actual producer and visual mapping |
| --- | --- |
| Suspended dust | Local pressure; zero pressure produces zero suspension |
| Smoke / thermal haze | Explicit smoke inventory, or confirmed ignited-fire heat output; stored unlit fuel produces none |
| Volumetric haze | Pressure-weighted haze density; available at full quality |
| Service illumination | Actual local machine power fraction or measured generator output relative to generation capacity |
| Emissive plate strength | Same actual local infrastructure power fraction |
| Electrical arc | Confirmed tripped machinery state at the local service anchor |
| Persistent breach flow | Actual open vacuum connection and a physical aperture with the same stable connection identity |
| Pressure-flow event | Real completed habitat flow envelope, registered hatch position, actual upstream direction and source generation/tick/sequence |

Unregistered aperture locations are not guessed. The scar's tiny gas aperture is explicitly registered at the real wall; it is marked gas-only because it is smaller than the character capsule. Flow graphics do not imply a human-sized exit through that wall. Directional hatch flow accounts for horizontal and vertical openings and the upstream compartment. Repeated requests are fenced by source, generation and sequence.

Original radiance imagery and baked illumination remain artwork. The dynamic lamps and emission maps communicate restoration, but the presentation does not claim photometrically complete relighting of every pixel. Machinery interaction models are read-only fittings at accepted anchors; their etched faces are not additional powered machines. Compartment-level autonomous inhabitants remain contact/status information, since the habitat donor does not supply fully physical NPC poses.

## Qualification and evidence boundaries

`tests/expedition/presentation_boundary.gd` combines a real native Rapier pair and real habitat initialization with explicitly labelled boundary fixtures. It covers source layer retention, all twenty-four nozzle bindings, immutable producer records, metre-frame round trips, missing-update holds, stale and malformed record rejection, recovery after rejection, cross-domain cargo visibility, all ten room registrations, all five visual packs, accessible inspection and quality controls, combustion-haze causality and the first lower-shaft camera frame. The latest checkpoint records **85 checks passed**, including the two cut-frame regressions. Iterating room fixture records is deliberately not described as player traversal.

The actual cumulative application test also passed **22 checks** after the runtime vessel adapter correction. An intermediate immutable checkpoint captured before that correction failed initial presentation checks because the runtime vessel interface had been validated as a JSON entity record. Its adverse logs are retained in the cumulative qualification evidence; the failure was corrected rather than reclassified.

`tests/expedition/presentation_render.gd` launches `scenes/expedition/anchorage.tscn` and issues ordinary physical commands. Its first local run produced nine 1920 × 1080 captures: menu, departure, powered approach, secured berth, exterior tether, reached airlock, committed maintenance entry, field-work UI and diagnostics. It completed actual docking, disembarkation, EVA and generation-fenced 3D→2D transfer without pose edits. That first visual review led to the camera, live-actuation, fitting and resource-identity refinements above. The next run passed with eleven stage captures, adding ordinary pause/checkpoint selection, plus the causal silhouette off/on pair and hashes of the actually loaded scripts and shader.

At immutable candidate `d37b0f43633034fa72d22ac84f3c8a1e3ee63c9d`, one actual-application run stopped producing progress after departure and was interrupted. Its partial index, two images and explicit interrupted status are retained; an empty partial failure list is not a pass. A repeat using the unchanged staged sources and an external read-only process observer completed all eleven captures in 50.99 seconds, with no script/shader errors or view rejections and all loaded hashes matching the stage. The initial stall remains unexplained. The ordinary rendered harness now records unexpected critical pauses, debt, physical tick, message, current view and actor location, and fails rather than silently resuming the game.

The larger `habitat_native_campaign.gd` driver traverses the production physical topology, pays real repairs, restores infrastructure, deciphers operating knowledge, builds a refuge, reloads physical ownership and returns to the spacecraft. Its first full rendered run passed 227 checks over 25,097 native physics ticks and captured all five selected packs along that real route. This was a working-tree review begun before loaded-source capture instrumentation; its collected disk hashes are explicitly not retroactive proof of which resources were loaded. The final candidate run records loaded source hashes and per-stage canonical poses. Exact final candidate results, image hashes and package receipts belong to the cumulative delivery index, not this development summary.

The immutable d37 full rendered campaign passed 228 checks over 25,439 actual physics ticks with nine representative captures. The separate `presentation_scar_route.gd` extends the bounded native driver to enter the optional lower scar, consume suit oxygen, recover the finite metal source, save/load and climb back. Its default setup is self-contained actual flight, docking, EVA and boarding. An optional explicitly named prior foothold is only a shorter setup and records its file hash. Adverse evidence includes the original mismatched scar control anchor and an occupied-aperture refusal after the controller released its handhold during a render-coupled wait. Neither refusal is relabelled as a completed physical action; the former required an authoritative control-frame binding, while the latter required holding the existing physical rail during the operation. The corrected fresh rendered route passed **77 checks over 8,066 actual physics ticks**, produced five captures, and recorded zero view rejections or outside-screen actor samples across 1,182 sampled frames. The native fresh fixed-cadence predecessor passed 72 checks; those runs remain separately identified.

Local rendered runs use Forward+ / Vulkan through an explicitly identified Mesa llvmpipe software device and Xvfb display. These runs provide pixels, causal inspection, route and content evidence. Their FPS, frame percentiles and shader latency are not TITAN RTX performance acceptance. Windows 11, Ryzen 5 5600X, TITAN RTX at 1920 × 1080 remains the required owner evaluation target.

## Remaining visual limits

The collection is five authored environments reused across ten real compartments; individual rooms have registered fittings and topology but not ten unique newly rendered art packs. Wide service bays use explicit view cuts. The large source imagery depicts inaccessible distant megastructure, while the nearer industrial decks and service shafts identify the physical route. Some original foreground details can obscure small objects and deserve further owner play review. The independent visual laboratory remains useful for layer, normal/depth and lighting inspection.

This adapter does not repair the selected physical backend's ordinary-speed dynamic contact, CCD, momentum or moving magnetic support limitations. A tilted or unsettled physical astronaut remains physically tilted in presentation. The view must not straighten it, teleport it through a hatch, create a second avatar, or declare a queued action complete to improve a screenshot.

# D015 material-channel and spatial-effects recovery

## Status

Experimental / Draft / HOLD. This checkpoint recovers the intended source delta from the retained4ee2154 text snapshot and authored tool patches after the local executor became offline. It does not claim completed D015 renderer, FX or owner-hardware qualification.

All eleven native creative source images are already durable in4ee21541721d92f4e18a8a89a3b23f82c763f4e8. The channel baker completed locally before interruption: twenty normal/emissive PNG data maps for ten materials,31,656,896 bytes. Native identity and exact-dimension registration validation reported78/78. Those temporary map bytes had not been published before interruption; CI must regenerate them deterministically from the preserved source images and publish the generated manifest with the evaluator.

The first bulk editor import and a constrained retry were SIGKILLed137. A later minimal import was also killed; then the executor disconnected and reported offline. The new isolated FX contract test did not finish. These observations are retained as environment/import limitations rather than a successful product gate.

## Build contract

Run Godot4.7.2 on the cumulative application checkout:

1. Run the source-only numerical data bake: godot --headless --path . --script art_source/reclamation/bake_material_channels.gd.
2. Configure generated PNGs for lossless mipmapped imports, then use the ordinary Godot editor import on a runner with sufficient memory. The configure/serial helper preserves exact res paths; the data bake itself never edits the native albedo sources.
3. Run python tools/reclamation/manifest_material_channels.py --project . --output <evidence>/derived-material-channels.json. This records generated-map identity without changing canonical tracked assets.json.
4. Run the focused camera and presentation FX probes, followed by the inherited actual rendered route using the integration agent's isolated save-slot fix.
5. Include the generated channel PNGs, material_channels.json, separate derived-material-channels.json, import products and exact source revision in both evaluators. Preserve canonical tracked assets.json bytes unchanged.

The shader has an explicit source-aligned normal channel and emissive channel. Until maps are generated/imported, the binder returns false and preserves the prior estimated shader fallback; that fallback is not D015 acceptance.

## Read-only observation contract

The district receives actual connections.main_gate and connections.service_shutter: signed_flow_mol_s, pressure_delta_pa, open_fraction and physical_aperture. It also receives gravity_power_fraction, infrastructure_generation and restoration_serial. A new accepted paid restoration serial emits one spark burst; repeated observations and the first loaded serial do not replay the transaction.

A pressure jet requires nonzero accepted flow, pressure difference and a physically open aperture. Spindle plasma requires accepted gravity power and actual nonzero gravity. Actor smoke reads actual temperature above480K or integrity below0.8; it creates no oxygen or damage authority. Thrust reads only the completed, energy-scaled force_n/torque_nm and actual body pose, with opposing nozzles for lateral/reverse force. Raw commanded throttle no longer drives flames. Stowed or unpowered actors emit no thrust.

Each particle manager owns a private RNG and ephemeral state. World bounds are144/80/28 particles at high/medium/low; each actor is36/20/8. Quality low skips material normal sampling. These effects never mutate physics, inventory, habitats, machinery, save authority or gameplay RNG.

## Visual scope

The channel normal is an image-space luminance gradient, not measured depth. The emissive channel is a warm/cyan chroma-luminance estimate, not calibrated light output. The live3D spindle uses geometric normals and no3D physical bodies. Sparks, gas/steam, plasma, smoke and directional thruster trails are bounded Canvas effects attached to accepted observations, not a volumetric fluid simulation.

The pre-D015 rendered route traversed spacecraft contact/dock, drone service passage, electrical restoration and both ground families. Its save gate correctly rejected a reused test slot (expected revision0, actual2); integration isolated that harness slot. Its software renderer statistics and imagery remain historical and must not be relabelled as final D015 evidence.

## CI commands and derived-asset separation

The numerical maps are derived build outputs. Keep tracked canonical source bytes unchanged for the staging Git-blob check. These helpers use Python's standard library only:

    godot --headless --path . --script art_source/reclamation/bake_material_channels.gd
    python tools/reclamation/configure_material_channels.py --project .
    godot --headless --path . --editor --quit
    python tools/reclamation/manifest_material_channels.py --project . --output <evidence>/derived-material-channels.json
    godot --headless --path . --script tests/reclamation/fx_qualification_007.gd

The bake writes20 PNGs below art_source/reclamation/channels and material_channels.json beside generation.json. The configure helper creates their ordinary lossless mipmapped Godot import descriptors. The manifest helper checks50 input/output identity and exact-UV registration conditions, records source Git-blob identities, output SHA256/Git-blob identities and generator SHA256, and never rewrites tracked assets.json. Include those derived files and the generated manifest in staging.

Run tests/reclamation/visual_route_007.gd under the existing render helper/Xvfb after integration's isolated-slot fix. Publish02-physical-berth.png and03-powered-interior.png plus rendered-frames.json to an isolated evidence branch keyed by exact product source SHA. Frame metadata includes actual selected-camera agreement, native worker key, adapter, physical tick, and cumulative causal-FX counts. They remain software-rendered evidence, separate from owner hardware.

## Adversarial source review follow-up

The restoration serial is monotonic in presentation: a power dip cannot replay the same paid transaction's sparks. Gas origin is the midpoint of the actual exposed gap derived from the completed leaf position, rather than a fixed point behind a partly closed gate. Registered console sprites now carry the same explicit channels as gallery/pressure leaves/actors, with independent live screen traces above. Binding requires successfully loaded Texture2D resources whose native dimensions exactly match albedo. The focused test covers these conditions; runtime results remain to be supplied by the restored executor or CI.

## Restore hook

After accepting a coherent world restore, integration calls district.reset_transients(restoration_serial) before its first restored _update_presentation. Pass the restored paid-fuse/delivered-power serial, or0 for a new expedition. The hook clears only ephemeral particle/credit state and sets the observation baseline, so loading an already repaired world never replays the old electrical-restoration spark event. Actor skins reconstruct on restore and therefore start with empty pools. The focused probe covers this without altering any world authority.

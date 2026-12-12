# ES007 owner evaluation admission

**One playable Mooring Loom district is delivered for owner evaluation. Experimental / Draft / HOLD remains in force.** No mainline merge, production release or owner hardware/control-feel acceptance is implied.

The selected product is **`43b3a6afaabc6ab0467498ec7a5669b39b9270c5`**, tree **`19085a229d6357552a4064945182aa8489a0b08c`**. Subsequent admission/evidence commits contain documentation only; delivered ZIPs retain this exact source identity. [Draft PR7](https://github.com/techrote/ENTROPY-STATION/pull/7) is the review entry point.

## Download and launch

The owner has directly downloadable single Windows and Linux product ZIPs. Extract the complete product and run **000PLAY.bat** or **000PLAY.sh**. Engine, imported artwork and native backend are included; no installed editor or donor checkout is required. On Linux, restore executable permission if the extractor drops it.

| Platform | Product filename | Bytes | Product ZIP SHA256 |
|---|---|---:|---|
| Windows x86-64 | `ENTROPY-STATION-ES007-windows-43b3a6afaabc.zip` | 215,817,932 | `5bd33ca5b4337d370faa948988c360bfd3058988cc00d31c7edee7437efa0d4e` |
| Linux x86-64 | `ENTROPY-STATION-ES007-linux-43b3a6afaabc.zip` | 207,606,630 | `79dc899dcce54a227eac3130139e30fcfc0e2ef1b5da5641523d4fbceb0616d2` |

[Windows CI evidence archive](https://github.com/techrote/ENTROPY-STATION/actions/runs/48901046345/artifacts/16584076421) and [Linux CI evidence archive](https://github.com/techrote/ENTROPY-STATION/actions/runs/48901046345/artifacts/16584851002) contain the named product ZIP plus receipts. These GitHub downloads are outer archives with separate hashes. The direct owner downloads contain only the inner product, avoiding the extra extraction. [DELIVERY-INDEX.json](evidence/final-43b3a6af/DELIVERY-INDEX.json) records both archive identities and exact owner file IDs.

Both independently extracted products launched through their shipped wrappers from paths containing spaces. Custody audit found zero mismatches: 174 canonical Git files, 41 derived material files, 70 imported resources, 8 native-dependency files and the relevant platform engine executable(s). Windows and Linux source manifests agree. Final canonical export required no import-newline repair.

## First expedition

The [ordinary gameplay guide](OWNER-GUIDE.md) is also included as `README-START-HERE.md` inside each product. The concise route is:

1. Pilot Kestrel toward the lit berth to the right and below. **W** thrusts, **A/D** turns, **Q/E** uses lateral jets, **R** assists upright recovery and **Shift** brakes. Default Assisted flight uses body thrust; **F2 → Vector** offers direct WASD guidance.
2. Land physically, settle upright and press **X** to engage the clamp. It requires actual support and a slow, nearby capture.
3. Press **G** to release Mote. **1–4/Tab** selects existing actors without moving them. Fly to the high service shutter, press **F** near its control and pass through the narrow duct.
4. Follow the upper gallery to the lift shaft, descend through that shaft and fly left to the service generator. **F** spends a fuse to restore electricity, lights, gravity and powered machinery.
5. Select **4**, drive Rook to the main gate control and press **F** to open it. Drive through and park clear before selecting **3** to explore with Tumbler. Rook has sprung wheels and brakes; Tumbler rolls, charges a flywheel with **W**, hops with **Space** and self-rights with **R**.
6. Use the drone or actual lift to reach the archive. **F** recovers useful salvage and assigns its real cargo mass to the selected actor. The lift carries a supported vehicle, stops for an obstruction below and can reverse. Open pressure gates vent actual compartment gas.
7. Return Mote to Kestrel's outer cradle, match speed and press **G** to recover it. Select **1**, press **X** to release and depart left. Other vehicles and the restored district remain persistent.
8. **F5** saves; **F9** restores. Ordinary launch resumes a valid saved expedition. F2's deliberate **New expedition** archives prior bytes and completed authority before starting fresh. Invalid historical 3D saves are preserved and explicitly rejected.

F1 provides field notes. F2/Escape opens a keyboard-accessible paused settings panel. Assistance, per-actor camera profile/zoom/response/lookahead, Smooth/Calm/Instant handoff, survival, graphical detail and 60/120/unlimited frame cap persist. Save, Load, Resume and New expedition fit the 1920×1080 canvas. Focus loss pauses all authorities, expires the control lease and requires neutral movement keys before rearming; momentum is preserved. FPS, frame interval, observed physics rate and real backend remain visible.

## Qualification and practical limits

[Exact-source CI run 48901046345](https://github.com/techrote/ENTROPY-STATION/actions/runs/48901046345) passed native qualification on Ubuntu 24.04 and Windows 2025. Tests use the ordinary application's actors, geometry and interaction authorities.

| Gate | Result on each platform | Scope |
|---|---|---|
| Infrastructure | 15/15 | Paid machinery, finite environmental resources, persistence and rejection. |
| Native actors | 42/42 | Forces/torques, contacts, differentiated handling, energy, cargo, capture, suspension and physical parking. |
| Default Assisted approach | 10/10 | Body-axis yaw/thrust, brake/upright recovery, lateral/reverse approach and physical landing capture. |
| Ordinary keyboard routing | 2/2 | Flight lateral jets do not also yaw; buggy W does not trigger hop. |
| Configuration/restart | 23/23 | Keyboard settings, coherent pause, focus/neutral latch, settings persistence, automatic resume and archived restart. |
| Complete expedition | 42/42 | Approach, docking, drone and vehicle exploration, machinery, salvage, save/restore, recovery and departure. |
| Actual district contacts | 23/23 | Loaded lift travel, mid-lift wheel/actor restore, descent, obstruction/reverse and actual shape-clearance rejection. |
| Material registration | 50/50 | 20 derived channel images registered to 10 native materials with generator/input/output identities. |
| Presentation effects | 24/24 | Bounded causal effects and no replay of a paid restoration after restore; isolated observation contracts, supplemented by actual rendered gameplay. |
| Extracted launchers | Pass | Actual wrappers and 300 completed Rapier2D ticks each. This particular proof is headless. |

The full automated expedition uses selectable Vector flight assistance and ordinary roller/wheel controls. The separate default Assisted approach performs 1,245 admitted commands without Vector assistance or in-play pose/velocity writes. Runtime inventory confirms four actor chassis plus two real wheels, four fleet constraints and one World2D; no CharacterBody2D survey avatar or gameplay PhysicsBody3D exists. These checks do not establish subjective owner control feel.

The actual Linux rendered expedition additionally passes all 42 gates over 10,128 physics ticks, including restored state and departure. It completed in 176.126 seconds without renderer/shader/script errors. At 1920×1080, High detail on **llvmpipe LLVM 19.1.7 software OpenGL**, frame intervals were 36.718ms median, 44.560ms p95 and 54.802ms p99; observed physics rate was 59.314Hz against configured 60 Hz. These figures do **not** establish 60/120 FPS on Ryzen 5 5600X/TITAN RTX.

The actual extracted Windows batch also completed graphical startup: return 0, no errors, 360 physics ticks and 82 rendered frames on **ANGLE / Microsoft Basic Render Driver / D3D11 software**, using the shipped GL Compatibility renderer. Its PNG was 1028×578 while its logical viewport reported 1920×1080. The strict requested 1080p capture therefore remains **`GRAPHICAL_STARTUP_UNQUALIFIED`**. Green native CI does not change that result. Observed software startup is functional evidence, not a Windows 11/TITAN RTX benchmark.

The district contains 11 original native art images, 20 registered estimated channels, actual wheel/machinery presentation, continuous parallax, foreground fade, live visual-only 3D gravity machinery and bounded pressure jets, restoration sparks, plasma, nozzle thrust and damage/thermal smoke. Channels are image-space estimates, not measured geometry or calibrated photometry. Construction, broad combat, large-sector streaming and the other approved environment families remain future scope.

## Evidence and recovery

- [Delivery index](evidence/final-43b3a6af/DELIVERY-INDEX.json), [Windows manifest](evidence/final-43b3a6af/windows/delivery.json), [Linux manifest](evidence/final-43b3a6af/linux/delivery.json) and [independent custody review](evidence/final-43b3a6af/independent-admission-review.json) preserve source, assets, imports, native/engine bytes, ZIP identities and scope. Complete per-platform receipts are adjacent.
- [Windows graphical receipt](evidence/final-43b3a6af/windows/graphics/graphical-startup.json) retains its strict capture result and actual device observations.
- [Frozen rendered evidence and art qualification](https://github.com/techrote/ENTROPY-STATION/tree/71b90be5631af7bb6579225e4bf355663ee1f706/docs/development/es007/evidence/rendered/43b3a6afaabc6ab0467498ec7a5669b39b9270c5) contains berth/interior/settings PNGs, full route/trace/save and exact runtime/source identities. Director D018 accepts this composition for owner evaluation.
- [Director ledger](director-ledger.md), [integration recovery](INTEGRATION-RECOVERY.md), [cloud recovery](CLOUD-RECOVERY-20261211.md), [physical recovery](../../reclamation/PHYSICAL-RECOVERY-007.md) and [environment recovery](ENVIRONMENT-RECOVERY.md) retain responsibilities, decisions and recovery entry points.

Retained adverse results include native contact/suspension defects and earlier two-second stopping failures, an invalid mezzanine waypoint, the genuinely parked buggy blocking the roller, unsafe lift descent/control reach, stale test-slot revision rejection, initial Windows Git-archive newline custody failure, obsolete foundation-bootstrap assertions, local importer SIGKILLs and the executor interruption. Corrections and original scopes remain explicit. An earlier isolated harness used an unused thread-setting key; its historical receipt is not one-worker evidence. Final product receipts use authenticated `physics/rapier/solver/num_threads=1`.

Independent recommendation: **admit 43b3 for Experimental / Draft / HOLD owner evaluation**, preserving first-district scope and graphical/hardware limits. Owner judgment of feel and hardware performance remains the next acceptance authority. No merge or production release is authorised.

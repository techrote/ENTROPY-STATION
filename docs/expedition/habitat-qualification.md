# Habitat convergence qualification

**Experimental / Draft / HOLD.** These results qualify the listed population and source only. The original donor's 1,611 assertions on each operating system remain historical, independent evidence. No local result is a Windows owner-hardware pass or physical acceptance.

## Evidence populations

| Population | Scope | Local evidence |
| --- | --- | --- |
| `habitat_bridge_test.gd` | Isolated protocol, clock, inventory, topology and persistence tests using an explicitly named owner test double | 99 checks, zero failures; [source hashes and receipt](habitat_contract_qualification.json) |
| `habitat_native_campaign.gd`, fixed-fps invocation | Actual production physical owner, real Rapier2D/Rapier3D, full flight-to-refuge-to-return route | 214 checks, zero failures; [launch source hashes and receipt](habitat_native_qualification.json) |
| `habitat_application_campaign.gd` | Complete route through the actual `anchorage.tscn` application, its fixed loop, HUD, soundscape, view, queued operations and checkpoint restore flow | 215 checks, zero failures; fifty actual queued acknowledgements, no view rejection or application stall; [loaded source hashes and receipt](habitat_application_campaign_qualification.json) |
| Immutable `f04627` ordinary-cadence native campaign | Common evaluator's independently staged committed source, without fixed-fps | Failed at physical approach to salvage; [preserved result and diagnosis](habitat_native_immutable_f04627_adverse.json) |
| Earlier corrected ordinary-cadence native campaign | Corrected interaction navigation against live source position and actual reach | 214 checks, zero failures; [worktree receipt](habitat_native_wallclock_qualification.json). Later CI adverse cohorts below remain independent failures |
| Rendered native campaign | Same real route plus the production layered view, real physical snapshots, stage captures and submission rejection checks | Produced separately by the rendering evaluator; no software Vulkan FPS is an owner performance measurement |
| CI7 Linux standalone campaign, source `6204bb3` | Return after real refuge restoration and reload | 197 checks, one failed hatch approach; [retained raw result and analysis](habitat-controller-evidence.md#ci7-unmet-arrival-with-recovery-disabled) |
| `habitat_near_goal_navigation.gd` | Declared identical native obstacle fixtures comparing old and corrected test-helper recovery | Final scoped run 19 checks, zero failures; both earlier extra post-arrival failures retained; [exact sources, observations and scope](habitat-controller-evidence.md#focused-native-fixture-original-goal-contract-and-later-observations) |
| CI9 Linux standalone campaign, source `97d8007` | Actual physical shelter placement refusal | 156 checks, one `construction_volume_occupied` failure; obstructing identity unresolved; [retained raw result and analysis](habitat-controller-evidence.md#ci9-separate-unresolved-construction-refusal) |

Run the isolated suite with:

```sh
godot --headless --audio-driver Dummy --path . --script tests/expedition/habitat_bridge_test.gd
```

Run the actual route using the common evaluator's ordinary cadence:

```sh
godot --headless --audio-driver Dummy --path . --script tests/expedition/habitat_native_campaign.gd
```

Run the complete product application route with:

```sh
godot --headless --audio-driver Dummy --path . --script tests/expedition/habitat_application_campaign.gd
```

The earlier bounded deterministic stepping invocation adds `--fixed-fps 60`. Its receipt identifies that option explicitly. Both invocations use real native bodies, but the route must also work when process frames and physics frames do not have a forced one-to-one relationship. The ordinary-cadence adverse result is preserved rather than reclassified as a pass.

Each new campaign uses a unique test-only checkpoint subdirectory. Its structured result records the directory and every phase's `user://` path, allowing an optional route to load the exact actual foothold with `--checkpoint=`. Concurrent headless and rendered evaluations cannot overwrite one another's phase saves. Production manual and automatic save paths are unchanged.

Run rendered route evidence with the common wrapper:

```sh
python3 tools/expedition/render.py --project . --output /absolute/output/path \
  --script res://tests/expedition/habitat_native_campaign.gd --timeout 1200
```

The script also accepts `--capture-directory=/absolute/path` as a direct Godot user argument. The wrapper's `--output=` alias is equivalent. It captures the actual viewport at docking, exterior airlock, workshop, upper service bypass, coolant gallery, archive, ancient installation, restored foothold and returned vessel. `campaign-captures.json` records each capture's native location, canonical coordinator actor record, view snapshot and loaded view script SHA-256. Any rejected production view submission fails the rendered campaign. Per-frame screen observations record the longest run of actor-center projections outside the viewport, with detailed samples at prolonged intervals; transitional observations are retained for review rather than silently counted as whole-product failures. The view's interpolation fences reset after a committed physical reload.

## What the isolated suite establishes

The test owner deliberately supplies completed observation and receipt samples. Those samples verify the adapter's behavior, not native physical behavior. The suite checks one actor and inventory, canonical initial mass, original ten-sector topology, exclusion of an extra survey save entity, exterior and cockpit exposure, inaccessible actions, topology-checked membership, physical reach, sixty unique fixed samples producing ten infrastructure steps and two slower control steps, unseen coolant evolution, and duplicate-tick rejection.

It checks finite salvage, knowledge prerequisites, mass transfer, failed salvage preserving source and inventory, failed construction preserving resources and occupancy, successful attached specifications, storage/retrieval mass conservation, refused paid repairs, physical hatch refusal, fresh environmental requests after a rejected impulse, and confirmed injury generation, duplicate and future-event rejection.

Save tests cover coherent staging, altered inventory/source journal rejection, altered physical mass rejection, incompatible graph endpoints, independent time acceleration rejection, duplicate actor identity refusal, atomic refusal by the body owner, previous-commit recovery, independent manual/autosave revision leases, a new session explicitly saving into an existing compatible slot, a genuinely stale writer refusal, and explicit load refreshing the appropriate lease. An immediate save after a confirmed injury is checked at the actual fractional infrastructure clock boundary.

## What the native campaign establishes

The campaign composes the same production physical expedition and bridge used by the app. It does not inject actor pose, velocity, inventory, knowledge, atmosphere, machine repair, source claims or objective completion to advance play. Its controller submits bounded flight/EVA/walk/climb/jump input and calls the ordinary nearby interaction APIs. The native backends identify themselves in the structured result.

The campaign performs these connected operations:

- Saves and actually reloads while seated at the departure berth, then proves the restored ship can thrust and dock after an approximately 27 m approach.
- Disembarks, attaches and releases a real tether, uses EVA thrust to reach the physical airlock, and records an EVA save.
- Transfers from the volumetric actor to the planar actor, verifies retirement of the prior body and exactly one active physical authority.
- Traverses the real main rooms and the upper service branch through local physical hatches, including a real vertical handhold route.
- Approaches the workshop evidence and moving supply bodies within actual reach, interprets knowledge, retires original source contents once and carries the finite mass.
- Repairs the coolant return, replenishes its finite reservoir if required, diagnoses and repairs the generator, routes power and restores ventilation; measured generator output must become positive.
- Interprets the archive sequence, passes the knowledge interlock, authenticates security and recovers the real ancient source inventory.
- Waits for the refuge's actual environmental state to remain safe for thirty seconds, pays the shelter recipe and verifies a real attached construction body.
- Saves and actually reloads the foothold, checks persistent discoveries, one actor authority and one physical owner for each paid installation.
- Walks back through the actual route, transfers to volumetric EVA, reaches and boards the existing spacecraft, and saves the returned expedition.

The fixed-fps source-qualified run completed 20,203 native physics ticks and 336.5 s of infrastructure time. Its recorded mass balance residual was approximately `-2.73e-12 kg`; its energy residual was `0 J`. The corrected ordinary-cadence worktree run completed 19,713 physics ticks and 328.2 s, with a mass residual of approximately `1.82e-12 kg` and energy residual `-4.77e-6 J`. Both completed the actual return with a persistent foothold. Those figures describe their respective runs only. The final committed-stage ordinary-cadence receipt must be assessed independently.

Native docking, transfer, mass, construction, constraints and refused-restoration populations maintained by the physical specialist provide additional independent checks. The original donor suites remain intact and are run separately by the common evaluator. The 99 isolated checks are never added to a claimed native-body assertion count.

## Actual application control loop

The application campaign reuses the same bounded route without constructing a second habitat driver or renderer. It instantiates `anchorage.tscn`, activates the product's `test_control` input boundary, and lets that application own all habitat stepping, presentation submission, soundscape updates and HUD behavior. Field and hatch commands enter the ordinary `pending_actions` queue. A read-only observer, ordered after the application's fixed callback, captures its exact result before a later HUD message can replace the visible receipt. All fifty acknowledged operations completed after their issue tick; every hatch result matched its requested connection and aperture state.

Physical flight, disembarkation, tether, EVA and locomotion use the existing bounded commands. Actual application `load_checkpoint` performs the approach and foothold restores, including UI state, pending-intention clearing and presentation fence reset. A watchdog records the real pause flags, physical location, pending elapsed debt, last application receipt and view state if the app stops advancing. It cannot turn a pause into a successful route.

The first full application pass completed 215 checks, 19,944 physical ticks and 332.2 s of simulation. Its fresh output-file creation to final structured-result write measured 343.484 s, including engine startup and excluding post-result teardown. Later runs also report campaign wall time directly. The ordinary product HUD displayed completion; the same soundscape and view remained active throughout. Loaded application, bridge, physical, route and soundscape hashes are embedded in the receipt. The later incapacitation recovery safeguard postdates this particular local run. Final selected-source qualification belongs to the corresponding immutable evaluation receipt.

The original standalone population remains separate: after extracting shared route and virtual request/restore hooks it still passed all 214 checks, recorded in [habitat_native_hook_qualification.json](habitat_native_hook_qualification.json). No original assertions or tolerances were removed. Rendering the application campaign through `tools/expedition/render.py` captures the actual product HUD and panels; it still carries the available-host performance boundary.

## Preserved adverse evidence and corrections

| Evidence | Observed failure | Resolution and evidence boundary |
| --- | --- | --- |
| [Native adverse 001](habitat_native_adverse_001.json) | A reloaded seated vessel accepted a departure request but remained inert | Physical restore had captured disabled processing into the new authority adapter; the owner corrected staging order, then added post-load thrust verification |
| [Native adverse 002](habitat_native_adverse_002.json) | Diagnostic run skipped the blocked approach reload and later stopped at a real workshop obstacle | Explicitly marked diagnostic, not a full campaign pass; ordinary obstacle-aware input was developed |
| [Native adverse 003](habitat_native_adverse_003.json) | Full reload worked, but the initial navigation controller still hit the actual crate | Low obstacle detection and ordinary jumping were corrected without changing the body or its velocity directly |
| [Native adverse 004](habitat_native_adverse_004.json) | Centered jump did not reach the upper shaft's zero-gravity region | The qualified route uses the visible physical handhold rail and ordinary climb input |
| [Native adverse 005](habitat_native_adverse_005.json) | Controller descended before attempting to reseal an overhead hatch, leaving its control outside 2.8 m reach | The route closes at the reachable upper landing before descending the rest of the shaft |
| [Immutable f04627 adverse](habitat_native_immutable_f04627_adverse.json) | Real-cadence source-container motion made a fixed left-side interaction waypoint inaccessible | Interaction navigation now follows the current source and stops within 75% of the already-declared 2.4 m reach; production reach admission and physical geometry remain unchanged |
| [Injury clock adverse](habitat_impact_clock_adverse.json) | Rounded injury tick exceeded the donor's floored completed gameplay clock during immediate save | Adapter uses the donor's completed-tick convention; the reproduced regression passes without relaxing persistence validation |
| [CI7 return adverse](evidence/controller-recovery/ci7-analysis.json) | Return controller stopped `0.304974 m` from its hatch waypoint while both recovery mechanisms required more than `0.8 m` horizontal error | Test-only recovery remains active until the original horizontal arrival threshold; a declared native fixture establishes the activation defect. The historical physical blocker is unknown; no full-route remedy is inferred from that fixture |
| [Local focused fixture adverse 001](evidence/controller-recovery/first-fixture-adverse.json) and [002](evidence/controller-recovery/second-fixture-adverse.json) | Added post-arrival stable-position and complete-capsule-clearance assertions failed despite satisfying the original route arrival predicate | Exact conditions, sources and failures retained. Final focused regression uses the original arrival contract and records later drift/clearance as observations; it does not claim either stronger property was corrected |
| [CI9 placement adverse](evidence/controller-recovery/ci9-analysis.json) | Native owner refused shelter placement with `construction_volume_occupied` | Distinct unresolved refusal. A test-only witness records later query collider identities without changing the failed assertion or retrying the action |

The input controller is a test helper. Its traversal corrections do not grant the player a hidden teleport, movement correction or objective bypass. The retained failures distinguish product restoration defects from controller mistakes and preserve the difference between fixed-step and ordinary-cadence evidence.

## Remaining boundaries

The route is a connected vertical slice. It does not independently qualify every optional construction recipe, every possible ordering of finite expenditures, a physical autonomous NPC locomotion system, or unrestricted dynamic-contact configurations. The cockpit environment is an explicit simplified protective boundary. The original known Rapier dynamic contact, CCD, momentum and dynamic magnetic support limitations remain visible in the physical documentation. No mission-005 native correction is selected here.

The rendered collection can demonstrate real actor placement, live environment response, retained layered artwork and accepted snapshot interpolation on the available host. It cannot establish sustained 60 FPS on the requested Windows 11/Ryzen 5 5600X/TITAN RTX platform. Current committed CI artifacts and extracted-package launcher checks are the delivery authority; this specialist report does not make an owner acceptance or release-admission claim.

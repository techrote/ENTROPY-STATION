# ES-HABITAT-003 gameplay donor

Status: experimental / Draft / HOLD. This module is original source written for ENTROPY STATION. It contains no imported CyberSand code or third-party game assets.

## Integration API

Load `gameplay/habitat/expedition_gameplay.gd` as a RefCounted model. Call `setup(world, spawn_sector, difficulty)`, then `set_infrastructure_bridge(Callable(simulation, "command"))`. Supply completed infrastructure snapshots through `refresh_environment(snapshot)` before an action or `advance(dt, snapshot)` for ongoing physiology and inhabitants. The model accepts both arrays and ID dictionaries for infrastructure collections, normalizing them to dictionaries. Rendering reads `status()`, `available_actions()`, or `snapshot()`; it never mutates these snapshots.

`perform(action_id, target_id, params)` returns `{ok, reason, generation, ...}`. Optional input `sequence` and `expected_generation` reject duplicate or stale actions. Infrastructure commands carry the separate global infrastructure generation and per-source sequence. The player source is `player:explorer`; autonomous sources are their stable actor IDs. UI hatch commands must use a distinct source such as `habitat-ui`. A successful infrastructure receipt precedes resource payment, after synchronous inventory preflight; a rejection consumes no item. Reentrant action execution is refused.

`enter_compartment(id)` validates actual adjacency and a physical hatch opening of at least 0.9. It does not teleport to arbitrary sectors. The vault additionally requires an understood service protocol. Canonical player movement and body transitions are owned by mission 001; this model only tracks compartment membership.

`snapshot()` stores plain JSON state. `restore(snapshot, world)` stages every subsystem and validates before swapping live state. Rebind the infrastructure callable and refresh the environment afterward; engine handles and callables are deliberately excluded. Resource balances must reconcile to their full transaction journal, discoveries must refer to available authored evidence, constructed entities must occupy their original mounting slots, and NPC references must resolve to known rooms.

## Playable operations

| Action | Actual consequence |
|---|---|
| Inspect | Reads current pressure, oxygen partial pressure, temperature, hazards and local machine state. |
| Salvage | Moves a source inventory once. Replays and remote access are rejected. |
| Observe / interpret | Records physical evidence, then learns an operating relationship. Archive interpretation depends on the workshop routing evidence. |
| Diagnose generator / replace fuse | Requires local fault inspection and consumes a recovered fuse only after the simulation accepts repair. |
| Sleeve coolant return | Requires the identified routing and a finite pipe sleeve; seals the actual damaged pipe. |
| Transfer reserve coolant | Supplies a finite 20 kg canister. Reservoir capacity is validated by the simulation; rejected overfill keeps the canister intact. |
| Isolate generator / tie reserve power | Disconnects the overheated source and connects a finite battery to the priority coolant pump, allowing actual heat rejection during recovery. |
| Reset thermal latch / service breaker | Requires actual cooling and infrastructure acceptance; it cannot erase heat or force an unsafe restart. |
| Enable atmosphere plant | Enables the identified real machine. Power and gas reserves still constrain operation. |
| Route atmosphere supply | Selects the refuge or archive pressure boundary through an identified service interface; both consume the same finite gas reserve. |
| Patch breach | Consumes alloy and sealant to repair a structural pressure boundary. No atmosphere is created. |
| Present service cadence | Changes the local obsolete defence's authorization after physical archive interpretation. |
| Establish shelter | Requires actual safe conditions for 30 continuous simulated seconds and paid construction at an authored mounting point. Later atmosphere failure makes the shelter unsafe again. |
| Suit servicing | Finite oxygen, battery, seal-patch and dressing inventory supports expeditions. Unused cartridge gas and removed battery energy are recorded as discarded consumables. |
| Fabricate / construct | Produces a stable entity and explicit attachment request with mass and canonical pose; mission 001 must accept its physical attachment. |
| Store / retrieve salvage | Moves exact item counts between carried inventory and a constructed cache. Both the player's carried mass and the cache mass change, with downstream physics requests and a reconciled persistent transfer journal. |
| Service beacon | Uses a recovered coupler, sensor, alloy and a finite spare battery. It draws 2 W, reports actual local hazards, and lets the survivor follow a safe observed route to the broadcaster. Isolation stops consumption and telemetry. |

The setting text is provisional and original: later scavenger annotations overwrite much older service conventions. The player learns what a machine serves and how to use its surviving interfaces. No final faction history or canonical epoch chronology is imposed.

## Survival model and limits

The default sealed suit has 8 mol of oxygen and 1.8 MJ of electrical reserve. Standard quiet activity consumes 0.0006 mol/s, giving an hours-scale expedition reserve. Relaxed and demanding profiles change declared consumption/injury factors without replenishing supplies or removing configuration controls. An intact suit isolates breathing from a low-oxygen compartment. A damaged seal loses actual stored oxygen and loses pressure support when outside pressure is low.

Gas, battery and heat use explicit ledgers. Metabolized oxygen is retained as a CO2 waste amount in this deliberately simplified closed-circuit model. Core temperature uses a lumped 245 kJ/K heat capacity, bounded powered thermal control, metabolic heating and effective environmental coupling. Vacuum reduces the convection term; residual exchange represents an inexpensive effective radiation term. Radiation is integrated as dose with a declared suit attenuation. These are game approximations, not human physiology, life-support certification, radiation transport or a medical model.

Open-helmet respiratory gas exchange is not implemented. It is rejected on restore instead of pretending to conserve ambient respiration. Fire/atmosphere and machinery heat belong to the infrastructure model. The gameplay model uses their exposed consequences. Damage from a defence aim request is never applied automatically: a separate impact receipt with mission 001's physical domain authority is required.

## Autonomous inhabitants

The survivor samples its current room and directly connected open hatches, accumulates exposure, and chooses an accessible safer observed room. It does not teleport, see through closed structures or restore its own atmosphere.

The maintenance robot spends finite battery energy, inspects real local machinery, repairs a pump or ventilator using its single part, or isolates overheated machinery through the infrastructure bridge. It cannot invent a generator fuse or coolant sleeve. It records repair count and remaining supplies. Lacking the correct part produces a diagnostic goal instead of a magic repair.

The fixed obsolete defence observes only its own room and directly adjacent open hatches. Last-seen memory expires after six seconds. It emits a physical attack request only for a currently visible target in its own compartment. It cannot track a player in an unobserved district. The learned local service handshake alters its actual authorization state.

A constructed service beacon is an explicit exception to the survivor's local visual observation: it is a real, finite-energy radio sensor. The survivor may use its report and the static district map to choose a destination, but each immediate step must be open and locally observed as safe. Security receives no remote beacon perception. The beacon spends its carried 1.8 MJ battery at 2 W; spent energy is recorded as electrical dissipation. That small heat load is not yet applied to the compartment thermal network. The cache's contained resource mass and beacon's consumed component mass are explicit pending physical integration.

NPC compartment transitions are discrete gameplay decisions pending mission 001 body/animation integration. Continuous physical locomotion, actual combat trajectories, damage contacts and collision-resolved construction remain integration gates.

## Qualification

Run:

    godot --headless --path . --script tests/habitat/test_gameplay.gd

The suite exercises integer resource conservation and replay rejection, physiology subdivision and ledgers, seal failure and radiation, local-action restrictions, physical hatch and knowledge gates, real infrastructure command rejection, repair/resource atomicity, finite coolant recovery, sustained safe shelter, corruption-resistant save/load, NPC observation limits and finite repairs, and authoritative impact replay protection.

The fixture bridge exists only to isolate gameplay transaction contracts. It is not evidence that the physical infrastructure solver conserves mass or energy; those claims belong to its separate numerical suite and the parent integrated expedition tests. Runtime results must be recorded from actual Godot execution. At initial source publication the executor was unavailable, so all runtime results were explicitly unrun until CI receipts arrived.

Local runtime qualification resumed after executor recovery. Godot 4.7.2.stable.official.ed1daf0bf ran the suite successfully with 148 checks and no failures. Initial execution exposed four JSON round-trip failures: Godot distinguishes integer and floating-point dictionary values after JSON parsing, and strict salvage/pose comparisons incorrectly rejected numerically identical saves. Numeric semantic comparisons now preserve finite integer/float JSON equivalence with a tolerance below gameplay resolution, while integer inventory amounts retain exact whole-count validation. A second run retained two strict comparison failures before the final correction. These adverse outcomes are retained here; they were not engine parse failures or evidence of numerical habitat qualification.

The subsequent adversarial pass ran **177 checks with no failures**. It rejects self-consistent but invented inventory credits, altered initial provisioning, journal credits without depleted salvage sources, excess NPC repair parts or battery energy, changed construction mass/authority, future discoveries, and mismatched suit gas/thermal/consumable ledgers. A new atmosphere-routing test exposed a second real serialization issue: Godot can introduce StringName dictionary keys through member assignment. These are portable text when serialized as JSON, but the earlier finite-JSON validator rejected them, leaving the previous environment snapshot in place. StringName keys and values are now treated as text; engine objects remain rejected. The failed route cascade was retained and fixed at this common cause, rather than weakening traversal checks.

The current local evidence receipt, including every source-file SHA-256 and the exact runtime command, is in [gameplay-qualification.json](gameplay-qualification.json). Linux headless results are functional evidence only; Windows CI, actual infrastructure numerical tests, and physical owner evaluation remain independent gates.

The functional-construction pass reaches **232 checks with no failures**. It adds conserved cache deposit/partial withdrawal/full withdrawal, changing container mass, rejection of forged stored resources, finite beacon consumption and isolation, actual sensor reports, survivor response, resource-backed construction save/load, and contextual-control exposure. Action records include a `params` dictionary for recipe selection, selected inventory transfers and beacon state. Suit oxygen, battery, seal and dressing actions are exposed by the same contextual action API, so UI callers need no separate hidden operation path.

An additional transactional boundary review reaches **236 checks with no failures**. Resource-journal preflight now occurs before a physical repair/refill or suit resupply can change its receiver. Filling the bounded journal cannot therefore obtain a free physical repair, coolant transfer or oxygen fill when the eventual debit is refused. Resource-free safety operations such as isolating a hot generator remain usable even at that limit and do not create unnecessary zero-value inventory journal entries. The initial provisioning entry counts toward the declared 10,000-entry JSON bound, leaving at most 9,999 paid or resource-transfer records in this experimental format.

The independent clock and impact review reaches **253 checks with no failures**. Gameplay restore now requires its completed elapsed time to match both survival and autonomous inhabitants, and refuses an impact history extending beyond that saved clock. Construction has no separate cumulative clock: its finite beacon battery and electrical-dissipation ledger are advanced only through the gameplay interval.

### Playable construction and survival feedback

Run the independent actual-world integration suite with:

    godot --headless --path . --script tests/habitat/test_player_construction.gd

This suite starts the production laboratory scene and activates its connected action buttons, including bound recipe and beacon-state parameters. The explorer walks between actual generated hatches while the physical simulation runs. Recovered finite resources pay for a workshop cache, a survey shelter and a working beacon. Tests cover cache deposits and retrieval, matching carried/container masses, three actual disk-save checkpoints, knowledge prerequisites, finite beacon power and isolation, survivor sensor observations, suit servicing, and the spare-battery tradeoff. No room pressure, resource inventory or knowledge is injected by the test.

The first route passed 215 checks. Independent review then found a genuine irreversible player-route failure: content revision 2 offered cache and beacon construction on the only refuge shelter mount, before indistinguishably labelled alternatives. A new regression produced four failures before the content correction. Revision 3 reserves that stable berth for shelter and supplies readable labels for all existing mounts. Gameplay actions use those authored labels, with a readable stable-ID suffix for earlier content; machinery diagnostics use the same fallback principle. Legacy saved placements retain their original definitions and locations.

The final suite passes **248 checks**. It resumes independent copies of the same real pre-construction disk checkpoint and proves that choosing the first offered cache or the first offered beacon still allows a shelter, with each branch paying its own finite costs. It also verifies that actual low-pressure/radiation alarms appear in Field Instruments and clear in the restored refuge. A real unauthorized sentinel encounter produces a fresh physical request, which is delivered within its 120-tick lifetime; a later real request retained past that lifetime is discarded. No synthetic attack or unconfirmed impact is used.

The exact command, source hashes, runtime output, numerical end state and adverse content regression are retained in [player-construction-qualification.json](player-construction-qualification.json). This is headless UI-signal and coupled-world functional evidence. Operating-system input, rendered presentation, hardware performance and physical combat remain separate qualifications.

### Confirmed physical impacts

The integration signature is `damage_adapter.apply_impact(receipt, survival, current_tick, target_physics_generation)`. The caller must supply its actual fixed-tick clock and the target body's current generation from mission 001. This module cannot infer or manufacture those authorities. A normalized confirmed impact is:

    {
      "schema_version": 1,
      "event_type": "physical_impact",
      "entity_id": "player:explorer",
      "tick": 100,
      "sequence": 1,
      "generation": 7,
      "payload": {
        "impact_id": "source-specific-stable-impact-id",
        "source_entity_id": "anchorage:security",
        "authority": "2d",
        "energy_j": 40.0,
        "expected_damage_generation": 0
      }
    }

The event envelope identifies the impacted body; its generation is the body's physical generation. The separately named damage generation fences the injury journal. Future events, events older than 120 fixed ticks, retired body generations, duplicate impact IDs and repeated producer sequences are rejected without changing survival state. Persistent damage format v2 stores the source, tick, sequence and target generation of each accepted impact, reconstructs per-source fences on load, and rejects altered fences. Empty early experimental v1 histories migrate losslessly; unsequenced nonempty histories cannot establish replay safety and are rejected. Outgoing aim requests carry a request sequence, a 120-tick expiry and an explicit requirement for the physical owner; they remain requests rather than evidence of a hit.

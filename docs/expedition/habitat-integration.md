# Physical habitat, archaeology and persistence

**ES-EXPEDITION-CONVERGENCE-004 — Experimental / Draft / HOLD.**

The cumulative expedition uses the selected habitat implementation as its environmental and resource authority, with a physical explorer supplied by the selected physical implementation. The adapter does not spawn a survey avatar, integrate a second position, maintain a second inventory, or assign motion from the renderer.

## Source and responsibility

The habitat source remains `12ad0396b05654d37366b87aebfe781201632dbc`, tree `6c929ccbc5390441cd5dfb592bd26383454e8111`. Its historical qualification at [run 48686585735](https://github.com/techrote/ENTROPY-STATION/actions/runs/48686585735) is donor evidence, not a cumulative pass. The complete donor systems and independent laboratory remain available. Their contracts and adverse evidence are retained in [the habitat documentation](../habitat/README.md).

The main additions are [expedition_bridge.gd](../../gameplay/expedition/expedition_bridge.gd) and [physical_habitat_gameplay.gd](../../gameplay/expedition/physical_habitat_gameplay.gd). The latter extends the donor gameplay class only to consume actual physical exposure and current resource-container locations. Inventory transactions, consumable accounting, recipes, knowledge prerequisites, survival, local autonomous decisions and restore validation continue to use the original systems.

| Authority | Owns | Receives from the adapter |
| --- | --- | --- |
| Physical coordinator and expedition | Active body, motion, forces, contacts, transfer generations, spacecraft occupancy, constraints, source bodies, placed bodies | Qualified mass, attachment, pressure and attack requests |
| Habitat simulation | Connected gas, thermal, energy, coolant, radiation and machinery state | Original fenced infrastructure commands |
| Habitat gameplay | One finite inventory, consumables, paid repairs, recipe authorization, knowledge, discoveries and injuries | Observed physical room membership, actual exposure, confirmed physical outcomes |
| World and persistence | Stable identities, original topology, durable subsystem records and revision recovery | Completed snapshots from each authority |
| Presentation | Interpolation, source art, lights, fog, labels and visible physical objects | Read-only physical and habitat snapshots |

The one integrated explorer is `player:explorer`. The physical laboratory retains its original default identity. A copied `location_snapshot` is observation metadata; it is not another entity. The donor gameplay player's room field is membership metadata, and there is no independently controlled survey actor.

## Application interface

```gdscript
bridge.start(31003, "relaxed")
physical.configure(bridge.world, {
    "inventory_mass_kg": bridge.gameplay.inventory.mass_kg()
})
add_child(physical)
# After native initialization:
bridge.bind_physical(physical)
# After each actual physical fixed update:
bridge.advance_fixed(1.0 / 60.0)
```

Provisioning is included before the astronaut occupies the vessel. Binding reconciles that same inventory through the physical owner's mass contract; it does not add the provisions again. A default explorer carries the donor's finite starting supplies, with 3.3 kg of inventory above the physical base mass.

| API | Result and use |
| --- | --- |
| `status()` | Current exposure, suit state, room, pending debt, completed objectives, physical metadata and explicit limitations |
| `actions()` / `available_actions()` | Donor actions filtered by current physical location and measured reach; disabled rows retain a refusal reason |
| `perform(action, target, params)` | Staged operation, committed only after required physical outcomes |
| `exits()` | Actual adjoining routes, local hatch-control positions, pressure differences, aperture and knowledge locks |
| `set_hatch(id, open)` | Native geometry preflight followed by adoption of the matching atmospheric aperture |
| `presentation_state()` | Completed environmental, gameplay, physical, interaction, construction and event snapshots |
| `save_to(path)` / `load_from(path)` | Verified durable save with per-slot optimistic revision lease and previous-commit recovery |
| `restore(payload)` | Staged cross-authority validation, native restoration, then adoption of habitat state |
| `apply_confirmed_impact(event)` | Fresh, generation-fenced native impact converted to donor injury accounting |

The app owns input, pause and menus. The bridge does not move the explorer in response to an action. A service action requires the actual physical body within 2.4 m of its registered mount in the current room. Hatch controls require 2.8 m reach. Discovery panels, services and construction slots have authored local metre coordinates; native geometry and the view receive those same coordinates through `world.expedition_interactions`.

Salvage is different from a fixed panel. Its interaction point queries the actual native source body's current position, sector, mass, contents and claim state. Moving a container moves its label and reachable recovery action. A container moved across a hatch can be recovered in its new room, subject to the original identification prerequisite. Recovering its contents retires that source claim exactly once; a dry physical container can remain behind.

## Original district and practical restoration route

The original generated topology is retained: eight rooms form the main route, with an upper bypass linking workshop and archive, and a lower damaged branch from the coolant gallery. Generated room dimensions remain in canonical metres; they are not replaced by ten equal rooms. The physical owner maps this topology to real floor, wall, shaft, handhold and hatch geometry. The planar physical scale remains 64 px/m; the presentation registers the selected source art independently.

The lower scar hatch uses its registered native floor-frame control position. The original survey entry anchor was more than ten metres from that aperture, making native interaction and habitat reach disagree. The integrated route copies the actual hatch centre into each adjoining compartment's local coordinates; the existing 2.8 m reach, physical aperture admission, topology and other routes' landing controls remain unchanged.

| Location | Actual operation | Persistent consequence |
| --- | --- | --- |
| Spacecraft and exterior | Release clamp, fly to the berth, dock, disembark, tether and use EVA thrust | Real vessel and actor occupancy/ownership, physical approach and docking ledger |
| Dock and vestibule | Enter through the dimensional airlock, operate nearby hatches and walk through them | Physical room observations admitted through the same habitat graph |
| Workshop | Observe and decipher coolant evidence; recover the physical source cache | Operating knowledge and finite workshop parts |
| Upper service bypass | Climb the physical handhold route and recover the supply container | Finite patch and coolant supply; actual branch visitation |
| Coolant gallery | Repair the damaged return and replenish the finite reservoir if required | Paid sleeve consumed, leak state changed, supplied coolant journalled |
| Switchroom | Diagnose, replace the fuse, close the service breaker and restore ventilation | Paid fuse consumed; actual generator, pump, fan and downstream supply response |
| Archive | Observe and interpret the surviving service palimpsest | `vault_protocol` knowledge opens the authentic vault interlock |
| Machine vault | Authenticate security and disconnect the identified equipment | Local inhabitant state responds; one ancient coupler enters the inventory |
| Refuge | Allow real pressure, oxygen, temperature and hazard state to remain safe for the required dwell, then establish shelter | Paid recipe, real attached body, persistent safe-compartment record |
| Return route | Reopen nearby hatches, walk back, transfer to EVA and board the actual vessel | Equipment and discoveries remain with the same explorer; return objective follows actual occupancy |

This is a route that has been exercised with ordinary bounded controls, not a sequence that injects inventory or moves the actor by menu. The native campaign walks, uses real rays to detect a low obstacle, jumps through normal actor input, climbs the registered handholds, opens hatches within reach, and relies on actual native crossings. The upper bypass is reached along a rail, not by declaring a branch visit. The lower scar remains an optional accessible hazard branch; successful completion does not require opening it.

Repairing the coolant circuit before leaving the generator running avoids wasting the limited reservoir through its existing leak. Closing hatches behind the explorer preserves gas and makes the refuge easier to stabilize. Observation and interpretation are separate actions. The safe dwell is measured from the continuously evolving room state, rather than awarded when a menu option is selected. The original finite construction choices remain available; spending parts has real consequences and can require returning to recover supplies.

Completion is derived from the recovered vault source and either a currently safe persistent foothold or actual aboard-vessel state. The physical flight/docking ledger, visited rooms, operating knowledge, equipment recovery, refuge and return remain independently visible. Completion never sets physical owner acceptance.

The production environment-to-art mapping is in [registration.gd](../../presentation/expedition/registration.gd). It deliberately reuses the five selected layered environments across rooms and exterior space; the generator's original placeholder environment metadata is not the selected presentation mapping.

## Clock and environmental coupling

The physical owner supplies a completed native tick and generation. Each distinct fixed sample accrues actual elapsed time into the bridge's debt. Every 0.1 s advances the complete original infrastructure graph and the physically exposed gameplay systems. The donor's slower controls remain at 0.5 s. The shared event-time relationship remains 60 Hz. Duplicate fixed samples cannot advance the graph twice.

All ten compartments remain simulated while connected, irrespective of which plates are visible. Streaming tracks residency and cached observations; it does not freeze unseen gas or coolant. A rejected coupled model interval restores the pre-interval simulation and gameplay snapshots, retains unprocessed debt and pauses with an error. The integration rejects independently accelerated gameplay time during physical play.

An interior explorer reads its actual habitat compartment. EVA reads an explicit vacuum boundary. Aboard the vessel, the explorer reads an explicit protective cockpit boundary of 99 kPa and 291 K. The cockpit boundary is a simplified closed life-support condition, not a second finite atmosphere solver and not gas borrowed from a station room. The original finite suit oxygen, battery, leak and injury systems still advance.

Locally informed inhabitants retain the donor's compartment-level locomotion and decisions. The adapter passes the actual occupied room, or an empty room while the explorer is outside; an inhabitant cannot attack the last visited room as if the astronaut were still there. Their decisions can request real physical attacks, but there is no claim of fully physical autonomous NPC locomotion.

## Requests and completed physical outcomes

Each outgoing request retains its producer generation, sequence and original simulation tick. The adapter adds the current physical generation and stamps the current native tick. The transaction identifies its action, target, prior and proposed inventory mass, and paid placement specifications. Native ownership preflights and stages the complete batch.

| Request | Required physical result |
| --- | --- |
| `inventory_mass_update_request` | Reconciled old mass; actual new carried body/crew payload mass; on salvage, one source-content retirement |
| `construction_attachment_request` | Admitted actual body and attachment at the paid slot, with stable identity |
| `construction_mass_update_request` | Existing body mass reconciled with stored or retrieved finite contents |
| `pressure_flow_request` | Completed local force evaluation; applied impulse and station reaction ledger, or explicit no-exposed-target result |
| `physical_attack_request` | Current generation and lifetime, actual native line-of-sight evaluation, then a distinct confirmed impact if a hit occurred |

A batch acknowledgement must identify the exact transaction and cover every submitted request with matching event type, sequence and entity or graph. Queued and pending responses are rejected as incomplete. The accepted physical batch precedes publication of the staged gameplay and infrastructure authorities. Rejected salvage, attachment and paid repair preserve the prior inventory and machinery state.

Environmental state can evolve even when a corresponding physical effect is refused. Such refusals are counted and recorded. An old pressure impulse or attack intention is not queued for delayed replay. A completed no-contact pressure evaluation is a legitimate outcome; it is never represented as a hit. Injury follows only a separately confirmed native impact, with target generation, source sequence, injury-journal generation, unique impact identity and a two-second age bound checked by the donor damage adapter.

The bridge normalizes impact history to `floor(gameplay.time_s * 60)`, matching the selected donor persistence contract. A dedicated regression preserved a previous failure in which rounding at a binary floating-point boundary made an immediate save appear to contain a future injury. No tolerance was weakened to fix it.

The local pressure-force approximation and native contact limits remain declared by the physical implementation. This integration does not claim a new native collision correction or physically complete fluid dynamics.

## Durable save adoption

The save contains the original world, full simulation, gameplay, streaming state, events and queued elapsed debt. A `convergence.physical` section contains the physical owner's portable body, vessel, source, construction, constraint and ownership state. There is no extra `player_entity` survey record. The copied location field is checked against the physical capture.

Before publication or adoption, validation checks the original graph membership, compartment volumes, endpoint topology, infrastructure membership, shared clocks, command replay fences, event order, one explorer identity, carried mass, source claims, paid construction and physical hatch apertures. The actor's base mass plus the one inventory must agree with both native body and observed location. Source claims must match the gameplay salvage journal; physical placements must match paid identity, kind, slot, sector and mass. A save cannot create extra cargo by changing only one authority.

The original construction records retain their donor recipe/specification schema. In the cumulative app these are paid specifications; the actual body's native record resides in the physical capture under the same stable identity. A recipe record does not become a second physical owner.

Adoption stages and validates all habitat models first. The physical owner then stages and commits its body/constraint restoration atomically. Only after its accepted result does the adapter publish the restored habitat authorities. Rejected or interrupted native restoration leaves the running gameplay state in place. Retired physical generations are fenced; a loaded seated astronaut must still be part of the actual vessel and must remain controllable afterward. The native campaign specifically flies after reloading its approach save.

Each save path has an independent optimistic revision lease. The first explicit save in a new session reads the current verified slot revision; subsequent saves use the acquired revision and refuse an intervening writer. Loading a slot refreshes only that slot's lease. Manual and automatic saves therefore do not corrupt one another's expected revisions. The original checksummed pending publication and previous-commit recovery remain in force. A corrupt or incompatible slot is not silently overwritten.

The app resets presentation snapshot fences after a successful load. The renderer then interpolates the new owner's completed samples instead of treating a restored earlier clock as a stale live update.

## Qualification and limits

The isolated contract suite and actual native campaign are separate evidence populations. See [habitat-qualification.md](habitat-qualification.md) for exact commands, adverse results and scope. The committed common evaluator independently reruns these and the original donor populations.

An additional full campaign runs through the actual product application rather than assembling its subsystems independently. `habitat_application_campaign.gd` uses the application's existing fixed loop, soundscape, HUD and view, queues fifty ordinary field/hatch operations, and adopts saves through its real checkpoint flow. Its first complete native pass recorded 215 checks with no view rejection or application stall, including the final occupied-vessel return. It does not replace the preserved standalone native population.

The integrated campaign exercises normal traversal, authentic paid restoration, archaeology, safe refuge, real attached construction, saves in multiple phases and a physical return. It does not establish owner-hardware frame pacing, fully physical NPC locomotion, unrestricted dynamic magnetic walking, unqualified occupied/constrained domain transfers, or native corrections assigned to mission 005. Rendering evidence establishes actual state-to-presentation behavior on the available host; Windows 11/TITAN RTX physical acceptance remains withheld.

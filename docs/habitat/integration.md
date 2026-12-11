# ES-003 integration contract

**Experimental / Draft / HOLD.** This document adds mission-specific adapters without modifying the shared ES-FOUNDATION-000 schemas or authority rules.

## Ownership map

| Authority | Owns | ES-003 provides |
|---|---|---|
| Habitat simulation | Gas quantities, temperature, pressure, electrical dispatch, finite coolant and stored energy, machine failures and modular hazards | simulation/habitat/habitat_simulation.gd |
| Habitat gameplay | Inventory, paid transactions, suit bookkeeping, discoveries, access knowledge, construction records and inhabitant decisions | gameplay/habitat/expedition_gameplay.gd |
| World/content | Stable hierarchy, authored physical/traversal topology, local metre anchors and content references | core/world/orbital_generator.gd and content/orbitals/ |
| Persistence/residency | Validated portable state, atomic save publication, residency and explicit reconciliation debt | core/persistence/ and core/streaming/ |
| Mission 001 | Actual 2D/3D body ownership, locomotion, collision, forces, projectiles, attachment, spacecraft mass/inertia/propulsion | Consumes requests and reports confirmed physical outcomes |
| Mission 002 | Layer/depth/normal/emissive assets, high-fidelity actors and presentation | Replaces referenced visual packages, preserving physical IDs and geometry |
| Parent survey laboratory | Demo composition, clock, accessible controls and a nonphysical explorer record | scenes/laboratories/habitat/habitat_expedition.gd |

The survey explorer and installed equipment use physics_domain=none. Their poses are canonical local metres. They are not backed by an unqualified substitute physics engine. The explorer mass is 100 kg for the provisional person/suit plus exactly the current carried inventory mass; a future body owner must apply its own mass properties from accepted equipment and attachment transactions.

## Compose a district

The laboratory demonstrates the production sequence:

~~~gdscript
var world = Generator.generate(31003)
var sim = Simulation.new()
var graph_result = sim.load_graph(world.graph)
var spec = Scenarios.demo_infrastructure(world.roles)
var infrastructure_result = sim.configure_infrastructure(spec)
world.infrastructure = spec.duplicate(true)
var game = Gameplay.new()
var game_result = game.setup(world, world.start_sector_id, "relaxed")
game.set_infrastructure_bridge(Callable(sim, "command"))
game.refresh_environment(sim.snapshot())
~~~

Each receipt must be checked before publishing the composed authorities. The demonstration adapter stages complete restore candidates and adopts them only after cross-validation.

The generator separates sectors, traversable hatches, atmosphere connections, infrastructure records and environment manifests. Shared resource identity never substitutes for a compartment identity. The optional namespaced generator API supplies collision-free world records; the current gameplay/scenario authoring contains Sepulchral Anchorage-specific resource and machine references and is not yet a generic multi-orbital campaign factory.

## Clock and rollback

The baseline physical tick is 60 Hz. ES-003 advances infrastructure on fixed 0.1-second steps, with slower power/protection controls at 0.5-second intervals. Shared event ticks use the corresponding 60 Hz coordinate. The renderer is independent of the numerical stepping.

The integrated adapter processes at most 30 infrastructure steps per rendered update and retains all remaining queued time. Its explicit one-day queue bound is a laboratory reconciliation limit, not a claim that arbitrary long-term orbital evolution has been solved.

One integrated step stages previous simulation and gameplay states, advances the physical graph, then advances gameplay against the resulting state. If either refuses the step, it restores both authorities, pauses, preserves queued time and preserves already committed external requests. A retry must never retain physical evolution from a refused gameplay interval.

The current ten-room pressure/thermal/electrical system remains one coupled authority even when rooms retire from presentation. Future independent dormant groups may use the streamer's bounded plans. A visible-sector boundary is not permission to suspend one half of a connected physical network.

## Infrastructure commands and transactions

The caller supplies source_id, integer sequence, expected_generation, action, target_id and action-specific values. Infrastructure validates physical feasibility and per-issuer replay order. Accepted changes advance generation. Inventory authorization belongs to gameplay.

For a paid operation, gameplay validates cost and journal capacity before the bridge can mutate physics; it then commits the resource debit only after an accepted physical receipt. Empty-cost safety controls remain available at the resource journal bound. This avoids a free repair or refill caused by an eventual journal refusal.

Use the current subsystem generation when preparing each command. A global physics generation is not the player's persistent body generation, the gameplay progression generation or the impact-journal generation.

See [infrastructure.md](infrastructure.md) for supported physical commands and [gameplay.md](gameplay.md) for paid operations.

## Outgoing requests to mission 001

The laboratory exposes take_physics_requests(). These messages describe intended effects. They do not prove that a body moved, an object attached or a projectile struck.

| Request | Required physical-owner treatment |
|---|---|
| pressure_flow_request | Resolve the named connection, source compartment, and destination compartment or external vacuum boundary to actual geometry. Use pressure difference, mass flow, duration and the declared force upper bound as inputs to a qualified force model. |
| inventory_mass_update_request | Reconcile the explorer's previous and new carried mass with actual attached equipment. Never add the same inventory mass twice. |
| construction_attachment_request | Resolve persistent entity and placement, validate occupancy/collision and attach through the sole physical owner. |
| construction_mass_update_request | Reconcile the actual stored contents and installed object's mass after an accepted transfer. |
| physical_attack_request | Confirm current target, line of sight, physical generation and expiry before firing or tracing. Produce a separate confirmed impact if contact occurs. |

Requests use the shared immutable schema_version/tick/sequence/entity_id-or-graph_id/generation/event_type/payload envelope. Inspect the emitted payload rather than assuming one shape for different producers. Pressure requests are graph events; defence requests additionally name target_entity_id.

The current survey adapter bounds its transient outbox at 512 requests and clears it on save adoption. Physics integration must drain it continuously while active and reconstruct persistent equipment from the saved authoritative state. It must not replay a large backlog as accumulated body impulses after dormant reconciliation.

Defence aim requests expire after **120 fixed ticks**. The adapter discards expired attacks on drain. Generation and replay validation remain the receiving physical owner's responsibility. Saved body state must be reconciled independently; transient attack requests are not saved.

## Confirmed impacts

The damage adapter accepts:

~~~gdscript
var receipt = damage_adapter.apply_impact(
    confirmed_event,
    survival,
    actual_fixed_tick,
    target_body_generation
)
~~~

The normalized event identifies player:explorer as the impacted entity. Its envelope generation identifies that physical body. Its payload carries a stable impact_id, source_entity_id, authority ("2d" or "3d"), energy_j, and expected_damage_generation.

The interface rejects future/stale impacts, retired body generations, duplicate impact identities and repeated source sequences. It does not solve collision or infer an impact from a defence intent. Damage state format v2 reconstructs its replay fences from accepted records on load; empty experimental v1 histories can migrate.

## Presentation handoff

Each sector has environment_id, local extent_m/depth_m, volume_m3, origin_m and independent anchors. Its environment package follows the unchanged shared environment schema and references two original SVG placeholder layers at explicit depths.

Mission 002 can replace those paths/packages with authored layer stacks and matching albedo/normal/depth/emissive content. Geometry and pressure topology remain explicit authored data. Image pixels must not silently create or delete pressure boundaries, resource sources, mounting points or traversal.

The current view shows the actual explorer pose, machine operating state/temperature, actor compartment/goal, placed shelter/cache/beacon records and live field instruments. Its visual objects are presentation only. In a converged renderer, use stable IDs to attach these readouts to actual art/physical representations.

## Save adoption

The parent save boundary reconciles:

- World graph and compartment membership, authored volumes and pressure endpoints.
- Machine, thermal, circuit, fluid, structure and gas-source references against the embedded world specification.
- Player identity, generation, compartment, bounded local pose and carried mass.
- Completed simulation, gameplay, suit and inhabitant clocks; separate queued elapsed time.
- Stream focus and completed clock.
- Per-issuer command replay fences and the ordered bounded event journal.

Live ventilator destination, hatch aperture, gas quantities, damage and other mutable physical state are allowed to evolve. Validation does not demand that a saved world equal its initial conditions.

Save checksums detect accidental byte corruption, not malicious authenticity. The tested publication boundary covers process interruption with verified staging and previous committed recovery. It does not establish power-loss durability or concurrent independent writers.

## Convergence gates

Keep the branch Draft/HOLD until the owner accepts the cumulative candidate. Specific remaining gates are:

- Mission 001 physical avatar, docking/ship, forces, equipment attachment and confirmed impacts.
- Mission 002 final layered artwork and hardware-rendered presentation.
- Windows owner evaluation of controls, sustained frame pacing and actual play.
- Larger connected-world cost bounds and a selected dormant approximation policy, if one is introduced.
- Explicit migration decisions for incompatible future content or occupied legacy shelter mounts.

No change in this mission migrates the shared engine, activates Rapier, writes mainline or claims cumulative physical acceptance.

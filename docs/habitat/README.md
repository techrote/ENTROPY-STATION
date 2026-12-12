# Habitat Expedition 003

**ENTROPY STATION — ES-HABITAT-SIMULATION-RENAISSANCE-003**  
**Experimental / Draft / HOLD. Godot 4.7.2. No merge or physical owner acceptance.**

This is a playable maintenance-district expedition at the provisional **Sepulchral Anchorage**. The explorer moves through ten connected compartments, reads environmental instruments, recovers finite supplies, diagnoses and restores an actual infrastructure network, interprets inherited operating knowledge, and establishes a persistent foothold.

Pressure, oxygen, temperature, coolant, power and equipment reserves are authoritative model state. Opening a hatch transfers the gas already present. A repaired pipe stops its leak but does not refill its reservoir. A hot generator must actually cool before its protection latch resets. The shelter requires sustained breathable conditions.

The expedition is the habitat mission's standalone survey laboratory. Its continuous survey avatar owns no rigid body. Physical astronaut, spacecraft, impact and attachment integration belongs to mission 001; the layered high-fidelity environment pipeline belongs to mission 002. The supplied original layered placeholders and survey overlays can be replaced without rebuilding the physical graph.

## Start the evaluator

The draft integration is [PR #3](https://github.com/techrote/ENTROPY-STATION/pull/3). Select a successful **ES-HABITAT-003 qualification** run for the exact source commit named by the delivery receipt. Download the Windows or Linux portable artifact from that run's **Artifacts** section.

| Platform | Start |
|---|---|
| Windows x86-64 | Extract the entire artifact into one folder. Run **000PLAY.bat**. |
| Linux x86-64 | Extract the downloaded artifact ZIP, then extract its enclosed **ES-Habitat-003-linux.tar.gz**. Run **./000PLAY.sh** inside the resulting folder. |
| Existing source checkout | Use the pinned Godot 4.7.2 engine and the command below. |

The portable contains the official standard Godot executable, the selected source tree, imported resources, launchers, engine licence notices, a qualification receipt and a SHA-256 manifest. It is a **source-plus-engine evaluator**, not a standalone exported game. No separate Godot installation is needed for the portable.

~~~sh
godot --headless --path . --editor --import
godot --path . --scene res://scenes/laboratories/habitat/habitat_lab.tscn
~~~

The shared project still defaults to **Forward+**. Windows also supplies **000PLAY-Compatibility.bat** as an explicit renderer override. Linux accepts:

~~~sh
./000PLAY.sh --rendering-method gl_compatibility
~~~

Use the ordinary launcher first for the intended hardware evaluation. Headless CI and the included software-rendered references establish different evidence from actual accelerated gameplay.

## Controls and instruments

| Control | Behaviour |
|---|---|
| WASD / arrow keys | Continuous movement within the current compartment; survey speed is 1.8 m/s. |
| Open / Close hatch | Changes the real pressure boundary. Leave an opening unattended and the connected environments continue to evolve. |
| Enter button | Approaches the selected open hatch, then crosses at its authored local anchor. Movement keys cancel the approach. |
| Click a hatch | Focuses that adjacent room's controls. |
| Tab / Chart | Switches between the compartment view and district chart. |
| E | Inspects the current compartment. |
| J / Records | Shows observations, understood operating relationships and established footholds. |
| F5 / Save | Publishes a validated, versioned save. |
| F9 / Resume | Restores the committed save, with previous-commit recovery for actual corruption. |
| Esc / Pause | Pauses or resumes model evolution and movement. |
| Survival selector | Switches between relaxed exploration, standard expedition and demanding survival. |
| Time selector | Sets 1×, 2×, 5× or 20× model time. Survey movement remains responsive in real time. |
| Observe 10 seconds | Queues a bounded interval of actual simulation. Queued time is retained while paused and in saves. |
| New | Starts a fresh expedition after confirmation; the previous committed save remains until a new save is published. |

The **Actions** tab offers only local interactions. Disabled actions explain their prerequisites in tooltips. Some safety controls remain available when an attempt might be physically rejected: for example, resetting a machine that has not yet cooled. A rejected operation preserves its resources and reports the cause.

**Field Instruments** shows actual compartment pressure, oxygen partial pressure, temperature and radiation, alongside suit oxygen, seal integrity, battery and health. Warning text identifies unbreathable ambient air, elevated radiation or compromised suit support. The suit remains sealed in this implementation; open-helmet breathing has not been implemented.

**Kit** displays carried resources and mass, local cache contents, and installed beacon energy. **Systems** displays generator output, delivered load power, machine temperatures, breaker states and coolant mass. **Records** keeps operational knowledge after leaving a room or loading a save.

The chart colours pressure only. A teal compartment has at least 50 kPa; that colour alone does not establish oxygen, temperature, radiation or shelter safety.

## First expedition

Relaxed exploration is the default, with generous suit reserves for inspection and planning. Physical infrastructure continues evolving during the survey: the damaged coolant return can drain its initial 45 kg in 250 simulated seconds even before the generator runs. A slower inspection route can still recover it using the finite canister. Hatch decisions matter at every difficulty.

| Stage | What to do | What changes in the world |
|---|---|---|
| Arrival | Inspect the Mooring Vestibule. Open the hatch to the Worn Processional Seal, click Enter, then close it behind you. Continue to the Borrowed Workshop. | Connected rooms exchange real gas during the crossing; resealing limits further transfer. |
| Read the infrastructure | Observe and interpret **A return line, not a supply** in the workshop. Recover Workshop spares. | The explorer understands the coolant route and acquires the physical fuse, alloy and sealant. |
| Recover repair supplies | Use the Older Service Way branch from the workshop. Recover the abandoned maintenance satchel, then return. | A finite coolant sleeve and 20 kg coolant canister become carried resources. |
| Stop the loss | Continue through the switchroom to the Return Gallery. Sleeve the coolant return. Check reservoir mass in Systems; if it has emptied, transfer the reserve canister after sealing the return. | The damaged pipe stops leaking. Repair preserves remaining coolant; the separate canister supplies 20 kg when needed. |
| Restore service power | Return to the Palimpsest Switchroom. Diagnose the generator, replace its fuse, close/reset the service breaker and enable the atmosphere plant. | The generator dispatches power, produces waste heat, and powers cooling and controlled gas transfer. |
| Learn access | Continue through the Return Gallery to the Service Palimpsest. Observe and interpret the inherited access sequence. | The machine-vault traversal interlock and local maintenance handshake become understood. |
| Recover the installation | Enter the Unassigned Installation, authenticate the obsolete access sentinel and recover the coupler assembly. | The defence recognises service access; the coupler enables a working service beacon. |
| Establish a foothold | Enter the Habitation Recess, reseal its hatch and allow atmosphere and temperature to settle. Establish the survey shelter when offered. | The shelter occupies its reserved mount and records a physically supported persistent foothold. |
| Continue later | Save, move or wait, then Resume. | The exact resources, discoveries, damage, machinery, atmosphere, construction and completed/queued time return together. |

The finite air reserve is initially routed to the refuge. The switchroom and refuge expose controls to route it to the archive instead. This is a real operating choice: the selected destination receives the available gas, while other compartments retain their own state.

Shelter admission requires **at least 50 kPa total pressure**, **16 kPa oxygen partial pressure**, **275–310 K**, **no active fire**, and **no more than 1 µSv/s effective radiation**, continuously for **30 simulated seconds**. The exact thresholds are prototype gameplay parameters. The safe flag is withdrawn if the environment subsequently becomes unsafe; constructing a shelter does not freeze the atmosphere.

The qualified main campaign reaches the refuge at approximately **88.0 kPa**, **18.48 kPa oxygen partial pressure** and **300.00 K**, after **159.2 simulated seconds**. These measurements describe the automated route's exact hatch timing and seed. A human route changes the physical history.

## Recover from the coolant cascade

Energising before sealing the return eventually drains the finite coolant reserve. The generator then overheats. Its protection isolates the service circuit, stopping powered ventilation. The maintenance unit also reacts to the real fault by isolating the hot source.

Recovery is available through the same local controls:

1. Isolate the hot generator in the switchroom.
2. Recover the sleeve and canister if they remain in the Older Service Way.
3. In the Return Gallery, sleeve the return and transfer the canister into the reservoir. Repair does not provide coolant; the separate canister transaction supplies **20 kg**.
4. In the switchroom, connect the reserve circuit and close the service breaker. Finite stored electrical energy can run the priority cooling pump while the generator stays isolated.
5. Observe the actual generator temperature. Its reset limit is **335 K**; a premature reset is rejected.
6. Reset the cooled thermal latch, restart the generator and enable the atmosphere plant. Select the refuge supply destination.

The complete failure-and-recovery test witnesses the robot's isolation, the actual thermal trip, a saved/reloaded failed world, **27 seconds** of battery-powered cooling, and subsequent refuge establishment. That cooling interval consumes **21,600 J**. The final refuge is approximately **89.29 kPa** and **293.63 K** at **578.2 simulated seconds**. Pressure can be above the regulator setpoint after other transfers and heating; the regulator is not a pressure reset.

## Build, store and operate equipment

| Installation | Resource cost | Persistent consequence |
|---|---|---|
| Survey shelter | 2 alloy units and 1 sealant | Occupies the reserved refuge berth; requires sustained safe conditions and records a foothold. |
| Salvage cache | 2 alloy units | Stores actual counted items. Deposits and withdrawals change carried and container mass together. |
| Service relay beacon | 1 alloy, 1 sensor, 1 spare battery and 1 recovered coupler | Requires understood vault service knowledge. Broadcasts actual local hazard observations and consumes **2 W** from a **1.8 MJ** reserve. |

The workshop and refuge contain separately named equipment mounts. **Content revision 3 reserves the Primary refuge berth for the shelter**, so the first offered cache or beacon cannot consume the only foothold location. Each construction, storage and beacon button names its mount.

The beacon gives the surviving salvager an explicit source of remote environmental knowledge. It does not give the security unit omniscient perception. Inhabitants still require accessible local routes; a radio message does not open a closed hatch or teleport a person.

There is a real equipment tradeoff: the spare battery installed in a beacon is no longer available for suit servicing. Salvage, repair and construction share one finite resource ledger. The tested cache–shelter–beacon route leaves one alloy unit from the main expedition supplies.

Placed installations appear at their persistent local positions in the survey view. The shelf, bed and antenna symbols are prototype presentation of actual placed records, not final physical meshes.

## Optional exploration and hazards

The **Open Scar** is an optional damaged branch off the Return Gallery. It contains additional recoverable structural stock and an actual vacuum boundary. Patching the structural breach consumes sealant and alloy, repairs the structure and seals that boundary. It does not invent replacement atmosphere.

The **Unassigned Installation** carries a radiation source with explicit shielding. Its effective dose reaches the suit model. The initial scar smoulder can extinguish through oxygen starvation; opening a route changes the gas available to the environment. The fire, radiation and structural models are representative simplified systems, with their assumptions described in [infrastructure.md](infrastructure.md).

A survivor observes its own room and open neighbours, takes exposure damage and seeks lower-risk accessible space. A maintenance robot has finite energy and repair parts, and acts on real nearby machinery. The obsolete defence relies on local observation and expiring memory. It emits requests to the future physical owner; the survey laboratory does not turn an aim request into an invented hit.

## Saving, residency and content versions

The default slot is **user://es-habitat-003/expedition.json** in Godot's operating-system user-data directory for ENTROPY STATION. The application attempts resume on reopening when either the primary or previous committed copy exists. Saves contain plain versioned data rather than engine nodes or renderer handles.

Publication uses a verified pending file and a verified previous committed copy. A corrupt primary can recover the previous commit. An incompatible newer format or unavailable required content is reported and preserved, instead of silently rolling the player back. Stale writers and invalid cross-subsystem identities are rejected before adoption.

The current small district advances its entire coupled physical network even while a room is not visible. Residency changes presentation, not physical history. The streamer additionally exposes bounded reconciliation plans for future independent dormant sectors, with explicit elapsed debt and generation fencing.

Loading does not add wall-clock time spent outside the game. It restores completed model time and any explicitly queued remainder. A later offline-time policy must be an explicit gameplay decision.

Existing content revision 1/2 saves retain their embedded mount definitions and installations. They are not silently rewritten into revision 3. An already occupied legacy shelter berth remains a legacy limitation requiring an explicit migration choice; new revision 3 expeditions avoid that trap.

For format, corruption, interruption, reference and migration boundaries, see [world-persistence.md](world-persistence.md).

## Qualification and reproduction

The complete runner downloads and verifies the exact pinned engine when --godot is omitted:

~~~sh
python tools/habitat/run_habitat_checks.py --package
~~~

For an existing verified Linux engine:

~~~sh
python tools/habitat/run_habitat_checks.py \
  --godot /opt/godot/4.7.2/Godot_v4.7.2-stable_linux.x86_64 \
  --package
~~~

Packaging requires committed tracked source and refuses a source change during qualification. It copies the selected Git object bytes, imports a fresh copied project, launches the actual final file set, records every file digest, and preserves Linux executable modes in a tar archive. CI publishes receipts even when a check fails and only publishes portable evaluators after successful qualification.

Eight habitat suites cover infrastructure, generated worlds, persistence/streaming, gameplay, the complete restoration expedition, independent authority boundaries, complete failure recovery, and actual UI-driven construction. Tests fail on runtime error markers even when Godot returns zero.

The software-rendered reference campaign can be reproduced on a working display:

~~~sh
godot --path . --rendering-method gl_compatibility \
  --audio-driver Dummy --resolution 1920x1080 \
  --script tests/habitat/test_expedition.gd \
  -- --habitat-capture-dir=/absolute/output/directory
~~~

Its images come from the actual completed test expedition. The included Linux references used Mesa llvmpipe with Compatibility; they are visual inspection evidence, not accelerated FPS or frame-pacing measurements.

## Integration documents

- [Integration contract and ownership](integration.md): mission 001 and 002 handoff, events, timing, state and authority.
- [Scientific model and infrastructure](infrastructure.md): equations, units, commands, conservation and approximations.
- [World, persistence and streaming](world-persistence.md): hierarchy, content identities, atomic publication and dormant debt.
- [Gameplay and autonomous systems](gameplay.md): finite resources, survival, archaeology, inhabitants and confirmed impact interface.
- [Qualification report](qualification.md): selected evidence, numerical outcomes, adverse findings and remaining gates.
- [Mission status and exact-source intake](mission-status.md).

The current result is an integration-ready habitat foundation and a representative playable expedition. Large-orbital cost qualification, physical astronaut/spacecraft assembly, collision-resolved construction, combat trajectories and final layered artwork remain convergence work.

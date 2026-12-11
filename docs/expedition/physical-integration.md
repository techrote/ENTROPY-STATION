# Expedition physical integration — ES-004

Experimental / Draft / HOLD. This integration uses the exact selected donor's
Godot 4.7.2 / stock Rapier 0.36.1 implementations. It makes no native collision,
dynamic magnetic-support, generalized CCD or owner-hardware acceptance claim.

## Application authority

`physics/expedition/expedition_physics.gd` is a new UI-free subclass of the
selected physical expedition. The donor laboratory is independently runnable.
Its only shared implementation change is making the former `PLAYER` constant a
configurable property, retaining `astronaut:salvager` as the laboratory default.
The cumulative expedition configures `player:explorer` before initialization,
matching the existing habitat inventory, progression and damage identity.

Create the node, call `configure(world, options)` before adding it to the tree,
and reject a false `ok`. Options are `start_aboard`, `inventory_mass_kg`, and one
of the five qualified `vessel_id` definitions. Inventory should be supplied from
the habitat's initial account before the initial crew boarding transaction.

The physics node owns one `DomainCoordinator`, one actual astronaut, one actual
spacecraft, mechanical links and registered physical objects. Habitat owns
its quantities, inventory and authorization. The renderer receives completed
observations and never sets a body position. Both solver domains remain active
when their art is hidden. No separate survey avatar exists in the integration.

## Real route and coordinates

The ship starts at the departure berth at `(0,0,0)`. The initial astronaut is
created at its actual boarding point and enters via the donor crew transaction.
The real joint can be released; thrusters carry the vessel to the station berth
at `(0,0,-27)`. Automatic approach is an optional force-driven control command,
subject to the unchanged distance, speed and angular docking admission.

After disembarking, the astronaut can tether, grip the physical survey core,
and fly to the exterior airlock `(6,0,-30)`. Its planar counterpart is
`(2,1.1,0)` through the registered interior frame origin `(4,-1.1,-30)`.
The coordinator performs the actual 3D→2D transfer. Misalignment, active
constraints, compact/unsettled geometry and capture-budget failures retain
their original rejection and rollback semantics. Returning uses the same frame.

`anchorage_geometry.gd` uses the actual ten-compartment generated topology:
eight contiguous main rooms, the upper service bypass, the lower open scar,
and three connecting shafts. Main floors and roofs have actual apertures.
Hatches are physical blockers whose collision state changes only after the
habitat authorizes opening. Closing an occupied aperture rejects the complete
collider update before any shutter is changed.

Canonical geometry is metres with +Y up. Only the planar adapter uses
`(64*x,-64*y)` pixels. The registered art floor is -5.5 m, mapped from the
local physical floor. Region extents, floors, shafts, aperture poses and frame
origins are exposed by `layout_snapshot()`. Long visual rooms can use multiple
presentation bays without moving the physical actor between them.

The upper service access starts with a physical handhold. Stand about 0.7 m
to either side of the shaft centre and hold W to climb the rail. Rails are
queryable physical supports with an explicit actor collision exception, allowing
ordinary corridor passage. Above 1.8 m in the registered shaft the suit enters
the zero-gravity service field and continues with actual propulsion. Jumping
vertically from the shaft centre alone is not the demonstrated access route.

## Public integration interface

| API | Authority and result |
| --- | --- |
| `inject_input(command)` | Fixed-tick physical command input; camera-independent canonical/body axes |
| `interact()` | Physical boarding, disembarking or admitted dimensional airlock request |
| `set_guidance(enabled, home)` | Optional force-driven ship approach to station or departure berth |
| `toggle_dock()`, `toggle_tether()`, `toggle_grab()` | Original actual joint/equipment operations |
| `location_snapshot()` | Completed actual location, local and physical positions, domain, generation, mass and occupancy |
| `presentation_state(fraction)` | Interpolated actor/hull poses plus actual cargo, tether, grip, layout and hatch observations |
| `sync_hatches(environment)` | Atomic collider preflight/commit; `{ok, receipts}` |
| `nearby_hatch()` | Physical aperture reach observation; never inventory authorization |
| `resource_location(id)` | Actual moved cache position, remaining contents, claimed state and body mass |
| `apply_habitat_transaction(requests, context)` | Confirmed finite inventory/attachment/mass or environmental receipts |
| `take_habitat_impacts()` | Actual ray-confirmed mounted-defence impacts, consumed once |
| `capture_state()` / `validate_state()` / `restore_state()` | JSON-only coherent bodies, ownership, equipment and replay fences |

Location snapshots separate `sector_id` (habitat compartment membership),
`physical_sector_id` (the active solver reference frame), `position_m` (local
compartment coordinate) and `world_position_m` (physical-domain coordinate).
An exterior astronaut retains the last compartment only as membership history;
`is_interior=false`, occupancy and actual domain distinguish vacuum from cockpit.
Secured-vessel telemetry reports the actual zero-force guard rather than the
donor allocator's previous braking command. The previous allocation remains
explicit diagnostic history. Placed equipment is likewise rendered from its
completed coordinator pose rather than its initial construction authorization.

## Confirmed material transactions

The bridge submits the current actor generation and physical tick, a unique
transaction ID, and producer generation/sequence. The physical side validates
the complete resource batch before publishing mass or sources. Construction
bodies are staged disabled; failed admission removes only newly created
identities and restores their previously absent retirement fences.

Resource caches have actual rigid bodies and initial contents mass. Salvage
requires reach to the real cache. Acceptance moves contents mass to the actual
astronaut and removes it from the cache exactly once. Persistent claims prevent
recreating contents after a save/load. New carried mass receives the source's
momentum; removal carries away its share of the original velocity. The actor's
inertia is scaled consistently, including the coordinator's carried volumetric
axes while the actor is planar. These explicit paid mass exchanges are separate
from locomotion; they do not conceal collision or contact errors.

The ordinary G command selects the nearest physical cache or workshop crate
and invokes the donor's unchanged grip admission. Its finite contents may be
recovered while the empty container remains held. That exact container, claim
and grip survive save/load without returning its contents. Loose gripped cargo
does not cross the dimensional airlock: the selected donor correctly refuses
constrained actor transfers. Recover contents through the accepted inventory
transaction and release the grip before changing physical domains.

Construction consumes the approved inventory outcome and creates a real planar
rigid body attached to a fixed station mount by an actual angular-limited
`PinJoint2D`. Stored contents update the same body's mass. Unassigned consumed
material is retained in the fixed-station material ledger. Native mass response
is checked by an actual same-tick impulse in the transaction suite.

Habitat dictionary keys may be Godot `StringName`; the adapter normalizes these
to plain strings at the JSON boundary. Runtime nodes, vectors in persistent
payloads, nonfinite values and unknown record fields remain rejected. Enriched
construction requests are explicitly projected onto the canonical entity
record before physical admission, so request metadata does not become state.

## Environment and inhabitants

Pressure requests use a documented bounded local momentum-flux approximation:
the lesser of the supplied pressure-force bound and mass flow times 40 m/s,
weighted by distance within 2.5 m of the actual open aperture, for up to 0.1 s.
The opposite impulse is recorded against the fixed station reservoir. This
does not pretend to be a resolved continuum fluid interaction.
The scar breach has an explicit registered wall aperture in `layout.apertures`;
its pose, direction and authored area drive both pressure receipts and visible
venting. This 0.002 m² gas hole retains its surrounding character wall collider.

The obsolete access sentinel has a physical fixed mount. A defence pulse must
pass a real collision-space ray test to the current astronaut before emitting
a `physical_impact`; expiry, identity, producer sequence and physical generation
are fenced. A blocked ray completes without injury. Other inhabitants retain
the explicitly documented habitat compartment-level locomotion.

## Persistence and remaining boundaries

Capture includes actual actor/ship state, cargo transforms and velocities,
real-source claims, placed identities and masses, actual berth, tether, grip,
tow, hatch states, material/momentum ledgers, and command/transaction fences.
Saving during a pending domain transfer or unsettled compact shape is refused
with a recoverable instruction to finish the transfer and stand.

Restore validates records, occupancy, source contents, mass and topology before
replacement. Replacement owners are staged disabled; active identities are
retired only after new actor/ship admission. Generations advance to reject
pre-load commands. The real berth and mounted objects are reconstructed.
The initial regression suite checked saved occupancy but missed disabled
post-load processing. A full gameplay campaign exposed the defect; the fix
restores ordinary processing before coordinator registration. The expanded
regression now proves actual post-load thrust, braking and disembarking.

Physical resource ownership and inventory are complete for this slice; arbitrary
fracture, articulated characters, fully physical free-roaming NPCs, obstacle
wrapping tethers and general moving-support conservation are outside this
integration. The donor's adverse stock CCD/contact/momentum results remain
applicable. Functional hosted execution is not physical owner acceptance.

## Reproduction

After the authenticated Godot 4.7.2 and both Rapier 0.36.1 packages are installed:

```bash
godot --headless --path . --script tests/expedition/physical_route_test.gd
godot --headless --path . --script tests/expedition/physical_state_test.gd
godot --headless --path . --script tests/expedition/physical_transaction_test.gd
godot --headless --path . --script tests/expedition/physical_constraints_test.gd
godot --headless --path . --script tests/expedition/physical_vessels_test.gd
```

The route test uses actual flight, EVA and transfer commands. The transaction
test explicitly declares a workshop initial-state fixture; it does not label
that fixture an end-to-end traversal. The separate habitat campaign tests the
actual complete expedition and cumulative save/load behavior.

## Native evidence and adverse history

`physical-evidence/selected-native-runs.json` records commands, wall-clock
durations, result payloads, component and native-library SHA-256 identities,
and unchanged-component checks for a four-test native cohort. Its component
identity predates the final nearest-cache grip addition; the separate final
cache-grip receipt records that addition and its 24-check regression. These
are component development receipts, not a substitute for the parent's exact
candidate CI and extracted-package qualification.

| Native suite | Observed result | Evidence scope |
| --- | --- | --- |
| Physical route | 18/18 | Actual thrust, docking, EVA, tether, registered airlock and one-owner transfer |
| Physical state | 18/18 | Seated save/load, generation fences, post-load thrust, braking and disembarking |
| Material and construction | 24/24 | Declared workshop fixture, native mass impulse response, finite source claim, actual fixed mount, gripped cache recovery and persistence |
| Active constraints | 21/21 | Declared EVA fixture, tether/grip restoration, invalid restore preserving live constraints, refused interrupted transfer |
| Five sequential vessel profiles | 50/50 | Actual launch, approach, docking and EVA for all definitions in one process, with occupied-transfer refusal |

All recorded runs identify actual Rapier 2D and 3D servers. The five-profile
test prints initialization, settled departure, transfer and flight phases so
an external timeout can distinguish a stalled phase from a failed admission.
Its optional trailing vessel IDs select a smaller cohort for diagnosis, without
changing a vessel's physical parameters or any admission tolerance.

The first aggregate profile run stopped producing progress at the cargo-platform
entry and was interrupted after more than ten minutes (exit 130). That run is
preserved as unresolved adverse evidence. A subsequent externally bounded,
phase-instrumented run completed all five profiles with 50 passing checks;
separate cargo-platform and EVA-rig runs each passed 10 checks. Scene retirement
failure was not reproduced, and no speculative lifecycle or native correction
was applied. This evidence demonstrates bounded feasibility, not reliability
qualification of the stock backend's ordinary-speed contacts or CCD.

Earlier failed state and transaction logs are also retained. They exposed a
noncanonical saved berth identifier, strict StringName/JSON boundary mismatch,
construction request metadata leaking into a canonical body record, and a
test attempting disembark before actual braking reached admission speed. The
code now maps real berth identity, normalizes only JSON key types, projects
canonical construction fields and waits for measured speed. The separate
full-route campaign exposed the disabled post-load ship processing defect;
its expanded regression proves real subsequent thrust. No failed cohort was
relabelled as successful and no physical tolerance was widened.

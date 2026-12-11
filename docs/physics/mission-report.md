# ES-PHYSICAL-FOUNDATION-RENAISSANCE-001 — implementation and delivery

**Experimental / Draft / HOLD. No merge or production admission.**

This mission delivers a playable physical exploration route, two actual Rapier
domains, shared astronaut identity/equipment, five differentiated vessels, docking,
towing, physical cargo and construction interfaces. Its selected runtime reference
uses **Godot 4.7.2 and authenticated stock Godot Rapier 0.36.1**. Godot 4.8 remains
blocked at editor import. Dynamic-contact and magnetic-support conservation failures
remain visible and materially limit physical admission.

The implementation is on `renaissance/physical-foundation-001` in
[Draft PR 1](https://github.com/techrote/ENTROPY-STATION/pull/1).
Exactly three specialist agents supplied domains/engine, astronauts and spacecraft;
the parent integrated the cumulative laboratory and publication pipeline.

## Exact source and evidence scope

The frozen runtime source is
`a93d8aa87a9941dba20f68c15c483c2a569a5f19`, tree
`a5ef07f429e257d15d3a4267df9df58e0e1cd81c`.
[Run 48701863491](https://github.com/techrote/ENTROPY-STATION/actions/runs/48701863491)
completed with one unchanged Windows actor-job retry. The
[source-bound receipt](evidence/a93d8aa-qualified-runtime.json) records original
and retry job identities, individual suites, portable ZIP hashes and artifact IDs.

This report is part of a later publication containing documentation, test-only
actor phase logging and packaging-summary visibility. It does not retroactively
assign the frozen source's observations to new bytes. The PR and each exported
product's `PROVENANCE.json` identify the final publication and its own CI.
The earlier `518fdd23f47491b00ef84a9880378b100000aaaf` reference passed all ten
jobs on its first attempt and remains independently recoverable.

All 38 files from baseline
`fec78b6c98a73dccdd9aba3788146ea461a96e4c`,
tree `cb54ad3a2e657c4a6f86ae836f1ad038da82a2b5`,
remain byte-identical Git blobs at the frozen runtime reference. The root project,
dependency lock, contracts, schemas, bootstrap and shared CI remain the foundation.
Physical installation, settings and export derivation live in an isolated stage.
Sibling branches and main were not rewritten or merged.

## What the owner can play

The cumulative laboratory is
`scenes/laboratories/physical/expedition.tscn`. It begins in a station concourse
with a real planar astronaut. Walking through cargo, slopes and steps leads to
an airlock. The airlock performs a generation-fenced 2D-to-3D transfer and boards
the same astronaut into a secured utility shuttle. The player releases the berth,
flies to a salvage docking point, docks, leaves the vehicle in EVA, attaches a
tether or magnetic boots, grips and moves a physical survey core, and returns.

The headless cumulative route completes this sequence with physical commands,
forces and actual constraints; it does not teleport bodies between objectives.
Its vessel travels approximately 27.25 m and its recovered object approximately
0.76 m. Variant fixtures deliberately set up individual access scenarios and
are labelled separately. The eight-objective ledger records the route.

The panel exposes all five vessels, assistance, interior gravity, sensitivity,
pitch inversion, input help and explicit gameplay capture. Keyboard/mouse and
controller commands share fixed-tick fencing. A focused control widget owns
input until explicitly released; fresh neutral gameplay commands prevent a
stale thruster command while adjusting settings. Physics and enabled guidance
continue. Separate actor and spacecraft laboratories retain focused tests.

See the [owner evaluation guide](owner-evaluation.md) for launch, controls and
the complete route. The original diagnostic geometry is replaceable by mission
002's layered artwork. This mission makes no final-art or finished-game claim.

## Physical-domain authority

The coordinator admits one physical owner per stable entity. It stages a
destination body, validates transfer eligibility, publishes ownership atomically,
retires the source and fences stale or duplicate commands. Cancellation, rollback,
generation exhaustion and retirement tombstones have explicit results. Equipment,
inventory and damage references survive ownership changes.

Canonical state uses SI units and right-handed coordinates. Only the planar
adapter converts to 64 pixels/metre and downward-positive Y. Moving frames include
origin translation and the angular-velocity cross-position term. Unit conversion,
orientation, spin, inertia and native numeric representability are checked.
Unsupported transformed host ancestry is rejected rather than silently distorting
canonical state.

Ordinary 3D-to-2D transfer rejects unrepresentable out-of-plane position, motion,
orientation or angular velocity. Eligible station capture uses bounded impulse,
angular-impulse and energy budgets; a station reservoir records reaction and
work/dissipation. Capture is an explicit policy, not an invisible momentum discard.

Live actor observations refresh only current geometry and the dimensional inertia
alias. They cannot replace identity, inventory, equipment or damage state. Canonical
inertia preserves carried volumetric axes while a planar body exposes only its
actual planar inertia. A real 2D→3D→2D cohort verifies that distinction and advances
generations 1→2 with one owner. Compact or unsettled geometry is refused before
capture or destination construction.

## Astronauts and equipment

Both adapters are real rigid capsules sharing an authoritative session. They
support gravity-relative acceleration and jumping, sloped/stepped movement,
compact traversal, eligible climbing, free EVA rotation, finite propulsion,
optional translation/rotation assistance, magnetic eligibility, compliant tether
tension/retraction, physical grip, hazards and vehicle occupancy.

Modes are separate, and eligibility guards prevent inappropriate transitions.
A crouched actor still supplies presentation snapshots, but transfer and boarding
wait for a supported, settled standing shape. Magnetic boots use surface
orientation and eligibility rather than a universal down vector. Moving support
motion and tether endpoint reactions are represented physically.

Boarding captures actual actor mass, inertia and momentum into the vessel.
The seated actor retains identity and references while hidden, frozen and excluded
from independent collision. Its snapshot follows the seat pose and point velocity.
Disembarking checks reach, speed and the actual capsule departure volume. A failed
reactivation rolls the crew and dynamics back within the same fixed tick.

The 600-second moving-support soak and repeated tether cycle tests qualify the
stated fixtures, not arbitrary dynamic supports. A separate free-support case
still fails conservation. The selected actor remains a force-driven capsule;
an articulated suit/ragdoll, fully animated character and human control-feel
acceptance are not delivered by these tests.

## Spacecraft and mechanical behavior

Five original data-driven profiles have distinct dry mass, inertia, hull geometry,
spool response, energy and assistance behavior.

| Vessel | Dry mass | Nominal forward acceleration | Response |
|---|---:|---:|---:|
| Personal propulsion rig | 120 kg | 2.2 m/s² | 0.08 s |
| Wren utility shuttle | 2,400 kg | 5.0 m/s² | 0.14 s |
| Mule salvage tug | 7,200 kg | 2.2 m/s² | 0.42 s |
| Needle survey cutter | 1,900 kg | 8.5 m/s² | 0.17 s |
| Raft freight platform | 18,000 kg | 1.3 m/s² | 0.75 s |

These are profile values, not guaranteed loaded accelerations. Positioned nozzles
produce force and torque. Available power, crew, attached cargo, off-centre mass
and disabled components affect actual allocation and motion. The model recomputes
full inertia tensors and principal frames. Native mass/COM/inertia publication is
verified through real impulse response, including immediate crew and assembly
changes.

The laboratory supplies authored docking ports, reversible D6 docking constraints,
bounded approach guidance, tow points, a powered winch/work ledger, a physical
door and approved module attachment. Attachment consumes an already-authorized
construction receipt and returns physical completion. Mission 003 retains
resources, inventory, progression and transaction authorization.

Occupied, constrained, pending-assembly and unsupported off-centre/principal-frame
vessels cannot change dimensions. Tethers have no obstacle wrapping. There is no
walkable ship interior, generalized fracture/removal system or resource economy
in this physical foundation.

## Numerical and functional observations

The frozen reference has the following successful core observations on each OS:

| Suite | Checks per OS |
|---|---:|
| Domain transactions and physical observations | 275 |
| Engine force/contact/lifecycle fixtures | 26 |
| Presentation interpolation | 41 |
| Astronaut primary | 473 |
| Actor laboratory | 15 |
| Spacecraft model/runtime | 71 |
| Assembly | 66 |
| Crew and momentum handoff | 127 |
| Mechanical hatch | 14 |
| Active-vessel scaling and exact reference | 130 |
| Persistent spacecraft state | 174 |
| Cumulative expedition | 38 |
| Five-vessel and input/transfer variants | 183 |
| **Total core checks** | **1,633** |

The additional actor soak has 21 checks, 600 simulated support seconds,
120 tether cycles per dimension and 43,430 actual fixed ticks including
4/16/64-actor cohorts. The Python stage/export/process helpers have 62 tests;
their repeated execution in separate lanes is not multiplied into distinct
coverage. The normal-timing Linux rendered route has 59 checks. Each actual
extracted Windows/Linux native executable has six startup/backend/main-scene
checks. Dummy audio in hosted rendered checks means audio is not qualified.

The original Windows primary actor process in job 149703179899 timed out after
300.156 s with a null result and only initialization/backend banners. An unchanged
retry, job 149706271688, passed 473 checks in 18.594 s, then its lab and soak.
The original artifact and retry artifact remain separate. No assertion, deadline
or physical tolerance was changed. Sparse phase logging now records initialization,
cohorts, ownership, cleanup and pre-quit state. This is instrumentation, not a
claimed correction of the unexplained stall.

## Measured sustained control work

The spacecraft optimization preserves a frozen uncached reference: 552 allocator
comparisons and 414 complete step comparisons are exactly equal, including
force/torque, spool and energy. Geometry/norm caching and six explicit float64
residual components remove repeated allocation work without reducing the
20 solver sweeps or changing operation order.

Matched observations at qualified source 518fdd, run 48700523348:

| 32 active 3D vessels | Refined p50 | Reference p50 | Refined p99 | Reference p99 |
|---|---:|---:|---:|---:|
| Linux hosted runner | 13.108 ms | 30.755 ms | 14.490 ms | 31.385 ms |
| Windows hosted runner | 9.768 ms | 25.183 ms | 10.997 ms | 30.547 ms |

These are aggregate script control callbacks with collision pairs disabled,
120 sampled ticks after 16 warm-up ticks, not total frame cost or native solver
cost. Paired p50 reductions are approximately 57.4% and 61.2%. Cross-run absolute
times vary with hosted machines. The later frozen runtime retains the same ship
implementation; its own functional/scaling suite is separately observed.
See [the exact report](evidence/spacecraft/518fdd-functional-scaling.json).

F6 records actual owner-machine gameplay for 60 seconds, or until pressed again.
Original integer microsecond presentation intervals, fixed ticks, renderer/adapter,
logical canvas, actual window dimensions, scaling and scene/vessel context permit
matched comparisons. Derived p50/p95/p99 and average FPS are supplied.
Parent callback cost excludes actor, ship and native solver callbacks; wall-clock
intervals are not GPU queries. Source/dependency receipts are declared, not
rehash-authenticated during a timed capture. Metadata I/O occurs before sampling
and save I/O afterward. Target TITAN RTX throughput and human control acceptance
remain **NOT_RUN**.

## Retained engine and contact failures

**Godot 4.8 editor compatibility:** authenticated stock Rapier 0.36.1 fails import
on both OS at `GDScriptTextDocument::foldingRange`, method hash 3877611628,
godot-ffi 0.5.5 toolbox.rs:342. Its compiled Godot 4.7 bindings do not establish
Godot 4.8 editor/export compatibility. Historical runtime-only passes do not
close that gate. No sibling engine migration is recommended.

**Stock opposing dynamic CCD:** the stock native tier excludes tested bullet pairs
and retains motion-admission limits. More substeps do not restore excluded pairs.
Static-wall passes do not establish opposing-body safety.

**Isolated native collision research:** authenticated builds preserve stock and
intermediate controls. Per OS, the 3,737-assertion matrix changes from 474 failures
in stock to 228 in relative sweeps, 98 in positive-gap, 28 in hit-confirmed gap and 12
with explicit low-speed activation. These are repeated parameterized assertions.
The true-hit predicate fixes the earlier 0.25 mm near-miss regression; all 14 round
profiles pass 223/223 in both final research modes. The ordinary-speed 3D capsule
still penetrates 46.5–60.9 mm, and hull angular momentum fails. No research binary
is selected. Full geometry, source, native flags and trajectory evidence remain.

**Native angular-momentum witness:** exact probe source c139cd8, run 48702188715,
authenticates 69 used registry archives and matching wrapper feature sets. It
returns 1: 120 checks, 16 failures across 8/20 scenarios. Synchronized native hull errors
9.0856–141.2316 kg m²/s closely reproduce public observations, so cached Godot poses
cannot explain them away. All nine nonspinning collision-disabled controls pass.
Actual gyroscopic handling is enabled; a separate free anisotropic rotor still
drifts 4.427239 kg m²/s against the unchanged 0.001 bound. The results establish a
native residual but do not isolate contact solving as its sole source.

**Dynamic magnetic support:** the selected free-support case retains 3 failures
in 6 checks; the isolated paired-actuation experiment retains 18 in 148 and is
unselected. Long moving-kinematic-support stability is not conservation proof.

The [engine report](engine-qualification.md), [CCD investigation](native-ccd-experiment-001.md),
[native probe](native-momentum-probe-001.md) and
[actor support investigation](actors-support-angular-investigation.md) preserve
the adverse data, exact identities and interpretation boundaries.

## Provenance, recovery and integration

Engine executables, export templates and 2D/3D extension archives have exact
release pins and byte verification. Installed native bytes are reverified.
Both upstream native packages use the same basename; the export stage names them
by dimension, records descriptor derivation and verifies unchanged library hashes.
The finished ZIP is CRC-checked, extracted to a path with spaces, and its actual
native executable is launched. Final payload bytes are checked against that
tested extraction.

Bundles carry engine and third-party notices, 121 pinned registry crate source/
notice records, original authorship material, project licence status, source-file
inventory, dependencies, hashes and extracted-program results. The successful
licence receipt is surfaced in final publication logs as well as the full report.
No public project licence is granted.

CyberSand sources were investigated as behavioral references. The live frozen
PixelFlyers candidate b0acff has successful Linux/Windows/evaluator jobs in
run 47537562689; stale PR text saying pending is not the live result.
Tightly coupled material/cellular/terrain/Workbench implementation was not copied,
and donor licence/ownership permission was not assumed. See
[the live donor closure](donor-intake-closure.md).

The executor outage prevented continuing local execution; authenticated Git
publication and hosted Windows/Linux jobs provided actual fresh evidence.
Recovered earlier host work has new commit identities. Historical results remain
historical and do not qualify reconstructed bytes. Source is durable in Git;
Actions archives have finite retention. The delivery index records both.

[Integration interfaces](integration.md) specify snapshots, presentation-only
interpolation, generation-fenced ownership, occupancy, equipment, forces,
construction completion and input. Mission 002 can replace meshes/cameras using
entity/generation state. Mission 003 can own persistent resources while consuming
physical transaction receipts. Neither receives an implied engine migration or
production-physics acceptance from this branch.

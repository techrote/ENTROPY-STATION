# ES-PHYSICAL-FOUNDATION-RENAISSANCE-001

Experimental / Draft / HOLD. This branch develops ENTROPY STATION's physical
gameplay foundation. The shared shell, production engine lock, contracts and
sibling presentation/habitat work remain separate.

## Qualified runtime reference and publication evidence

The frozen runtime checkpoint `a93d8aa87a9941dba20f68c15c483c2a569a5f19`
(tree `a5ef07f429e257d15d3a4267df9df58e0e1cd81c`) has completed
[run 48701863491](https://github.com/techrote/ENTROPY-STATION/actions/runs/48701863491):
**1,633 core checks per OS**, 21 actor-soak checks, 62 Python helper tests,
59 Linux rendered checks and extracted Windows/Linux executable qualification.
The original Windows actor process timed out at 300.156 seconds without a result;
an unchanged job retry passed 473 primary checks in 18.594 seconds. The cause
remains unexplained. Both observations and artifact identities are retained.

The [mission report](mission-report.md) describes implementation, measured results
and open physical limits. The [delivery index](delivery-index.json) binds the
frozen runtime reference, earlier clean passing evaluator, reports and recovery
sources. The final publication additionally carries sparse actor phase logging,
packaging-report visibility and documentation. Its own exact-source CI and
selected portable products are linked in
[Draft PR 1](https://github.com/techrote/ENTROPY-STATION/pull/1);
a newer branch head alone is never product qualification.

The source remains **Experimental / Draft / HOLD**. Godot 4.8 with stock
Rapier 0.36.1 fails editor import on both OS. Opposing dynamic contacts remain
adverse at tested normal EVA and vessel speeds as well as high speed.
Custom CCD research binaries remain unselected. The synchronized
[native momentum probe](native-momentum-probe-001.md) reproduces hull angular
errors; cached public transforms do not explain them away. Magnetic attachment
to a dynamic support also retains a separate conservation failure. Owner hardware
throughput and human control feel remain unmeasured.

## Run the orbital recovery expedition

The [owner guide](owner-evaluation.md) covers the playable route and vessel
handling comparison. Use a published portable evaluator or Python 3.11+ with
network access:

```sh
python tools/physical/run_lab.py --engine 4.7.2-stable
```

Godot 4.8 with the stock Rapier 0.36.1 release fails editor import on both
Windows and Linux at an obsolete GDScriptTextDocument method binding. It is an
unqualified experiment; use --engine 4.8-stable only to reproduce that candidate.
The optional --compatibility flag selects an explicit graphics diagnostic. The source
project.godot remains the foundation shell; the runner creates a disposable
project containing the authenticated native backends and laboratory override.

The cumulative scene is scenes/laboratories/physical/expedition.tscn. Its original
diagnostic geometry contains a service concourse, actual planar astronaut,
airlock, orbital anchorage, utility vessel, salvage berth, physical survey core,
magnetic surfaces and tether anchor. Final layered artwork belongs to mission002.

Walk right, jump the training cargo and steps, then press E at the amber airlock.
A generation-fenced transaction constructs a real Rapier3D astronaut, retires the
Rapier2D source, and seats the same entity in the secured vessel. Release the
dock, pilot to the salvage berth, dock, disembark, tether yourself, move the survey
core toward the vessel, release equipment, and return to its hatch.

| Control | Action |
|---|---|
| WASD | Walking, eligible climbing, EVA/flight translation |
| Space / Ctrl | Jump/up thrust; compact stance/down thrust |
| Arrows / held right mouse | Pitch and yaw |
| Q / Z | Roll |
| Shift | Emergency braking |
| F | Flight assistance |
| E | Airlock, boarding, disembarking |
| Shift + E near home | Request planar airlock return |
| C | Release or capture a suitable berth |
| N | Bounded approach guidance; manual movement overrides |
| B | Magnetic boots |
| T / R | Tether attach/release; retract |
| T while seated | Tow nearby cargo |
| G | Grip/release physical cargo |
| V | Interior gravity, including zero and sideways |
| F1 / F5 | Help / restart |
| F6 | Start a 60-second gameplay capture; press again to save early |
| Tab / Escape or controller B | Focus controls / return to movement |

The left panel retains vessel selection, assistance, gravity, pitch inversion
and sensitivity. Controller bindings use left/right sticks, A/LB for vertical
motion, X to interact, B to dock, Y for boots, RB to brake and D-pad equipment.
Physical controller ergonomics and human control feel still require owner tests.
The capture control records wall-clock frame intervals, source identity, renderer,
vessel context, engine monitors and active-body counts. Open captures reveals the
JSON report; capture results never automatically declare owner acceptance.
Focused widgets own input and publish neutral gameplay commands; physics and
active guidance continue. Captures retain original integer microseconds, declared
native dependencies and separate logical-canvas and actual-window dimensions.

## Actors, vessels and supplementary laboratories

The actor family uses actual rigid bodies and a shared identity/equipment session.
Ground motors, jumps, compact traversal, handhold climbing, arbitrary-surface
magnetic boots, finite EVA impulse reserve, assistance, paired tether reactions
and physical grips are implemented in both dimensions. The force-based capsule
is the physical authority; it is not a completed articulated ragdoll.

Five original vessel profiles provide different mass, inertia, geometry, thrust
response, energy, speed and rotational authority: personal EVA rig, utility
shuttle, salvage tug, survey cutter and freight platform. Positioned nozzles
produce forces and torques. The cumulative berth constraints and tow lines use
the authored attachment points; R operates the seated pilot winch. Cargo and crew alter mass properties; disabled
components affect allocation. The physical layer accepts authorized assembly
receipts; it does not own inventory spending or progression.

Supplementary scenes are:

- scenes/laboratories/physical/actors_lab.tscn
- scenes/laboratories/physical/spacecraft_lab.tscn

Use `python tools/physical/run_lab.py --prepare-only --stage ../entropy-physical-stage`,
then launch the recorded engine with `--path ../entropy-physical-stage` and the
desired `res://` scene path. The stage must be empty and outside the checkout
and its ancestors; reusing a nonempty stage is refused. The source project
stays intact.

## Qualification and evidence

```sh
python tools/physical/qualify.py --engine 4.7.2-stable --output artifacts/physical
python tools/physical/qualify.py --engine 4.8-stable --output artifacts/physical-48
python tools/physical/package_evaluator.py --engine 4.7.2-stable --output artifacts/portable
```

The runner authenticates upstream archives, imports the isolated project, checks
actual Rapier server identities and requires each suite's final result. A timeout,
script/native error, missing suite or failed check remains a failure. Source
commit/tree, source-file byte manifest, native dependency hashes and exact
commands accompany results. Dirty development source is explicitly marked.

Core numerical/physical cohorts cover forces, impulses, contacts, reference
frames, transactional transfers, stale commands, capture ledgers, actor movement
and equipment, vessel allocation and inertia, crew momentum, JSON persistence,
assembly, five-vessel access/exit and the actual cumulative route. Presentation
interpolation has separate mathematical tests and never changes physical bodies.

Core results and adverse capability results are separate fields. CORE_PASS does
not imply production admission or general CCD safety. The explicit collision
probe keeps its failed checks and nonzero exit. Its full trajectory files are
retained alongside the report.

### Material collision limitation

Small opposing dynamic CCD bodies tunneled in both tested dimensions. The
calibrated pre-outage experiment retained32 failures in204 checks under both
Linux engine versions. Static-wall CCD passes do not establish moving-body safety.
More substeps and SoftCCD did not repair the crossings. A very large speculative
prediction distance caused false near-miss impulses and was rejected.

Two specialists authenticated the pinned Rapier source archives independently.
Their CCD tier policy excludes sweeps between two dynamic bodies classified as
bullets. The isolated stock-source rebuild now reproduces 32 failures in 207 checks
on both Windows and Linux. A separately built relative-convex sweep candidate
prevents crossing but retains 16 failures: penetration is 17.78–136.41 mm across
30–300 m/s against the unchanged 5 mm bound. Near-miss and mask controls pass.
Those modified libraries remain outside the selected dependency lock. The native
experiment is run 48691513292; its green collection jobs retain nonzero adverse
probe exits and do not establish physical acceptance. No production engine
migration is recommended on this basis.

## Export isolation and licensing

Godot4.7.2 remains the reference; Godot4.8 stable is an isolated candidate with
Rapier v0.36.1. The production dependency lock remains unchanged. The separate
addons/rapier/dependencies.physical.lock.json records authenticated dependencies.

The2D and3D packages use the same native library basename. Godot's exporter
flattens those paths, allowing one library to overwrite the other. The evaluator
pipeline gives each dimension a distinct filename, records descriptor changes,
and verifies unchanged native bytes. It then extracts its ZIP into a path with
spaces and runs the actual exported main scene with both backends.

Bundles include the engine's embedded copyright/license inventory, Rapier and
native dependency notices, project license status, dependency/source provenance,
payload hashes and the extracted-binary result. Stage schema 2 also binds the
final override and extension registry to their generated byte hashes; export
settings and registry regeneration require explicit authenticated ledgers.
Successful source launches alone
do not qualify exports. No public project license is granted by this experiment.
Donor implementations and artwork were not copied.

## Recovery and acceptance

An executor outage interrupted publication after a shared-disk capacity failure.
Recovered source was committed under new identities, with recovery inventories.
Historical local results are retained as historical observations, not transferred
to reconstructed source. Only fresh exact-source CI can qualify the recovered tree.

The dedicated workflow runs four subsystem lanes on Windows and Linux using
Godot 4.7.2, with independent native export jobs. Godot 4.8 requires explicit
candidate selection because its editor incompatibility is already established.
The workflow retains adverse evidence and captures the cumulative route on
hosted Linux with normal timing. Its explicit Dummy audio driver excludes audio
qualification; actual backend and script-error checks remain mandatory. Consult
each source-bound report and workflow run for the current result.

Headless behavior, hosted rendered functionality and physical owner acceptance
are distinct evidence classes. TITAN RTX throughput, physical control feel and
1080p owner frame pacing have not been inferred from software rendering.

Tethers are compliant single segments without wrapping. Complex occupied,
constrained or off-centre vessel transfers are guarded. A separate magnetic
dynamic-support momentum case remains an explicit investigation until corrected
and requalified. Final art, habitat progression, complete combat and production
save migration remain cumulative integration work.

See actors.md, spacecraft.md, transfer-contract.md, integration.md and the current
evidence/recovery indexes for detailed interfaces, provenance and retained faults.

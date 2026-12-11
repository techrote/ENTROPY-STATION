# Physical evaluator: orbital recovery route

Experimental / Draft / HOLD. The portable evaluator is a playable physical
foundation with original diagnostic geometry. Its candidate engine is Godot
4.7.2 with the authenticated stock Rapier 0.36.1 extensions. Godot 4.8's stock
extension combination currently fails editor import and is not the selected
product.

## Start

Extract the complete evaluator archive. On Windows run `000PLAY.bat`; on Linux
run `chmod +x play.sh EntropyStation.x86_64` if extraction loses executable
permissions, then run `./play.sh`. Keep the executable, data pack and
both native libraries together. The package carries its source and dependency
identities, payload manifest, original third-party notices and the result from
running a fresh extraction. No engine installation is required.

The default renderer is Forward+. `PLAY-COMPATIBILITY.bat` provides an explicit
Windows Compatibility alternative. Compare actual running scenes on the intended
Windows 11 / Ryzen 5 5600X / TITAN RTX machine. Hosted software-rendered captures
establish functionality only. Audio is excluded from the hosted capture cohort.

## Complete the salvage route

1. Walk right through the concourse with A/D. Jump with Space across the cargo,
   steps and sloped section. E at the amber airlock performs the real 2D-to-3D
   physical ownership transfer and boards the utility shuttle.
2. Press C to release the home berth. WASD translates; Space/Ctrl controls vertical
   thrust. Arrows or held right mouse rotate; Q/Z rolls. Shift brakes and F toggles
   flight assistance. With assistance off, releasing a control preserves inertia.
3. Fly toward the salvage berth. N enables approach guidance, and manual movement
   overrides it. C captures a berth only when the physical approach is suitable.
   Docking creates a real reversible constraint.
4. Press E at low speed to disembark. Use T to tether to an eligible nearby anchor,
   R to retract, and B to arm magnetic boots. Boots require a suitable surface;
   they do not create arbitrary gravity.
5. Reach the survey core using EVA thrust. G grips or releases it. T releases a
   tether when attached; release it if its reach prevents the cargo return.
   Move the actual core toward the vessel.
6. Release held equipment, approach the vessel's hatch and press E to board.
   The on-screen route ledger records the physical sequence. At the home station,
   Shift+E requests a planar return; unsupported out-of-plane motion or orientation
   is rejected instead of silently discarded.

F1 toggles help and F5 resets the laboratory. The left panel keeps vessel,
assistance, gravity, sensitivity and pitch inversion accessible. V changes the
interior gravity. Resetting or selecting a vessel begins a new laboratory fixture;
it does not count as completing the recovery route.

Tab and the controller can navigate the controls panel. While a widget has focus,
gameplay keys and sticks send a fresh neutral command. Press Escape or controller
B to return to movement. Physics and any enabled approach guidance continue;
changing a setting does not pause the world.

## Compare vessel handling

These are definition values for the unoccupied, undamaged hull. Actual acceleration
depends on crew and cargo mass, available power, enabled nozzles, spool response
and the allocator. The forward values refer to the vessel's -Z axis; the opposite
nozzle bank has 55% of that force.

| Vessel | Dry mass | Nominal forward acceleration | Thruster response | Default assistance |
|---|---:|---:|---:|---|
| Personal EVA rig | 120 kg | 2.2 m/s² | 0.08 s | On |
| Wren utility shuttle | 2,400 kg | 5.0 m/s² | 0.14 s | On |
| Mule salvage tug | 7,200 kg | 2.2 m/s² | 0.42 s | On |
| Needle survey cutter | 1,900 kg | 8.5 m/s² | 0.17 s | Off |
| Raft freight platform | 18,000 kg | 1.3 m/s² | 0.75 s | On |

Try a short thrust input followed by release, then the same manoeuvre with
assistance toggled. The cutter is intended to preserve an inertial survey style;
the utility shuttle provides the accessible baseline; the tug and freight
platform require more anticipation. These are control-design intentions, not
a substitute for human control-feel assessment.

Controller input includes left-stick translation, right-stick pitch/yaw,
LT/RT roll, A/LB vertical movement, X interaction, B docking, Y boots, RB braking,
and D-pad equipment/assistance. Physical controller ergonomics remain unverified.


## Capture sustained gameplay on the owner machine

Press F6 or **Capture 60 s** while playing. Continue the manoeuvre normally for
one minute; press F6 again to save earlier. **Open captures** opens the report
folder. The HUD also displays live FPS. This is an explicit gameplay recording;
it does not automatically time cold startup.

The JSON records the declared product source and dependency receipt, including
native-library hashes and an experimental-native override when one is declared.
It labels that metadata `declared_receipt_not_rehashed`; the live capture does not
rehash executable or library files or claim to authenticate them at runtime.
The portable build qualification performs its separate payload verification.
The report also records renderer and adapter, logical canvas size, actual window
size, content scaling and3D resolution scale. Logical1920×1080 canvas coordinates
do not imply a1920×1080 window or framebuffer. Match the actual window size and
scaling for hardware comparisons. It additionally records
vessel and assistance state, start/end route context, actual fixed ticks,
wall-clock frame intervals, p50/p95/p99/maximum frame times, average sampled FPS,
engine timing monitors and peak active-body/contact counts. Original integer
microsecond frame intervals are the authoritative samples; derived millisecond
intervals and parent control callback costs are included for later analysis.
JSON decimal conversion can slightly round derived floating summaries; exact
integer samples permit independent recomputation.

Engine monitors are sampled once per presentation callback. The separate parent
control cost covers the laboratory's command/coordinator callback; it excludes
the actor, vessel and native solver callbacks. Frame intervals are wall-clock
measurements, not GPU timer-query timings. Every report keeps
`owner_hardware_acceptance=false` for an explicit owner decision and distinguishes
scripted, headless and normal interactive captures. Saving the file happens after
the capture window.

For comparable runs, keep the same vessel, assistance, renderer, resolution and
route segment. The profile records its actual context; a vessel switch or domain
transition remains visible in the start/end state instead of being silently
treated as a matched benchmark.

## Evidence and remaining boundaries

The cumulative headless test moves the player and vessel using real controls and
forces. It does not teleport bodies to complete objectives. Separate variant
tests begin at declared hatch fixtures to exercise all five vessels, duplicate
handoffs, crew occupancy and selected gravity.

Read `PROVENANCE.json`, `EXPORT-QUALIFICATION.json` and `MANIFEST.json` in the
portable folder for the exact product. Source documentation links to the retained
numerical reports and failures. A successful main-scene smoke test establishes
portable startup and simultaneous backend loading; the full source suites and
rendered route carry the broader gameplay evidence.

Opposing dynamic contacts remain unqualified, including the tested ordinary
EVA, utility-shuttle and cutter speeds. The isolated native experiment still
retains 3D capsule penetration and hull angular-momentum failures; its custom
binaries are not selected. Magnetic attachment to
dynamic supports retains a separate angular-momentum investigation. Tethers are
single compliant segments without obstacle wrapping. Arbitrarily transformed
physical host nodes, occupied or constrained vessel dimension transfers and
unsupported inertia-frame projections are rejected. The actor is a force-driven
capsule, not a finished articulated character. Final environment art, survival
progression and construction-resource authorization belong to the parallel
missions.

Useful owner feedback is the vessel and assistance mode, exact source identity,
the manoeuvre that felt wrong, whether equipment was attached, and sustained
frame pacing during that manoeuvre. Production admission and merge remain HOLD.

# Habitat infrastructure implementation and integration contract

ES-HABITAT-SIMULATION-RENAISSANCE-003. Experimental / Draft / HOLD.

This module models well-mixed gas compartments and a small interacting infrastructure graph. It does not solve rigid bodies, cellular material simulation, a complete electrical circuit, CFD, fire engineering, or radiation transport. Those distinctions matter when interpreting its qualification.

## Runtime entry points

Preload `res://simulation/habitat/habitat_simulation.gd` and instantiate the RefCounted script. No autoload, engine object, native package, or physics backend is required.

| Method | Result and ownership |
|---|---|
| `load_graph(graph)` | Accepts baseline habitat v1 compartments/connections; returns `{ok,errors,generation}`. Validates before replacing state. |
| `configure_infrastructure(spec)` | Configures separate infrastructure arrays. Initial-content operation only; rejected once a command or physical step has occurred. |
| `advance(delta_s)` | Accumulates all elapsed time, runs bounded 0.1-second graph steps, returns steps, simulated_s, pending_s, caught_up. |
| `compartment(id)` | Deep copy with gas_mol, temperature_k, pressure_pa, oxygen_partial_pa, radiation_sv_s, fire_w, global generation. |
| `machine(id)` | Deep copy with delivered_w, output_w, power_fraction, operating_state, temperature_k, trip state. |
| `command(request)` | Validated, generation-fenced mutation receipt. Resource authorization and debit belong to gameplay. |
| `snapshot()/restore(snapshot)` | Plain versioned data, without Node/RID/renderer references. Restore is transactional and validates references and conservation. |
| `totals()/balance()` | Gas/coolant/fuel mass, thermal plus battery energy, and external-ledger residuals. |
| `take_events()/take_force_requests()` | Drain immutable copied outboxes. Physical forces require mission 001's authority. |

A strict foundation graph remains independent of the extra infrastructure schema. `habitat_scenarios.gd.demo_infrastructure(roles)` creates the playable district specification. `diagnostic_scenario()` supplies a standalone ten-compartment example for scientific qualification.

Infrastructure arrays are keyed by stable ID internally: circuits, power_links, machines, reservoirs, pipes, thermal_nodes, thermal_links, fires, radiation_sources, structures, gas_sources, batteries. IDs must be unique across graph and infrastructure. Unknown gas species, dangling connections, invalid temperatures/capacities, negative quantities and nonfinite values are rejected.

## Time and dormant state

Gas, thermal exchange, fluid transport and machine energy use 10 Hz steps. Power allocation, protective interlocks and hazard controls run at 2 Hz. Shared event envelopes report 60 Hz tick coordinates by multiplying the infrastructure step by six. Presentation may interpolate independently.

Closed or pressure-equilibrated gas links are skipped. Unpowered machines already at local temperature skip thermal work. Compartment state does not depend on scene visibility: leaving a room cannot reset its atmosphere, coolant, storage, damage or temperature. Streaming code may call advance for bounded elapsed-time reconciliation, and it must retain the returned debt.

Fire output is reset only in compartments referenced by persistent fire definitions, including extinguished fires. Initial graph loading and restore canonicalize all compartment fire outputs once, preventing stale or forged nonfire-room hazards. Multiple active fires still sum their actual output. Radiation fields are recomputed on configuration, restore and shielding commands; unsupported source moves reject. Their static fields do not require a repeated all-room scan at every control tick.

Each call performs at most 2,000 graph steps, corresponding to 200 seconds of simulation. Additional elapsed time remains in pending_s. Calling advance(0) continues a debt. No path silently discards elapsed time. The main game must make catch-up visible and stop claiming it has reconciled a sector until caught_up is true.

The present implementation still scans small graph collections at their declared subsystem rate. Its qualification is for a district, not millions of dormant machines. Large-world aggregation, sleeping connected components and strict cost budgets remain future work.

## Gas and energy model

Compartments have fixed physical volume. Their ideal-gas pressure is

`P = n R T / V`

with `R = 8.31446261815324 J/(mol K)`. Total internal energy is `U = sum(n_i Cv_i) T`. Oxygen availability is its partial pressure, not a generic room safety flag.

Pressure-driven openings use a compressible orifice approximation, discharge coefficient 0.62, upstream mixture molecular mass and heat-capacity ratio. The critical pressure ratio is `(2/(gamma+1))^(gamma/(gamma-1))`; below it, flow is choked. The unchoked branch joins continuously. The alternate `linear_conductance` model is explicit and configurable per connection; it is a diagnostic/gameplay approximation, not a hidden replacement.

Transport moves the actual upstream species proportions and their enthalpy `Cp T dn`. This cools a decompressing source and can warm the receiving compartment. Equalization therefore differs from copying a pressure value. Internal links conserve total gas mass and combined internal energy. Vacuum transfer enters explicit species, mass and enthalpy sink ledgers.

Each transfer is bounded by available moles and internal energy. A pressure-equilibrium bisection prevents a large port or timestep from reversing the pressure difference within one transfer. Sorted stable IDs make operator ordering independent of JSON dictionary ordering. This is a conservative operator-split model; arbitrary graph ordering is not claimed to be an exact continuous flow solution.

O2 and N2 use calorically perfect diatomic heat capacity `Cv=5R/2`; Ar uses `3R/2`. CO2 and water vapour use declared constant representative Cv values. High-temperature dissociation, condensation, humidity chemistry, molecular diffusion, spatial jets, turbulence and acoustic shock waves are outside this model. At equal pressure the current graph does not perform molecular diffusion.

The ventilator is a powered regulator connected to a finite gas tank. Gas is transferred from that tank into its configured destination until the setpoint or supply pressure is reached. A dead supply or isolated circuit cannot create atmosphere. `inject_gas` is an explicitly external source transaction for equipment integrations; it must be paired with resource authorization by its caller.

Primary equation references, checked 10 December 2026:

- [NIST CODATA molar gas constant](https://physics.nist.gov/cgi-bin/cuu/Value?r=).
- [NASA Glenn mass flow choking](https://www.grc.nasa.gov/www/BGH/mflchk.html). The ideal, calorically perfect nozzle relation supplies the choked-flow limit. The module adds an explicit discharge coefficient and finite-volume conservation bounds.

## Thermal and power networks

Thermal exchange between two finite capacities uses the exact two-node exponential relaxation solution for fixed conductance. It conserves energy and cannot overshoot pairwise equilibrium. Machine-to-compartment exchange is a lumped conductance; it represents simplified convective/conductive coupling rather than airflow CFD. Coolant adds a separate finite heat capacity.

Separate thermal_nodes represent finite structural thermal mass without pretending walls are powered machines. The full district refuge uses a declared 12 MJ/K hull capacity (equivalent to 24 tonnes at a representative 500 J/kg/K) initially at 293.15 K, with 4,800 W/K contact (600 m2 effective surface at a representative 8 W/m2/K). These are content assumptions, not measured station properties. Compressed-air filling heats the gas; the hull actually warms as it absorbs that energy. There is no temperature reset or infinite room heat sink. The additive v1 snapshot migration supplies an empty thermal_nodes map to older saves and preserves their previous energy, rather than retrofitting invisible structure.

Electrical circuits are connectivity nodes, joined by switchable power links. Connected generators and finite batteries supply loads in deterministic priority order. A nominal circuit voltage supports interpretation; this is an aggregate DC dispatch model, not an impedance or Kirchhoff solver.

Generators dispatch only the required electrical power. Their specified efficiency determines the external input energy and waste heat. Loads consume actual supplied joules, split between retained heat and explicitly exported mechanical work. Batteries have energy and capacity bounds, plus finite charge/discharge rates. Overload trips a rated circuit and recomputes the allocations before energy is integrated.

A thermal trip is derived from actual machine temperature. Reset requires actual cooling below a separate threshold. An isolated disabled hot machine can remain physically warm while its circuit receives reserve power for cooling; a connected overheated source blocks reset.

The energy ledger includes generator input, electrical generation and consumption, battery transfers, useful work, rejected heat, gas sources/sinks and chemical fire heat. Balance compares actual thermal plus stored electrical energy with initial energy and the declared external terms.

## Coolant, fire, radiation and structure

Reservoirs contain finite liquid mass and heat capacity. Directed pipes have valves, pump dependencies, flow capacity and damage leakage. Transfer carries the liquid's heat. Leakage removes both mass and energy; repair closes the damage path but never refills the reservoir. Coolant refill is a separate external mass/energy transaction with a capacity check.

The representative cooling loop models pump-assisted heat exchange against a finite reservoir and a linearized external radiator bath. It does not solve pipe pressure waves, boiling, cavitation, complex fluid composition or hydraulic power. Pump work outside retained heat is recorded as exported mechanical work. A damaged return loses reservoir contents even if the pump is stopped, representing a gravity/pressure-fed rupture at the declared leak rate.

The fire model uses a limited carbonaceous-fuel reaction, `C(s)+O2 -> CO2`. It consumes real finite fuel and compartment oxygen, produces CO2, and adds declared chemical heat. Total material mass includes the fuel. Extinction thresholds and burn rates are explicitly representative content parameters. This is not predictive flame propagation, smoke/toxicology or validated combustion chemistry.

Radiation sources provide a declared unshielded effective dose rate in Sv/s. Optical shielding applies `exp(-optical_depth)`. This is a gameplay exposure interface with specified attenuation, not spectrum/material/distance radiation transport. Full 3D shielding and particle transport are deferred.

Structure exposes a modular thermal-damage rule: sustained temperature above a configured threshold consumes integrity, opening a specific real pressure boundary at failure. Repair closes that boundary. It does not claim finite-element stress analysis, fracture mechanics or rigid-body debris. Pressure requests include aperture pressure difference, mass flow and a pressure-force upper bound; mission 001 supplies geometry and applies forces to its exclusively owned bodies.

Pressure requests use the shared schema_version/tick/sequence/generation/graph_id/event_type/payload envelope. Their sequence shares the infrastructure event counter. The payload names both compartments and the connection, reports Pa, kg/s, N and seconds explicitly, and identifies mission_001 as the physics authority. Consumers must drain the bounded outbox regularly while physical sectors are active; dormant bulk reconciliation does not replay body impulses.

## Commands and resource transactions

Every request requires an integer sequence, expected_generation, action, target_id and a source_id identifying its issuer. The default source is operator. Sequence watermarks are per source; a UI sequence of one million cannot invalidate an NPC sequence of one. Accepted mutations increment global generation. Duplicate/stale requests reject without changing authoritative resources.

Useful actions:

| Action | Extra fields |
|---|---|
| set_connection | open_fraction in [0,1] |
| set_flow_model | model; conductance_mol_s_pa for the linear model |
| repair_machine / reset_machine | none; replacement must be needed, reset requires cooling |
| set_machine | enabled |
| set_ventilator_target | target_compartment_id, an existing physical compartment |
| set_breaker / set_power_link | closed |
| repair_pipe | none; actual damage required |
| set_valve | open_fraction |
| repair_structure | none; damage required |
| set_shielding | optical_depth |
| inject_gas / consume_gas | species_mol, temperature_k for external injection |
| refill_coolant | mass_kg, temperature_k |
| extinguish | none |

The simulation validates physical feasibility; inventory, placement rights and component costs belong to gameplay. Gameplay should prepare the resource debit, submit a fresh fenced command, and commit its debit only after acceptance. A rejected command must leave inventory and structure unchanged.

## Playable causal sequence

The generator in the switchroom starts with a failed component and the service bus open. A damaged coolant return drains its finite 45 kg reserve at 0.18 kg/s. The powered generator produces waste heat. The pump moves that heat into coolant, and the radiator rejects it to the declared environment.

Repairing the pipe, replacing the generator component and closing the service breaker establishes a working loop. The ventilator then transfers real air from the 60,000-mol district reserve into the refuge to an 88 kPa setpoint. The regulator is powered control over stored compressed air, not a 700 W compressor. Its 500 mol/s district flow limit and 90 m3 tank are explicit content parameters for the large refuge. The standalone small diagnostic retains 12,000 mol, 35 mol/s and an archive destination for comparison with its first trace.

The actual atmosphere, available oxygen, finite air reserve and machinery heat change together.

Energizing without repairing the leak eventually exhausts coolant. The generator overheats, trips the shared electrical bus, and stops ventilation. Its temperature subsequently cools naturally; a tripped flag remains until reset. That retained protection state is intentional.

Post-failure recovery can use the reserve circuit: seal the leak, refill coolant, disable/isolate the hot generator, close the bus tie and service breaker, let finite battery power run the priority cooling pump, reset the cooled generator, then re-enable it. This demonstrates rerouting, consumable coolant, storage depletion and thermal recovery without arbitrary instant restoration.

## Qualification and limits

The initial implementation in specialist commit 5bcc1f734e3eae0f51d207480db21703017e47af passed 165 headless checks in the integrated candidate 0b8ae769107e5ba5c7213b73e09b6dc1f17abad1, GitHub Actions run [48677607082](https://github.com/techrote/ENTROPY-STATION/actions/runs/48677607082), on Windows 2025 and Ubuntu 24.04 with the pinned Godot 4.7.2 engine. Later changes require their own receipts; an earlier pass is not inherited proof.

Tests exercise ideal-gas pressure, closed enthalpy mixing, analytical adiabatic choked-tank drainage, choked/subsonic continuity, extreme-volume ratios, explicit vacuum/source ledgers, exact finite-capacity heat exchange, electrical dispatch and isolation, finite battery exhaustion, liquid mass/heat transport, oxygen-limited fire, effective shielding, corrupt snapshots, replay protection, bounded elapsed-time debt, and both failed and repaired coolant cascades.

Initial Linux observations: analytical tank mole error 2.2781e-8 relative; repaired archive 88,000 Pa; repaired generator 311.190 K after 600 seconds; failed branch retained a genuine thermal trip; mass residual 5.34e-12 kg and coupled energy residual 1.34e-5 J in the recorded scenario. These are measured numerical residuals, not physical uncertainty bounds.

Headless tests do not qualify rendering performance, real hardware frame pacing, physical controls, docking, rigid-body forces or owner acceptance. No Rapier qualification is claimed. Production admission remains HOLD.

## Extended qualification and rejected input trace

The full-size configuration and reserve-powered recovery extension passed 211 local headless checks on the pinned engine. A later adversarial extension exposed five failures in 219 checks: individually finite values near 1e308 could overflow derived gas, component or injection energy. The old source accepted the resulting invalid state. This rejected behaviour and the exact affected source are retained in [infrastructure_adverse_receipt.json](infrastructure_adverse_receipt.json).

The correction validates derived and aggregate extensive quantities before publication/mutation. It also accepts native StringName dictionary member names, which GDScript dot assignment generates and JSON serializes as strings; arbitrary engine objects remain rejected. A malformed scalar connection entry is rejected without a runtime script error. The expanded local suite passes **223 checks**, including an actual all-dot gameplay bridge request and native snapshot restoration. The receipt lists source hashes and command.

The full-size 480 m3 refuge reaches 88,000 Pa and 18,480 Pa oxygen partial pressure after 30 simulated seconds from a finite 60,000-mol pressure reserve; 50,094.2057 mol remain. The original small diagnostic is preserved separately. A failed generator is cooled with real reserve-cell power and 20 kg of externally accounted replacement coolant, then reset and returned to service; the trace records 319.179 K and 334,800 J battery energy after recovery.

### Thermal integration correction

The first full-world campaign exposed a physically meaningful omission: pressure and oxygen recovered, but adiabatic filling left the refuge above the gameplay thermal limit. The original full-size numerical trace above predates the finite hull addition and remains a comparison, not the selected thermal result.

With the explicit finite hull, the expanded local suite passes **229 checks**. At 30 seconds, the 480 m3 test refuge is at 87,980.497 Pa with 18,475.904 Pa oxygen partial pressure, leaving 49,289.6205 mol in the tank. After another 100 seconds of coupled filling/heat exchange, the gas reaches 308.1527 K and the hull reaches 294.7555 K. Total gas, machine, coolant, battery and hull energy closes to 1.43e-5 J in this trace. The unchanged safety limit remains 275–310 K; the explicit warm-up/cool-down history must settle before a continuous-safe-time claim.

### Dormant activity correction and full recovery audit

An isolated scaling measurement found that empty, sealed compartments still incurred repeated fire-output clearing and static-radiation work. Removing those unnecessary scans changed the measured median model cost per 0.1-second step as follows:

| Sealed compartments | Before, ms/step | After, ms/step |
|---:|---:|---:|
| 10 | 0.01020 | 0.01168 |
| 1,000 | 0.77092 | 0.01154 |
| 10,000 | 10.36264 | 0.00616 |

These are three short 50-step trials on a shared Linux executor, with ten warm-up steps, **no links, machines, fires or radiation sources**. The small-case adverse timing is retained. The experiment isolates redundant hazard scanning; it excludes graph construction, snapshots, active or closed connection traversal, presentation and engine startup. It does not establish rendered FPS or whole-world scalability. All six before/after mass and energy residuals are exactly zero. [The reproducible profile](../../tests/habitat/profile_dormant.gd) and [source-identified raw receipt](dormant_activity_receipt.json) preserve the observations.

The corrected model passes **251 infrastructure checks**, including active multiple-fire summation, extinguish cleanup, static radiation, immediate shielding changes, malformed cached hazards and exact preservation of 1,000 inactive rooms. The separate [full generated-world recovery test](../../tests/habitat/test_cascade_recovery.gd) passes **121 checks** after the change. Its causal values remain unchanged: actual thermal trip, local robot isolation, finite resource repair/refill, 27 seconds of reserve-powered cooling, thermal reset, resumed generation, a breathable refuge and persistent shelter. The actual expedition finishes at 578.2 simulated seconds with refuge 89,286.69 Pa, oxygen partial pressure 18,750.20 Pa, temperature 293.630 K and energy residual 9.54e-7 J. This is functional headless evidence; [the recovery receipt](cascade_recovery_receipt.json) retains the original pre-optimization source identity.

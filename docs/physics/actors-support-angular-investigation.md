# Support-exchange angular residual investigation

## Fresh evidence

The hosted Windows Godot 4.7.2 job [149664304675](https://github.com/techrote/ENTROPY-STATION/actions/runs/48690481221/job/149664304675) ran source `e220a32bdd629068b21b567449641789727bb921`, tree `174caa55055103e2f71a5302edb93b8a06f7a380`, with both actual Rapier backends. Actors passed 155/155, the focused laboratory passed 15/15, and the long-duration suite passed 21/21. Full extended result rows and core summary counts are retained in `docs/physics/evidence/actors-e220-windows472.json`.

The corresponding [Ubuntu job 149664305180](https://github.com/techrote/ENTROPY-STATION/actions/runs/48690481221/job/149664305180) independently passed the same 155 actor, 15 laboratory, and 21 long-duration checks. Its support experiment retained the same four angular failures, with loaded residuals 9.87127/9.88913 kg·m²/s for support-first order and 9.89315/9.90668 for actor-first order. Its complete extended rows are retained in `docs/physics/evidence/actors-e220-linux472.json`. Godot 4.8 did not reach these suites because the pinned Rapier extension failed editor method binding; no 4.8 actor result is inferred.

The selected support controller still fails the dedicated free-platform test: total linear-momentum residuals were 23.3166 and 23.3280 N·s; angular residuals were 384.105 and 374.841 kg·m²/s in 2D and 3D respectively.

The isolated common-phase exchange reduced the maximum measured linear residual to 0.000519 N·s across both creation orders. It did **not** qualify angular closure. Loaded angular residuals were approximately 9.87–9.91 kg·m²/s and remained approximately 9.79–9.89 after six no-force ticks. Four of 18 assertions failed. The 2 kg·m²/s limit is unchanged. The experiment remains unselected.

## Next diagnostic measurements

The isolated experiment now records, without changing force or torque formulas:

- Node versus read-only physics-server body origins at the paired-force publication phase.
- Declared versus actual inverse-inertia-derived mass properties.
- Both actual centre-of-mass offsets.
- Predicted angular impulse from any mismatch between the chosen lever arms and the actual pre-solve force application origins.
- Sparse paired momentum traces at the publication phase.
- Independently measured direct-server momentum at the loaded and flushed observations, alongside the unchanged Node-property assertions.

The 3D momentum calculation already uses the rotated body inertia tensor, not componentwise world inertia. The matching 2D residual means a 3D gyroscopic issue alone cannot explain the observations. Position/velocity publication phase, force application lever arms, actual mass properties and backend integration remain hypotheses until these new measurements execute. Reading another body's direct state is diagnostic only; it is never mutated.

## Qualification boundary

No fresh run is claimed for this telemetry checkpoint. It does not select a controller, change momentum tolerances, replace the retained baseline adverse test, or infer owner-hardware performance from the hosted headless loop.

## Independent controls added after the residual was observed

The isolated suite retains all 18 original assertions and their tolerances. It adds two contact-free paired-force cases, one for each body creation order. These use ordinary RigidBodies with the same explicit mass and inertia scales, both collision layers and masks disabled, zero gravity and zero damping, and a single Node physics callback applying the force/torque pair. They contain no astronaut control callbacks. Actual callback duration determines the expected force impulse. Loaded and flushed linear residuals must remain below 0.05 N·s; the new contact-free angular limit is 0.05 kg·m²/s.

A separate no-contact, no-torque control follows a planar rotor and an anisotropic 3D rotor for at least 600 actual ticks. The 3D rotor starts away from a principal rotation axis. The observation retains both rotated explicit-inertia momentum and direct-server inverse-tensor momentum, plus kinetic energy. It tests 2D scalar momentum, 3D world momentum (0.05 kg·m²/s limit), and energy change (0.5 percent limit). These controls are diagnostic; they do not change the controller or its tolerance to obtain a pass. The expanded suite intends 36 executed checks. No result for the new controls is claimed before execution.

Separately, source `612490a44bd05217086a94426b03cc1ba303e6da` qualified the canonical-host actor guard on both operating systems: 297/297 actors, 15/15 laboratory, and 21/21 sustained checks. Actor adapter and primary-test Git blob identities match specialist checkpoint `647f1640b6d7688bfe2addc10a7e4ff2213c6a1f`; exact results are retained in `docs/physics/evidence/actors-612490-both-platforms.json`. Its support exchange still has the four angular failures and does not include the new telemetry or controls.

## Executed telemetry and independent controls: source beb3691

Source `beb3691f7379983e181f2507b9ba377179baeffd`, tree `94605c757f0ea597be3db5b5c028de64ff02fe5a`, ran on both operating systems in [run 48694166852](https://github.com/techrote/ENTROPY-STATION/actions/runs/48694166852). The Windows job is [149676910360](https://github.com/techrote/ENTROPY-STATION/actions/runs/48694166852/job/149676910360), and the Linux job is [149676910496](https://github.com/techrote/ENTROPY-STATION/actions/runs/48694166852/job/149676910496). Both report actual `RapierPhysicsServer2D` and `RapierPhysicsServer3D`, with 297/297 actor checks, 15/15 laboratory checks, and 21/21 sustained checks passing. Neither actor job contains a script error. All exact core and extended result rows are retained in `docs/physics/evidence/actors-beb369-both-platforms.json`.

The expanded isolated experiment executed all 36 checks and retained eight failures on each operating system. The original four angular support assertions still fail. The new contact-free pair fails loaded and flushed 3D angular closure in both creation orders; its planar angular checks, linear impulse checks, and all four free-rotation controls pass. The numerical results below agree across operating systems apart from small planar rounding differences.

| Case | Loaded angular residual, 2D / 3D (kg·m²/s) | After no-force flush, 2D / 3D (kg·m²/s) |
|---|---:|---:|
| Support first, contact active | 9.87127 / 9.88913 | 9.79323 / 9.86877 |
| Actor first, contact active | 9.89315 / 9.90668 | 9.81511 / 9.88629 |
| Bare contact-free pair, either order | 0.007726 / 0.121826 | 0.007909 / 0.131104 |

The publication-phase diagnostics found zero Node/native body-origin discrepancy and no missing direct states. Actual COM offsets were zero. The maximum declared/native inertia relative error was `4.111e-8`; the integrated predicted force-couple residual was at most `6.454e-6` N·m·s. Independently measured native-state angular momentum matches the large support residual. Those observations establish agreement at the public PhysicsServer boundary. Later pinned-source inspection shows that the exposed transform and mass properties are wrapper caches, while velocity getters read the native engine. The agreement therefore does not independently exclude a deeper native pose/property discrepancy. Immediate impulse-response tests are required to test that distinction.

The contact-free pair applied force for exactly 120 callbacks / 2.0 seconds. Its loaded linear residual was 0.003662 N·s, with the expected individual force impulses within the unchanged 0.002 m/s velocity tolerance. The torque-free anisotropic rotor followed 600 actual ticks / 10 seconds: 2D angular drift was zero, 3D drift was 0.016014 kg·m²/s, and 3D energy changed by 0.28236 percent. This small free-rotation drift cannot by itself explain the matching approximately 9.9 kg·m²/s contact error in both dimensions.

The next bounded discriminator is an equal-duration fixed-step sweep of a matched capsule/pad pair, with contact enabled and disabled. A separate paired-impulse probe will sample native momentum immediately after publication and after simulation, to distinguish an algebraic force-exchange error from later integration/contact effects. This is an experimental inference to test. No selected actor force formula or acceptance threshold has changed.

## Equal-duration timestep and contact discriminator

The next experimental checkpoint retains every previous check and adds eight bounded cases. Six cases use ordinary capsule/pad bodies and the same force pair at 30, 60 and 120 physics ticks per second, with contact independently enabled and disabled. The driver schedules exactly 2.0 seconds of applied force and 0.1 seconds without force, counting its actual physics callbacks rather than counting rendering or test-loop iterations. Warm-up lasts 0.2 seconds. The actor and pad have the same explicit masses and inertia models as the support experiment, zero gravity and damping, and zero friction/restitution. The force is (400, -1400, 0) N; the astronaut's imposed torque is zero. These bare bodies contain no actor control callbacks. The origin is zero to limit floating-coordinate cancellation; the original 500/600-metre-origin observations remain unchanged.

Two more cases apply paired impulses at 60 Hz with contact enabled and disabled. Each impulse is F times the actual callback delta. The reaction torque impulse uses the same pre-publication native COMs and the actual body-origin offset expected by the application API. Native total linear and angular momentum is measured immediately before and immediately after every pair, before any following solver step. Loaded and flushed observations then measure the later simulation result.

The original 36 checks and their limits remain intact. The new cases keep the existing 0.05 N·s linear limit, the 2 kg·m²/s contact angular limit, and the 0.05 kg·m²/s contact-free angular limit. Immediate impulse-pair closure has a separate 0.05-unit bound. There is no automatic pass based on a convergence trend. The suite intends 104 checks when every bounded case completes. The driver is confined to `tests/physical/`; no selected astronaut source has changed. Results require a fresh hosted execution.

## Separate snapshot mass-publication probe

Spacecraft native-response tests exposed a pinned-backend distinction between published Node mass properties and the mass used by an immediate native impulse. Actor snapshot import also rescales explicit inertia and then writes mass. Its existing roundtrip cases use the unchanged 100 kg mass, so they do not qualify this boundary.

The isolated suite now additionally compares the selected adapters with two small experimental subclasses. Each imports 200 kg and then 60 kg, changes position and orientation, and receives linear/angular impulses in the same tick. Native pose and velocity increments are checked against the imported mass and rotated inertia tensor. The subclasses use the spacecraft-qualified publication sequence: flush the pending 3D transform, reset native mass properties, restore explicit mass/centred COM/inertia with PhysicsServer setters, and issue a zero central impulse to force pending native recomputation. The zero impulse must leave native linear and angular velocities unchanged. Baseline and candidate observations are retained separately.

These eight import observations add 44 checks, bringing the expanded experiment to an intended 148 checks. No selected actor has adopted this helper yet. Promotion requires actual actor-native proof, followed by primary actor and cumulative integration checks; it is separate from support-force selection.

## Pinned source clarification: force API and diagnostic scope

The actual release source was inspected at [`v0.36.1/src/bodies/rapier_body.rs`](https://github.com/appsinacup/godot-rapier-physics/blob/v0.36.1/src/bodies/rapier_body.rs), Git blob `dac06f70b8165952e2b62cd79abb3d7f299a22de`. Its `apply_central_force`, `apply_force` and `apply_torque` convert the supplied quantity using the most recent space timestep and call the native impulse API immediately. The separate constant-force API is not used by these experiments. Thus a held-force-versus-impulse distinction cannot explain this particular Node-phase path. The explicit impulse control instead checks timestep conversion, application-point moments and immediate exchange closure.

The same source shows that the public direct-state transform and inverse mass/inertia are wrapper-maintained values. Linear and angular velocity getters read through the native engine. The telemetry's zero Node/direct-state pose difference and matching declared inertia do not, by themselves, prove synchronization of the deepest Rapier state. The report now limits that conclusion to the exposed PhysicsServer boundary. The changed-mass impulse response and immediate paired momentum measurements are deliberately stronger observations than reading cached property values. No dependency source was changed or copied into the product.

## Executed timestep and import results: source 0be4f57

Source `0be4f57f198fb4ca3096c14a8dbb78498221207f`, tree `f9d7d27af9052ebb346cb1de6c1e67cfd2517e67`, ran all 148 checks on both operating systems in [run 48697151372](https://github.com/techrote/ENTROPY-STATION/actions/runs/48697151372), actor jobs [149687185313 (Linux)](https://github.com/techrote/ENTROPY-STATION/actions/runs/48697151372/job/149687185313) and [149687185397 (Windows)](https://github.com/techrote/ENTROPY-STATION/actions/runs/48697151372/job/149687185397). The experiment retained 26 failures with zero script errors. Primary actors remained 297/297, laboratory 15/15, and sustained checks 21/21. Exact rows are retained in `docs/physics/evidence/actors-0be4f57-both-platforms.json`.

### Equal-duration contact sweep

Each force case applied exactly 2.0 seconds of force, then observed 0.1 seconds without force. Contact-enabled cases reported real contacts in both backends; contact-disabled cases reported none.

| Rate | Contact-free loaded angular residual, 2D / 3D (kg·m²/s) | Contact-enabled loaded angular residual, 2D / 3D (kg·m²/s) |
|---|---:|---:|
| 30 Hz | 0.003929 / 0.005981 | 7.40005 / 7.45819 |
| 60 Hz | 0.014138 / 0.024902 | 29.27378 / 29.92664 |
| 120 Hz | 0.091479 / 0.064209 | 50.01807 / 40.42969 |

The contact case does not converge toward the unchanged 2 kg·m²/s limit at smaller fixed steps. The 120 Hz no-contact case also fails its unchanged 0.05 kg·m²/s limit. Raising the tick rate therefore cannot be presented as a qualified fix.

At 60 Hz, the explicit impulse contact probe measured a maximum immediate angular exchange error of only 0.000187 / 0.000366 kg·m²/s, but loaded angular residuals grew to 29.27325 / 29.92664 after simulation. The force and impulse paths give essentially the same later result. This supports a narrower inference: the large observed growth occurs during subsequent simulation/contact progression rather than from an algebraically omitted publication couple. It does not establish the internal native solver cause. All linear limits remained satisfied. The selected support controller and original failures remain unchanged.

### Snapshot import result and minimal correction

Both selected adapters already produce the correct 1 m/s increment for the 200 kg and 60 kg imports. The automatic-COM path therefore does not exhibit the spacecraft's stale-mass failure in these active standing fixtures.

Both selected adapters do expose a stale pose immediately after import. The planar pose discrepancy is 5.38516 m with 0.65 rad rotation discrepancy. The volumetric discrepancy is 6.70820 m, with a 0.615387 maximum basis-axis discrepancy. The 3D angular impulse consequently differs from the imported rotated-inertia expectation by approximately 4.9674 N·m·s. The full-publication candidate flushes 3D transforms and reduces that error below 6.34e-7 N·m·s, with zero publication-only velocity/spin change; it does not flush the 2D pose, which remains stale.

The justified correction is explicit transform publication after accepted imports in both dimensions, with corresponding activation/departure coverage. An unconditional spacecraft-style COM setter is inappropriate for selected astronauts: compact traversal offsets the collision capsule and relies on automatic shape-derived COM. No mass-reset or fixed-COM helper is selected. These findings motivated the next primary test revision covering same-tick standing/compact imports and frozen/seat reactivation while preserving every former test; its actual qualification is recorded below.

## Minimal actor correction qualified: source 57654da

The actual [57654da run](https://github.com/techrote/ENTROPY-STATION/actions/runs/48699476343) passed 429/429 primary actor checks, 15/15 focused laboratory checks and 21/21 sustained checks on Windows and Linux, with zero actor script errors. Actor adapter and primary-test blobs exactly match `4950532daa13aaa83903edabc5b6e31027e0b423`. Exact rows and blob identities are retained in `docs/physics/evidence/actors-57654da-both-platforms.json`.

The selected correction flushes pending transforms after accepted full-snapshot import and active participation publication in both dimensions. It preserves automatic COM and does not reset mass properties. Twelve observations per OS exercise 200 kg and 60 kg imports in active, inactive/reactivated and seated/disembarked modes. Position error is zero, maximum basis-axis discrepancy is `2.981e-8`, immediate linear impulse error is zero, and maximum angular-impulse discrepancy is `7.563e-7` N·m·s. Prescribed velocity and spin are retained.

Real compact capsules report local COM (0, -0.324999988, 0) m. New actor admission guards reject compact transfer/boarding and explicitly unsupported compact full-snapshot restoration before mutation. The deferred stand-up interval remains closed until the actual shape and COM settle; ordinary compact presentation snapshots remain available. A newly constructed centred standing body is admitted without an artificial extra tick.

The expanded experiment now has 18 failures in 148 checks: all eight previously observed import failures are resolved, while the original and contact/timestep support failures remain. Its historical `selected_baseline_snapshot_mass_*` labels now exercise the corrected selected actor; the pre-fix evidence remains bound to source 0be4f57. The selected support adverse suite still has three failures in six checks. No support controller or threshold changed.


## Live actor metadata qualification and retained process stall

The observation-hook addition in combined source `a93d8aa87a9941dba20f68c15c483c2a569a5f19` passed 473 primary checks on Linux and on an unchanged Windows retry, with 15 laboratory and 21 sustained checks per OS. It refreshes only derived geometry and actual body inertia in coordinator captures. The new actor round trip confirms receipt/coordinator/actor agreement, compact COM/refusal, standing recovery, separate carried volumetric mass-model fields on planar return, persistent references and one physical owner. Actor forces and the support experiment remain unchanged; selected adverse failures are still 3/6 and experimental failures 18/148.

The first Windows primary process timed out after 300.156 seconds without a result marker or script error. The unchanged retry completed 473/473 in 18.594 seconds. No available phase trace localizes the original stall or establishes its cause. Test-only checkpoint `50c959875a90019906a7d4f508718ced3dc84845` adds 37 low-frequency phase markers for the parent's next combined run; it is diagnostic instrumentation, not a demonstrated fix. Exact successful and adverse rows are in `docs/physics/evidence/actors-a93d8aa-both-platforms.json`; the timeout and retry remain separate in `actors-a93d8aa-process-stall.json`.

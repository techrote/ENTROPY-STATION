# Native momentum state and joint phase corrections — ES-PHYSICAL-005

**Experimental / Draft / HOLD.** The `state-v1` candidate passes the original
18 nominal native scenarios and gyro-enabled free-rotation scenario in f32 at
the unchanged **0.001 kg·m²/s** final bound, using both original angular oracles.
The gyro-disabled negative control retains its two failed checks, so the complete
historical cohort is **118/120**, not an unconditional pass. Wider off-centre,
high-spin and lifecycle tests retain adverse results. This is an independently
selectable research correction, not a selected production dependency.

The first coupled patch, its seven original f32 failures and all previous raw
results remain unchanged in [native-momentum-005.md](native-momentum-005.md).
The complete new numerical records and compressed trajectories are indexed in
[evidence/momentum-state-joints-005/qualification-index.json](evidence/momentum-state-joints-005/qualification-index.json).

## Native angular momentum as integration state

The first coupled integrator repeatedly reconstructed world angular momentum
from a quantized f32 angular velocity. Read-only analysis showed accumulated
rounding larger than the local representability floor; the original bound was
not proven impossible. The new state candidate retains each eligible body's
world angular momentum in f64 between native steps. Native position, orientation,
linear velocity and angular velocity remain their original `Real` types.

Current-pose constraint velocity increments contribute `I_world * delta_omega`
to the native momentum coordinate. Applied world torque contributes its actual
per-substep impulse. The midpoint orientation integrator derives angular
velocity from the new world inertia. This is a per-body integration rule; it
contains no global pair-momentum target, measured-error subtraction, scripted
pose repair or arbitrary impact velocity replacement.

The retained state is valid only while the current native angular velocity,
orientation, principal inertia and principal frame match its last publication.
An authored change reconstructs the momentum from the new physical state.
Body copying, retirement/reinsertion and deserialization discard the private
cache. Serialization deliberately omits it, preserving the existing serialized
state representation. Gyro-disabled, locked, static, kinematic and soft-frame
paths do not adopt this angular integration rule. Native applied torque impulses
update the retained momentum with their requested physical impulse. Damping acts
on that coordinate with the existing `1/(1 + dt*damping)` law.

Two independently measured numerical mechanisms accompany state retention.
World inverse inertia is constructed from the actual native principal-frame
columns using f64 arithmetic and rounded once to native `Real`. The native
`effective_angular_inertia()` accessor inverts its actual stored symmetric inverse
tensor with f64 arithmetic, then returns the same native matrix type. Its old
square-root comment is corrected. It still returns **I**, and the historical
probe still multiplies that matrix by native angular velocity without squaring.
The mathematical accessor contract and both original Rust oracle expressions
are unchanged. Accurate accessor arithmetic is disclosed separately because it
changes the native readout while leaving the measured physical trajectory alone.

## Matched original-cohort controls

All rows use the original synchronized 20-scenario Rust oracle and its original
120 checks. The native crate remains f32, with the exact selected wrapper feature
union, pinned dependency lock, four solver substeps and dedicated two-worker
pipeline. The historical CCD fixture source remains the recovered prior control.

| Native mechanism | Failed checks | Material observation |
|---|---:|---|
| Authenticated predecessor | 16 | Native hull and gyro errors reproduce exactly. |
| First coupled contact/inertia transport | 7 | Residual f32 accumulation and readout errors remain. |
| Persistent angular state only, on first coupled | 5 | Gyro-enabled physical/effective H passes; some cutters remain adverse. |
| State plus current principal-frame inertia | 3 | All 18 nominal scenarios pass; gyro effective readout remains adverse. |
| State, current inertia, accurate effective-inertia inversion | 2 | Only the intentional gyro-disabled negative remains. |
| Hardened native impulse/damping/lifecycle state | 2 | The original numerical outcomes remain qualified. |

The final original-fixture values before unrelated joint or CCD changes are:

| Original scenario | Physical H error, kg·m²/s | Native-effective H error, kg·m²/s |
|---|---:|---:|
| Cutter impact, 60 Hz | 0.0004972772 | 0.0006609828 |
| Cutter impact, 120 Hz | 0.0001682348 | 0.0002387920 |
| Cutter impact, 240 Hz | 0.0000963666 | 0.0004882813 |
| Gyro-enabled free rotor, 60 Hz | 0.0003374154 | 0.0005459150 |
| Gyro-disabled free rotor, negative control | 7882.1148616 | 7882.1143790 |

The accessor-only control leaves all physical-H values unchanged. The negative
control's effective-matrix readout changes by ordinary inversion rounding; its
physical trajectory and large physical failure are preserved.

## Joint phase and reaction-point correction

A separate `joints-v1` patch addresses native rigid joint reactions. Original
joint rows are rebuilt before biased solving, but the unbiased relaxation pass
previously reused geometry from before orientation/position integration.
Rebuilding the rows at the current phase closes most of the ordinary dock and
rope error, while preserving accumulated impulses without reapplying warmstart.

A second mechanism remains when a fixed joint's two positional-error anchors
separate. Equal and opposite force impulses at distinct current points introduce
an internal couple. Finite rigid-body pairs now use one current midpoint for
the reaction Jacobians; the original positional errors remain in the constraint
right-hand side. Static/frontier and translation-locked lanes preserve their
existing application-point interpretation. SIMD joint rows also gather current
world inertia instead of reusing the first substep's orientation-dependent
inverse tensor. Generic/multibody joint rows are outside this correction's scope.

The following matched f64 controls isolate the geometric mechanisms, separately
from f32 representation error. The common-point prototype and final source's
unused-field cleanup have separate identities in the evidence index.

| Scenario | First coupled | Relaxation refresh | Current SIMD inertia and common point |
|---|---:|---:|---:|
| Rotating fixed dock, 2 seconds | 17.749695 | 0.000051544 | 3.64e-12 |
| Nonprincipal fixed dock | 46.091458 | 0.09366875 | 2.60e-10 |
| Rotating fixed dock, 10 seconds | 88.385048 | 0.000257744 | 6.18e-11 |
| Off-centre rope | 0.6485120 | 2.27e-12 | 2.27e-12 |
| 256 bodies / 255 fixed joints | 61.593291 | 71.042766 | 1.42e-9 |

All values are final physical H errors in kg·m²/s; all these corrected f64 cases
also meet their unchanged effective-H and energy gates. The inertia-only
addition to the relaxation control is retained, including its 71.122883 large
assembly failure, rather than credited with the common-point improvement.

The final joint source also compiles and executes with the actual 2D wrapper
feature union, including its block solver. In f32, planar fixed-pair H improves
0.0920527→0.0000796977, ten-second fixed-pair 0.460488→0.000532291, and off-centre
rope 0.0677125→0.00000234135. These three cases pass their strict 0.001 gates.
The 256-body planar assembly improves 114.9322→0.0670343 H but still fails its
strict H and P gates; its P error is 0.00398913. This is not full assembly closure.

## Extended and lifecycle boundaries

The separately hashed 26-case cohort adds ordinary free rotation at 60/120/240 Hz,
nontrivial COM/principal frames, ten-second rotation, external torque, damping,
friction, restitution, docks, ropes, intermediate-axis spins and a large joint
assembly. It does not replace or weaken the original 120-check cohort.

With `state-v1` before joint changes, ordinary one-body free rotation at all
three rates, ten-second shifted-frame rotation, world torque, damping and their
combined external ledger pass both 0.001 H gates. The two-second shifted-frame
case retains a native-effective error of 0.00148505 while physical H is
0.000331111. Off-centre impact cases retain physical H errors of approximately
0.012–0.100 at ordinary 5 m/s. Larger spins also retain absolute-H failures as
the f32 readout scale grows. All 33 failed checks among this wider 150-check
cohort remain in the raw evidence.

The explicitly uncapped approximately 939 rad/s anisotropic free rotor exposes
a separate convergence boundary in the original six-iteration midpoint rule:
its f64 peak energy reaches 5.407 times the initial value. Native H conservation
alone does not qualify this integrator at that speed. The separate capped rotor
retains the native per-step angular cap and its actual momentum loss; requested
and measured spin are recorded independently. A bounded integration successor
requires its own tests and identity.

Ten ordinary-speed lifecycle cases exercise native setters, inertia/COM/frame
replacement, single and repeated torque impulses, impulse at a world point,
serialization, sleep/wake, native retirement/reinsert and gyro reenable. They
pass **41/42** applicable checks. Every independent physical-H ledger passes.
The point-impulse native-effective H readout is 0.00130313, above 0.001, while
physical H is 0.000189996 and P error is 2.44e-7. That adverse readout is retained.
Authored state edits add only their immediate, declared pre/post physical
momentum change to the external ledger; future measured state is never fitted.
Native impulses use their requested physical impulse directly.

## Reproduction and integration boundary

Use `native_momentum_005.apply_momentum_patch(crate_root, mode, reports)` on an
isolated exact Rapier 0.36.1 source tree. Modes `joints-v1` and
`coupled-joints-v1` select the independent rigid-joint correction. `state-v1`
selects the existing contact correction plus the new native state/inertia
correction. `state-joints-v1` additionally selects the joint correction. Every
selected original, patch and output hash is authenticated before any write.
The original `stock`, `contacts`, `transport` and `coupled` byte sequences remain
available and unchanged. CCD, Parry geometry and Godot API compatibility remain
separately selected mechanisms.

The later independently selectable translation/planar-state successor and its
fresh actual-application support results are documented in
[native-momentum-state-v2-005.md](native-momentum-state-v2-005.md). It preserves
these v1 controls and does not erase this document's adverse results.

The native build tool retains exact original/resolved locks, crate checksums,
compiler profile, features, source hashes and executable identities. Research
binaries are not installed into selected application dependencies. Full wrapper,
Windows/Linux, actor, docking, tether, export and extracted-executable
qualification remain parent integration responsibilities. The actual application
support 2×2 controls separately establish that reciprocal application reactions
and the first native contact correction together close the selected six-check
2D/3D support fixture; this document does not relabel that earlier native package
as the new state candidate.

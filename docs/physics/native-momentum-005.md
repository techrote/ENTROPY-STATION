# Native momentum correction research — ES-PHYSICAL-005

**Experimental / Draft / HOLD.** The selected Godot 4.7.2 / stock Rapier 0.36.1
dependency remains unchanged. The first coupled native candidate materially
improves angular dynamics, but still fails seven original checks in native f32.
It is not a qualified replacement backend.

## Authenticated reference and unchanged oracles

The predecessor synchronized probe was recovered from artifact **16481612344**,
SHA-256 `4a4aade4e206355023a9de2eb2d650f0d96683da3bac379924987f09f362d75c`.
Its source is byte-identical to research commit
`117959308538c42655174e1b36933e6f851061e1`. The wrapper seed is
`7bd25b62de20078419f059e6a157df5ded350902`; original dependency locks, manifests,
feature unions and native crate archives were recovered with the artifact.

The unchanged Rust probe SHA-256 is
`d38d6e3bb99f72b7c16bc87fc0a805101eb8b2f1cc49ad1a64a2f662eccfb4f8`.
Fresh execution of its authenticated original native implementation reproduces
**120 checks, 16 failed checks, eight failed scenarios** and the historical
numeric hull/gyro errors. The sampled states follow a completed native pipeline
step; public Godot transform caching cannot explain these errors.

Every original comparison below retains both angular oracles: independent
`R diag(I) Rᵀ ω` reconstruction with f64 arithmetic from the actual native basis,
and the native effective inertia matrix multiplied by angular velocity. Orbital
momentum uses the actual centre of mass and declared reference origin. The
effective-inertia accessor returns **I**, despite its stale square-root comment;
it is never squared. The original final **0.001 kg·m²/s** requirement is unchanged.

## Mechanisms and independently selectable patches

Three interacting native mechanisms were identified in the exact source.

- The original gyro update integrates the body-frame Euler torque explicitly
  and limits angular-momentum magnitude. That does not preserve the world
  angular-momentum vector through a finite orientation step.
- Solver world inverse inertia is held constant while orientation changes
  during substeps. A transported angular state therefore requires the current
  inertia wherever torque or contact impulses act.
- Contact impulse arms are frozen from an earlier manifold state. Reusing those
  arms after the bodies have moved introduces an internal angular-momentum
  error. Updating only initial manifold generation does not close the later
  substep ledger.

The `transport` alternative integrates world angular momentum through a native
Lie midpoint orientation step, derives the resulting angular velocity from the
new inertia, updates solver inverse inertia, and applies external torque at the
current orientation. Computation uses f64 internally; native state remains the
crate's original `Real` precision. It is an integration rule, with no pair-wide
momentum reset, state projection, or application script repair.

The `contacts` alternative refreshes each finite dynamic pair's normal and
friction Jacobians, inverse effective masses and optional block coupling at the
current substep poses. Both impulses act at the same current application point.
The existing manifold normal and separation tracking remain in place. The
current contact eligibility mask excludes translation-locked, static and
kinematic/frontier lanes. Rotation-locked bodies retain the original gyro
integration path, but contact refresh can still apply to them: their external
constraint reaction must not be represented as a closed-pair conservation test.

The `coupled` alternative applies both. Simple angular transport without the
matching solver changes made some hull cases worse; that rejected control is
retained separately. A same-generation contact-point change alone also left the
major hull errors. The coupled correction is evaluated as its own candidate.

`native_momentum_005.apply_momentum_patch(crate_root, mode, reports=None)` accepts
an isolated exact Rapier 0.36.1 crate. All selected source hashes, patch hashes,
hunk positions and modified hashes are checked before writing. The same four
source files are byte-identical in the relevant 2D/3D and f32/f64 archives. The
patch touches no CCD, Parry geometry or Godot wrapper files. Compilation and
qualification are still required for each actual dimension and feature union.

## Original fixture results

All quantities below are final pair angular error in kg·m²/s. These f32 results
use the historical hit-gap-all CCD control and its exact selected wrapper
feature union, with no fixture, mass, velocity or solver-parameter changes.

| Scenario | Original physical oracle | Coupled physical oracle | Coupled effective-inertia oracle | Original bound met by both? |
|---|---:|---:|---:|---|
| Utility, 60 Hz | 25.943171 | 0.000241 | 0.000061 | Yes |
| Utility, 120 Hz | 9.960023 | 0.000064 | 0.000122 | Yes |
| Utility, 240 Hz | 9.085565 | 0.000732 | 0.000854 | Yes |
| Cutter, 60 Hz | 141.231644 | 0.000686 | 0.001080 | **No** |
| Cutter, 120 Hz | 60.192966 | 0.000705 | 0.001709 | **No** |
| Cutter, 240 Hz | 23.716744 | 0.000678 | 0.001221 | **No** |
| Gyro-enabled free cutter | 4.427239 | 0.001242 | 0.003323 | **No** |
| Gyro-disabled negative control | 7882.114862 | 7882.114862 | 7882.112933 | **No** |

The original f32 cohort changes from **104/120 to 113/120 passing checks**.
The corrected capsule scenarios retain their angular gates, and all six hull
physical reconstructions are below 0.001. Three cutter effective-inertia checks,
both gyro-enabled checks and both gyro-disabled negative-control checks remain
failed. Neither of the original oracles has been removed from admission.

## Precision control and remaining f32 error

A separate native f64 build uses the corresponding Rapier/Parry f64 crate
archives already pinned in the original wrapper lock. Both original and coupled
f64 builds explicitly remove the f64 Rapier package's default block solver so
that this mechanism matches the selected f32 scalar contact solver. Original
and resolved feature unions, locks and checksums are retained. This is a
bounded native precision control, not a Godot engine precision migration.

The original f64 implementation still fails **16/120 checks**: precision alone
does not correct the mechanisms. The coupled f64 implementation passes all
18 nominal scenarios and the gyro-enabled free rotor. Its maximum final angular
error over those scenarios is below **4.21×10⁻¹¹ kg·m²/s**. The original
gyro-disabled negative control remains failed, giving **118/120 overall**.

The f32 remainder is not simply an impossible tolerance. Read-only analysis at
the actual final free-rotor poses finds per-body errors of 0.001448 and 0.002112
for initial spin magnitude 7,400.9. Nearest representable f32 angular velocities
for the original conserved momenta would produce only 0.000375 and 0.000416
error. A local adjacent-float diagnostic reaches 0.000085 and 0.000278. It is
not a global lower-bound proof or a runtime correction; it shows that the
observed accumulated error exceeds local representation error.

The same trajectory has a peak effective-versus-physical inertia discrepancy
of 0.00655 kg·m², inverse/physical matrix identity error 7.38×10⁻⁷ and angular
velocity round-trip error 3.88×10⁻⁷ rad/s. Native f32 inertia inversion and
repeated conversion between angular velocity and momentum both matter.
Higher-precision accessor inversion alone did not remove the failures. A
separate consistent-inertia experiment changed some contact rounding paths and
made several physical hull errors worse; it is not selected.

## Extended mechanical controls and boundaries

A separately hashed extended native cohort contains **114 applicable checks**.
It reuses the historical sampling and physical-oracle definitions but is never
reported as the original 120 checks. New cases use the same absolute 0.001
angular bound. Rotation-lock reactions are explicitly external; closed angular
gates are omitted for those two cases. Torque cases retain an independent
discrete torque/damping momentum ledger and do not claim a no-work energy gate.

Matched f64 results change from **36 failures in the original implementation
to six with the first coupled candidate**. The corrected cases include
frictionless, Coulomb, twist-friction and restitution contacts; shifted centre
of mass with a rotated principal inertia frame; world torque; angular damping;
combined torque and damping; and ten-second free rotation. Uncapped free spin
up to approximately 94 rad/s passes the bounded energy check, with maximum
observed energy ratio 1.000666. These results do not prove midpoint convergence
for every permitted angular speed or inertia ratio.

The remaining extended failures separate into two mechanisms. The deliberately
capped high-spin case loses momentum through the native π/4-per-frame rotation
cap; requested and actual native states remain in its trajectory. It is a
cap-control result, not evidence of an unexplained internal torque. A rotating
fixed docking pair loses 17.7497 kg·m²/s, and an off-centre rope loses 0.648512.
These joint failures persist in f64 and require their own correction. The first
coupled patch therefore cannot claim general docking/tether angular closure.

A matched follow-up identifies joint relaxation timing: unlike contacts, the
unbiased joint pass removes bias without rebuilding the old geometry after
position integration. Rebuilding those rows from current poses while preserving
their accumulated impulses reduces the two errors to 0.00005154 and 2.27×10⁻¹².
That follow-up remains a separately versioned successor under further joint and
application qualification; it is not silently included in the first patch.

## Reproduction and retained evidence

The portable Python runner requires the pinned Rust 1.94.0 toolchain and uses
the recovered original wrapper lock to authenticate every resolved dependency
archive. It preserves the exact native source hashes, generated probe source,
feature unions, toolchain details, executable hashes and raw trajectories.
Native binaries are copied out of Cargo's reusable target directory so later
matched builds cannot silently replace a recorded executable.

```text
python tools/physical/native_momentum_005.py build --mode stock --precision f32 --work <reference> --reports <reference-reports>
python tools/physical/native_momentum_005.py probe --work <reference> --reports <reference-reports>
python tools/physical/native_momentum_005.py build --mode coupled --precision f32 --work <candidate> --reports <candidate-reports>
python tools/physical/native_momentum_005.py probe --work <candidate> --reports <candidate-reports>
python tools/physical/native_momentum_005.py extend --work <candidate> --reports <extended-reports>
python tools/physical/native_momentum_005.py probe-extended --work <candidate> --reports <extended-reports>
```

Use `--precision f64` for the separately labelled precision controls. Work and
reports must be outside the checkout. `--seed-dir` accepts only the exact
authenticated original Cargo seed; `--cache` controls archive reuse. The
historical probe's nonzero exits remain nonzero whenever numerical checks fail.

The committed [qualification index](evidence/momentum-005/qualification-index.json)
contains before/after counts, original artifact identity and byte hashes for
losslessly compressed native trajectories. Each raw archive can be decoded
with Python `gzip` and parsed one JSON record per marked line. Formal build
receipts and original/resolved manifests and locks accompany the data. These
are Linux CPU native results. Windows, engine integration, long-running coupled
support, hardware performance and owner acceptance remain separate gates.

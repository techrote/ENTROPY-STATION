# Native momentum alternatives, ES-PHYSICAL-005

**Research / Draft / HOLD.** These patches are not selected dependencies. The
canonical source index authenticates the same Rapier 0.36.1 solver source files
in the 2D, 3D, f32 and f64 crate archives. Compilation and qualification remain
separate requirements for every actual feature union and platform.

The Python API `native_momentum_005.apply_momentum_patch(crate_root, mode,
reports=None)` accepts an isolated unpacked crate and selects:

| Mode | Native change |
|---|---|
| `stock` | No change; caller supplies the authenticated stock or prior CCD control. |
| `contacts` | Refresh common-point normal/friction Jacobians, effective masses and block coupling at current substep poses for finite dynamic pairs. |
| `transport` | Integrate world angular momentum through a Lie midpoint orientation step; derive angular velocity from the new inertia and apply external torque at the current pose. |
| `coupled` | Apply both corrections. |
| `joints-v1` | Current-phase finite-pair rigid joint Jacobians, common reaction point and current SIMD inertia. |
| `coupled-joints-v1` | First coupled correction plus independent joint correction. |
| `state-v1` | Current contact correction plus persistent native angular momentum and accurate current inertia arithmetic. |
| `state-joints-v1` | State correction plus independent joint correction. |

Transport uses f64 arithmetic internally but returns the original native
`Real` state. It does not change a crate's precision, remove damping, replace
contact impulses, project a body's position, or reset global pair momentum.
Gyro-disabled and rotation-locked bodies retain the original integration path.
Joint/multibody reactions require independent evaluation. Contact normal
directions and separation tracking remain in the existing manifold machinery;
the refreshed application point closes the instantaneous internal torque ledger.

Early isolated controls established that changing only contact geometry at
initial manifold generation is insufficient. Transport without current
substep inertia/Jacobians can make hull impact errors worse. The coupled
correction is therefore evaluated separately from its components.

With the original 20-scenario synchronized native probe unchanged, the coupled
f32 candidate retains failures around the original 0.001 kg·m²/s bound. It is
not qualified for global adoption. A separate f64 precision control retains
the original gyro-disabled negative control, while the 18 nominal scenarios
and gyro-enabled free rotor pass their unchanged gates. f64 is a diagnostic
build with its own lock, features and crate identities; it is not evidence that
the selected Godot f32 backend passed those gates.

The patch API verifies every selected original hash, every patch hash, exact
hunk context and every modified hash before changing any file. It does not
touch CCD, Parry geometry, wrapper APIs, application dependencies or tools from
the original probe. Patch receipts list all changes. Use the original native
probe with the same feature union and solver settings for before/after tests.

The versioned state/joint successors have distinct source indexes and patch
files; no first-coupled patch bytes were changed. State-v1 passes all original
nominal and gyro-on cases in f32, with the gyro-off negative retained, but wider
contact/readout and high-spin energy failures remain. See
`docs/physics/native-momentum-state-joints-005.md` and its machine-readable index.

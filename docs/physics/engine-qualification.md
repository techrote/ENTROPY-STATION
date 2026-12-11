# Physical engine qualification

This mission isolates Godot 4.7.2 stable and Godot 4.8 stable with the same
Godot Rapier v0.36.1 2D and 3D package bytes. The foundation project's main scene,
engine pin and rendering settings are retained. The generated evaluation project
uses an explicit override and separately installed addons.

## First actual cross-platform witness

GitHub Actions run [48677319616](https://github.com/techrote/ENTROPY-STATION/actions/runs/48677319616)
tested source 9838373af85ea4a8f3546cec175903adceb5955b on Linux and Windows,
under both engines. All four combinations identified the actual server objects
as RapierPhysicsServer2D and RapierPhysicsServer3D and both version APIs reported
v0.36.1. Setting text alone is not accepted as backend proof.

The first physical suite retained five failures in 26 checks on every combination:
2D angular impulse, 2D/3D constant-force acceleration, and 2D/3D changed-mass impulse.
The angular result was 0.9674819 rad/s against 1 rad/s; the force result was
1.776824 m/s against 2 m/s. The fixtures set the body's damping coefficient to zero
but left Godot's default COMBINE mode active, so the world's default damping
continued to dissipate momentum. This is an experiment-fixture defect, not evidence
for relaxing the force-law tolerances.

The correction explicitly sets both linear and angular damping modes to REPLACE,
with zero damping, on every vacuum-test body. The original test rows remain in the
Actions run and its artifacts. A corrected result is only accepted from a subsequent
exact-source run; this document does not turn that expected outcome into a pass.

The original run already passed thin-wall CCD at 600 m/s against a 4 cm wall,
resting contact bounds, pin constraints, runtime ray-query identity/masks,
simultaneous backend loading and the 64-body retirement check in all four jobs.

## Reproduction

The parent runner copies the project, invokes
tools/physical/install_dependencies.py, imports the generated project and runs
tests/physical/engine_test.gd. The test emits ES_PHYSICAL_RESULT JSON and an
artifacts/physical/engine-result.json with every measured case. The install receipt
records archive hashes and individual installed-file hashes. Engine-provided license
and copyright information is written to godot-runtime-notices.json.

Headless CI qualifies these functional cases. It does not establish TITAN RTX
gameplay throughput, editor interaction quality, unrestricted CCD safety, all joint
types, all processor architectures, or production admission. Draft/HOLD remains.

# Physical engine qualification

**Disposition: Draft / HOLD.** Godot 4.7.2 remains the foundation reference.
Godot 4.8 with the unchanged Godot Rapier v0.36.1 editor libraries has a confirmed
editor-import failure on both Linux and Windows. Stock opposing dynamic CCD also
has a separate, reproducible suitability blocker.

The primary project and dependency lock are unchanged. Generated evaluation
projects use an explicit override, separately installed 2D/3D packages and
independently verified archive and installed-file SHA256 receipts.

## Evidence is scoped by capability

| Capability | Observed result | Boundary |
| --- | --- | --- |
| Dual runtime server loading | Both actual Rapier server classes and version APIs observed on both OSes with both engines | Settings text alone is never proof |
| Vacuum force, impulse, mass change, selected contacts/joints/queries/lifecycle | Historical corrected suite: 26/26 on all four combinations | Applies to that exact source and fixture |
| Godot 4.8 stock editor import | FAIL on both OSes in fresh recovered-source CI | New engine/backend combination is not qualified |
| Fixed thin-wall case | Historical requested 600 m/s was capped by the stock solver; corrected fixture requests 300 m/s | No claim of measured 600 m/s collision |
| Opposing moving round bodies | Genuine tunnelling failures in both dimensions | General CCD suitability remains HOLD |
| Native release export | Separate packaging and extracted-program gates | Editor/runtime tests do not imply export success |
| Owner hardware throughput and control feel | Not accepted | Headless/software-rendered evidence is functional only |

## Original numerical qualification and retained damping failure

[Run 48677319616](https://github.com/techrote/ENTROPY-STATION/actions/runs/48677319616),
source 9838373af85ea4a8f3546cec175903adceb5955b, identified actual
RapierPhysicsServer2D and RapierPhysicsServer3D objects and version v0.36.1 in all
four Linux/Windows × Godot 4.7.2/4.8 runtime combinations.

The first suite failed five of 26 checks in every combination: 2D angular impulse,
constant-force acceleration in both dimensions, and changed-mass impulse in both
dimensions. The angular result was 0.9674819 rad/s against 1 rad/s; the force
result was 1.776824 m/s against 2 m/s. Setting each body's damping coefficient to
zero had left COMBINE mode active, so world damping still dissipated momentum.

The correction sets linear and angular damping modes to REPLACE with zero values
on each vacuum fixture. The existing tolerances were retained.
[Run 48677813764](https://github.com/techrote/ENTROPY-STATION/actions/runs/48677813764)
subsequently observed 26/26 under all four runtime combinations. Those earlier
passes are retained as historical evidence. Reconstructed or modified source must
produce its own report.

The original 600 m/s fixed-wall label was too broad: the stock normalized solver
speed cap is 400 m/s. The recovered fixture now requests 300 m/s and labels that
request explicitly. It also records the configured solver cap. A requested
velocity is never treated as an independently measured incoming velocity.

## Confirmed Godot 4.8 editor incompatibility

Fresh import in [run 48690481221](https://github.com/techrote/ENTROPY-STATION/actions/runs/48690481221)
fails with the unchanged pinned package bytes on
[Linux job 149664305108](https://github.com/techrote/ENTROPY-STATION/actions/runs/48690481221/job/149664305108)
and [Windows job 149664305292](https://github.com/techrote/ENTROPY-STATION/actions/runs/48690481221/job/149664305292).

Both extension initializers report Godot-rust API v4.7.stable.official against
runtime v4.8.stable.official. The failure is a null method binding for
GDScriptTextDocument::foldingRange, hash 3877611628, followed by the godot-ffi 0.5.5
panic at src/toolbox.rs:342. The engine reports gdextension_classdb_get_method_bind
in core/extension/gdextension_interface.cpp:1653. This is native binding failure;
it is distinct from the game's GDScript validation and moving-body collision tests.

Earlier runtime numerical passes do not close this editor gate. A custom build
using an explicitly matching generated API, or a separately qualified upstream
binding strategy, would have a new identity. It cannot retrospectively qualify
the unchanged stock release. No engine migration is recommended.

## Dynamic CCD and isolated native experiment

See [the retained collision investigation](engine-collision-recovery-report.md).
The authenticated Rapier 0.36.1 native source excludes bullet-versus-bullet pairs
from its sweep tier. Moving targets also retain unswept broad-phase boxes and a
stationary target cast in the stock path. More substeps cannot restore a pair
filtered out before time-of-impact evaluation. A huge global prediction distance
caused false near-miss impulses and was rejected.

The separate branch experiment/physical-native-ccd-001 builds both an unmodified
source baseline and a narrowly bounded relative-motion candidate. Its custom
runtime version, compiler identity, source and binary hashes are mandatory.
It does not change this lock's selected sources, override or primary workflow.
Its initial fixture covers translational convex pairs only; rotation, compounds,
mixed mass, transverse impacts, multi-body contact chains and gameplay throughput
remain outside its qualification. A source-inspection review is not a runtime pass.

## Export and redistribution gates

The upstream 2D and 3D libraries have identical native basenames. An export can
flatten the paths and overwrite one dimension even though editor co-loading
works. The parent packager namespaces those basenames in a disposable stage,
records the descriptor derivation and proves unchanged binary bytes by hash.
Qualification requires launching the actual extracted native program from its
portable directory and observing both actual backend identities.

The licence audit reconstructs notices from the pinned wrapper source, all locked
registry crate checksums and pinned standard licence texts. Original crate
archives retain corresponding source and original authorship notices. A completed
notice manifest and byte verification are packaging gates. This source/notice
audit is not a claim of independently reproduced official native binaries.

## Reproduction and result interpretation

The parent runner copies the project, invokes
tools/physical/install_dependencies.py, imports the generated project and runs the
physical suites. Each suite emits ES_PHYSICAL_RESULT JSON and retains its measured
case rows. The adverse collision probe is invoked explicitly and preserves its
nonzero failure code. Core functional success does not rewrite that result.

Dependency receipts record archive and installed-file SHA256 values. Engine
licence and copyright information is extracted through the Godot Engine API;
an unsupported command-line licence flag is not relied upon. Raw logs and
trajectories accompany the exact source identities.

Headless and software-rendered evidence can qualify the stated functions. It
cannot establish TITAN RTX throughput, owner control feel, full editor usability,
arbitrary collision safety, all joint types or production acceptance.

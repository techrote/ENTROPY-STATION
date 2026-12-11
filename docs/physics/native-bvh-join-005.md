# Cooperative deferred BVH join — experimental / HOLD

A separate native scheduling candidate makes Rapier's existing deferred BVH
optimizer join cooperative. Matched deterministic regressions fail in the
unmodified join and pass with the candidate in both dimensions. The patch keeps
the optimizer, its output, and the point at which the broadphase receives that
output. It does not change a contact, timestep, solver parameter, or gameplay
controller.

## Scheduling boundary

Rapier 0.36.1 schedules the deferred optimizer with `rayon::spawn`, then later
waits for its channel with blocking `recv`. The join can itself run on a Rayon
worker. If the optimizer is still in that worker's queue and its peer is
unavailable, the blocking receiver cannot execute the task needed to satisfy
its own wait.

The candidate replaces that wait with `try_recv` and `rayon::yield_now`.
Rayon can execute pending work while the join awaits the optimizer. If no
Rayon task ran, the caller yields to the OS scheduler. Disconnection remains a
failure. The original `finish_deferred_optimize` still executes only after the
completed task is received; optimization is neither disabled nor advanced to
an earlier physical phase.

This is a bounded scheduling correction. It does not imply that every normal
two-worker stock run hangs. Initial Windows startup stalls and one incomplete
Linux multi-workload run motivate the investigation, but identifying the
cause of a particular historical stall requires matching application/stack
evidence. The deterministic regression establishes the unavailable-peer
boundary independently.

## Matched actual-native regression

The test constructs a real `DeferredBvhOptimize` through two ordinary
broadphase updates of 32 collider bounds. It occupies the other worker before
queuing the optimizer on the joining worker. It then calls the actual private
`PhysicsPipeline::join_deferred_bvh_optimize` method. A watchdog releases the
occupied peer after two seconds, allowing the failing stock control to exit
cleanly instead of wedging the test process.

| Native dimension | Original join | Cooperative join | Optimized tree |
| --- | --- | --- | --- |
| Rapier2D 0.36.1 | 3/4 pass; queued-task progress fails | 4/4 pass | Exact representation equality |
| Rapier3D 0.36.1 | 3/4 pass; queued-task progress fails | 4/4 pass | Exact representation equality |

The other three controls exercise an already-completed task, a caller outside
a Rayon pool, and a disconnected producer. They preserve the declared
completion/failure behavior. The candidate's observed queued-task joins took
30.937 μs in 2D and 41.943 μs in 3D; these single observations establish bounded
completion and are not throughput or application frame-time measurements.

Both matched pairs use the selected wrapper's exact Rayon 1.12.0,
rayon-core 1.13.0, crossbeam-deque 0.8.8, crossbeam-epoch 0.9.21, and
crossbeam-utils 0.8.23 archive versions and checksums. Test-only dependencies
absent from the wrapper lock are admitted only from the authenticated Rapier
crate lock and recorded separately. Full resolved feature graphs, original
and resolved locks, source patches, test executables' hashes, and raw failure
logs are retained in the [machine-readable index](evidence/native-bvh-join-005.json)
and [raw archive](evidence/native-bvh-join-005-raw.zip).

The initial causal prototype using the original Rapier crate test lock is also
retained. It used older Crossbeam versions, so it is not substituted for these
subsequent exact-wrapper threading results.

## Independent selection and reproduction

`tools/physical/native_bvh_join_005.py` requires the exact original pipeline
module hash `31e0c921654bb7b7156011e53af869aa3774bb003ce64cf638ba452da22b30a4`,
shared by the authenticated 2D and 3D archives. Its test installer appends a
`cfg(test)` module; that test module is not part of Godot native packages.

```sh
python tools/physical/native_bvh_join_regression_005.py \
  --mode control --dimension 3d --work ../join-control-work \
  --output ../join-control-results --target ../join-target --cache ../native-cache
python tools/physical/native_bvh_join_regression_005.py \
  --mode cooperative --dimension 3d --work ../join-candidate-work \
  --output ../join-candidate-results --target ../join-target --cache ../native-cache
```

Repeat with `--dimension 2d` and fresh work/output directories. Run builds
sequentially when sharing a target cache. The control returns 1 with the
retained failing assertion; the candidate returns 0 only when all four
assertions pass. An infrastructure, source, lock, build or completeness failure
returns 2.

The Godot collision builder accepts `--cooperative-bvh-join` independently of
`--mode`. `--mode stock-rebuild` isolates scheduling from collision changes;
`--mode capsule-bvh` composes the corrections. The candidate ID and native
runtime version explicitly include `cooperative-join`. Source/build manifests
remain experimental; their original application scaling, collision, lifecycle,
export and numerical tests require separate qualification.

## Composed Linux application and numerical result

The complete four-library capsule-BVH plus cooperative-join package has now
executed the 13 original application suites at normal timing: 1,633 checks,
zero failed assertions. This includes the original 130-check scaling suite
using two workers. The full historical collision matrix completed 3,737 checks
with six retained hull angular-momentum failures and zero incoming-velocity
mismatches. The original capsule 5 mm requirements remain unchanged.

Fresh standalone comparisons also retain byte-identical results with and
without this scheduling correction: all 20 original native trajectories,
128 nonparallel geometry signatures and 512 discovery-scope trajectory steps.
The original native momentum instrument still has 16 adverse checks. The
cooperative join does not repair angular momentum.

The first application harness used an obsolete editor identity instrument:
`--editor --script` observes the editor's default singleton servers and wrongly
required active gameplay solvers. Its four failed identity assertions and
overall `CORE_FAIL` receipt are preserved. A separate, source-authenticated
EditorPlugin then verified both registered native classes and exact package
versions during ordinary editor startup and shutdown, passing all five checks.
The stage was verified before instrumentation and after full restoration.
Active runtime identity passed its own five checks. This distinction is kept
explicit; the original receipt has not been rewritten as green.

The [composed Linux index](evidence/collision-005-cooperative-linux.json) binds
the distinct package manifest, original build identity, actual API-input
supplement, all application and matrix receipts, and native comparisons. Its
[byte-exact raw archive parts](evidence/collision-005-cooperative-linux-raw.zip.parts.json) preserves the
full trajectories, failed instrumentation, corrected editor observation,
source patches, locks and build logs. Windows, native exports and owner-hardware
acceptance require their separate evidence.

Recover the unchanged archive with `python tools/physical/reassemble_evidence.py docs/physics/evidence/collision-005-cooperative-linux-raw.zip.parts.json --output /absolute/path/collision-005-cooperative-linux-raw.zip`. Every part and the complete original SHA-256 are verified before the output is installed.

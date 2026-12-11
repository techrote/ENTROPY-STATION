# ES-PHYSICAL-005 collision corrections — experimental / HOLD

Two independently selectable native corrections improve the recovered
`relative-convex-hit-gap-all` experiment: a qualified parallel capsule manifold,
and spatially indexed relative CCD discovery. Selected application dependencies
and mission 004 remain unchanged. Native momentum closure remains open.

## Authenticated starting point

The selected application is `d8ffd76e46248f51ccffbf2d2e2f374ec29ae956`.
The recovered experimental source is
`117959308538c42655174e1b36933e6f851061e1`. The original hit-confirmed sweep
fragment and orchestration are preserved verbatim. The later experimental
fixture is also preserved verbatim as `engine_collision_native_001.gd`, Git blob
`61ff072ddc0f829af0d01878f4f66178ca18bb8f`; the selected application's older
`engine_collision_adverse.gd` is unchanged.

Artifact 16478664908 was downloaded and verified against SHA-256
`9ee023c6220212b271aa6e8c904664d8b118c43620143af776062946af505f8f`.
Its original Rapier 0.36.1 and Parry 0.31.1 archives, locks, patches and raw
trajectories were recovered. The separately authenticated native momentum
instrument was rebuilt with Rust 1.94.0 and the exact original wrapper feature
union. It reproduced the original 120 checks / 16 failures across 20 scenarios,
including exactly matching hull angular residuals. A subsequent original-source
rebuild produced the same raw native output bytes.

## Parallel capsule contact

Parry3D's original aligned capsule manifold selects one endpoint from a whole
interval of equally close segment points. In the original 100 kg astronaut
fixture, the resulting 0.58 m lever arm creates about 4.12694 rad/s of initial
spin. A single-contact solve cannot represent the parallel line of support.

The correction clips the common segment interval and creates two endpoint
contacts, with distinct tracked feature identities. It is restricted to lateral
axes parallel within a 1e-5-radian numerical tolerance. Skew, endpoint-only,
degenerate and other original one-point cases keep their original geometry.
Transitions retire unmatched warm-start data. Actual colliders, mass, inertia,
solver tuning, impulses and post-step poses are not replaced or repaired.

| Original native fixture | Previous peak sampled overlap | Corrected peak sampled overlap | Unchanged bound |
| --- | ---: | ---: | ---: |
| Capsule, 60 Hz | 46.504759 mm | 0.094069 mm | 5 mm |
| Capsule, 120 Hz | 46.504929 mm | 0.094069 mm | 5 mm |
| Capsule, 240 Hz | 60.910147 mm | 0.069878 mm | 5 mm |

Each corrected capsule case has zero final pair angular-momentum residual in
the original synchronized native oracle. The other 17 native scenario
trajectories remain exactly equal. All 16 original hull/free-rotor failed
checks remain failed; no broader conservation claim follows from this patch.
The depth metric measures actual capsule segments at completed native steps.
It does not establish full between-sample rotating-capsule nonpenetration.

The direct native diagnostic passes 191 checks, including antiparallel axes,
partial/endpoint overlap, unequal capsules, near-parallel boundaries, zero/short
segments, arbitrary common rotations, swapped pair order, positive separation,
and persistent two-point → one-point → absent contact. A separate comparison
finds all 128 fresh nonparallel manifold geometries exactly equal to unmodified
Parry3D.

The actual four-library Godot 4.7.2 Linux candidate subsequently completed the
original 23-profile, 3,737-check matrix with six failures, all six being the
retained vessel angular-momentum failures. All 14 round profiles and all three
astronaut capsule profiles pass. Requested and measured incoming velocities
match in every retained scenario; the capsule profiles use 4.5 m/s per body.
The Godot-observed capsule peaks are 0.094070, 0.094070, and 0.069871 mm at
60/120/240 Hz. Editor import and both actual Rapier identities are verified.
This package predates the later no-origin index fastpath and cooperative join;
its native source identity is recorded separately from the clean application
stage identity. The six hull failures and owner-hardware limits remain explicit.

## Relative swept candidate index

The predecessor scans every enabled collider for each bullet. The correction
builds an ephemeral BVH of eligible target swept bounds once per CCD phase.
Pre-solve bounds use the same force/velocity prediction as both pair casts;
post-solve bounds use that phase's solved endpoints after nonbullet clamps.
The shared broadphase is not modified. A phase with no bullet origins avoids
the extra index entirely.

Candidate results are sorted in original enabled-collider iteration order.
This preserves the predecessor's finite-precision sequential TOI reductions
and filter order. Pair masks, hooks, true uninflated hit confirmation, positive
gap and original tolerances remain in place. Rotation and compounds retain
their existing skip boundaries in this selected candidate.

The exact index core is compiled separately against Parry2D and Parry3D. It
matches exhaustive ordered AABB candidates in sparse, dense and opposing-sweep
populations from zero to 2,048 colliders, with no missed independently computed
translating circle/sphere hits. The 2D diagnostic passes 42 checks and includes
nonmonotonic identifiers representing recycled handle ordering.

Indexed and exhaustive native implementations produce exactly equal serialized
body states and contact impulses over 512 steps across eight scope controls:
idle, masked, sensors, compounds, rotating bodies, ordinary convex contact,
0.25 mm near misses, and body retirement/reuse. These are equivalence witnesses,
not new physical acceptance for rotating or compound CCD. The 20 original native
momentum trajectories likewise retain exact output equality when only discovery
is changed. Candidate counts and separate matched AABB-query timings are retained;
one-shot timings during compilation are not accepted throughput measurements.

## Reproduction and evidence

`tools/physical/native_collision_005.py` applies strict source-hash-checked
patches independently. `native_collision_build_005.py` builds `stock-rebuild`,
`hit-gap-all`, `capsule`, or `capsule-bvh` packages with four distinct
dimension/role libraries, full generated APIs, original/resolved locks,
authenticated crate archives and source/binary provenance.

The standalone instruments can be rebuilt and executed with one command per
alternative, using Rust 1.94.0 and disposable paths outside the checkout:

```sh
python tools/physical/native_collision_probe_005.py build-run \
  --mode hit-gap-all --work ../native-prior-work --output ../native-prior-results \
  --cache ../native-cache --target ../native-target
python tools/physical/native_collision_probe_005.py build-run \
  --mode capsule --work ../native-capsule-work --output ../native-capsule-results \
  --cache ../native-cache --target ../native-target
python tools/physical/native_collision_probe_005.py build-run \
  --mode capsule-bvh --work ../native-index-work --output ../native-index-results \
  --cache ../native-cache --target ../native-target
python tools/physical/native_collision_probe_005.py compare \
  --reference ../native-prior-results --candidate ../native-capsule-results \
  --output ../native-capsule-comparison.json
python tools/physical/native_collision_probe_005.py compare \
  --reference ../native-capsule-results --candidate ../native-index-results \
  --require-discovery-equivalence --output ../native-index-comparison.json
```

Run builds sequentially when sharing a target directory. These commands preserve
the original 120-check momentum instrument and independently report the new
191-check 3D and 42-check 2D instruments. A complete run still returns 1 while
historical hull/free-rotation failures remain. Original Parry also fails the
new two-contact manifold expectations, explicitly identified as new diagnostic
expectations rather than historical assertions. Exit 2 denotes incomplete or
unauthenticated evidence. The comparison command checks raw-log/build hashes,
the unchanged 5 mm capsule bound, all 17 unaffected trajectories, the 128
nonparallel controls, and optional exact discovery equivalence.

`native_collision_qualify_005.py --native-candidate <manifest> --stage <fresh>
--output <reports> --cache <isolated-cache>` runs the recovered historical matrix.
Default scope requires exactly 23 profiles and 3,737 historical assertions.
It records requested and observed incoming velocities independently, verifies
stage bytes before each profile and after restoring overrides, and distinguishes
completed adverse physics (exit 1) from incomplete infrastructure/identity
evidence (exit 2). Native custom builds and actual Godot/Windows qualification
must be assessed separately from these initial standalone native observations.

The machine-readable index is
[collision-005-native.json](evidence/collision-005-native.json).
The accompanying approximately 2 MB
[raw evidence archive](evidence/collision-005-native-observations.zip) retains
full native before/after trajectories, manifold and candidate observations,
source patches, original source/locks and build logs. Exact hashes appear in
the index. `analyze_collision_005.py` independently regenerates the capsule
comparison from the two native logs without altering any original bound.

The completed Godot matrix is indexed separately in
[collision-005-linux-godot.json](evidence/collision-005-linux-godot.json), with
[full raw trajectories, native source, build logs and stage ledgers](evidence/collision-005-linux-godot-raw.zip).
Its clean-source repetition also retains the preceding interrupted ENOSPC
attempt as incomplete infrastructure evidence. The result index never treats
that interrupted attempt as a completed physical qualification.

The first immutable package also has a separately bound
[actual generated API input supplement](evidence/collision-005-api-inputs.zip).
It records the docs-bearing class API actually found in Cargo's codegen outputs,
the authenticated `gdextension-api` 0.5.1 JSON selected for FFI, and ten generated
Rust FFI/table files. The source/build/binary hashes bind that supplement to the
original package without rewriting its manifest. The hand-dumped C header is
not misidentified as the FFI generator's actual input.

The independently selectable [cooperative deferred-BVH join](native-bvh-join-005.md)
addresses a separate scheduling boundary; its numerical and application
qualification is distinct from the capsule and candidate-discovery results.

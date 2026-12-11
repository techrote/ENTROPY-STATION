# Independent CCD contact review

## Observed residual

The isolated relative-convex native experiment prevented the previously observed opposing-body crossings in both dimensions on both hosted operating systems, but it did not meet the unchanged 5 mm overlap limit. The source-qualified experiment reports 207 checks with 16 failures for the candidate and 207 checks with 32 failures for its stock-source rebuild. This review independently read the complete evidence packets from [the retained artifact inspector job](https://github.com/techrote/ENTROPY-STATION/actions/runs/48693907624/job/149676033177); the accompanying JSON preserves artifact IDs, SHA-256 values, source identity, selected trajectories and source-file digests.

For two equal 0.1 m radius bodies, each moving at the speed shown, the candidate's peak completed-step overlap was identical in the reported 2D/3D and Windows/Linux samples:

| Each body's speed | Relative approach speed | Peak overlap |
|---:|---:|---:|
| 3 m/s | 6 m/s | 0.917566 mm |
| 30 m/s | 60 m/s | 17.781776 mm |
| 60 m/s | 120 m/s | 31.055433 mm |
| 180 m/s | 360 m/s | 83.766919 mm |
| 300 m/s | 600 m/s | 136.407976 mm |

The stock-source rebuild's zero sampled overlap in several fast cases is not successful collision handling: those bodies crossed between samples. The retained fixture separately checks ordering and swept-chord penetration.

At 300 m/s, the candidate's first completed collision step already reports approximately zero outgoing velocity and opposing 300 N·s contact impulses, while the positions still overlap by 136.408 mm. The next completed step reports 117.994 mm overlap without another appreciable contact impulse. The ratio is approximately 0.865007. Thus continued ballistic crossing is not the observed residual; the solver has changed velocities while position error remains.

## Source chain and bounded inference

The wrapper's pinned Cargo lock selects Parry 0.31.1. In [Parry's sweep TOI routine](https://github.com/dimforge/parry/blob/3383f51cbbe9af70565427e7a66c605e1557c1fc/src/query/sweep_toi/sweep_toi.rs), the target core separation is the greater of the linear slop and the sum of proxy radii minus that slop. Tolerance is one quarter of the slop. With two 0.1 m spheres and 5 mm slop, the nominal target is 0.195 m between centers: the cast deliberately admits about 5 mm geometric overlap before the normal contact solver runs. Zero-radius box proxies have different behavior: their target is a positive slop gap between cores. Sphere results therefore cannot be asserted to describe every bare spacecraft hull.

The relative-convex fragment retained the stock positive-fraction acceptance rule. A later sweep that starts at the rounded-shape target can return a zero hit fraction, which that rule does not use to clamp. This source behavior is consistent with allowing a contact solver to resolve an already touching pair; it does not by itself bound the subsequent overlap.

The [contact kernel](https://github.com/dimforge/rapier/blob/3406750a38286a0d3c7d0f4be2f9d53153e81d90/src/dynamics/solver/contact_constraint/contact_with_twist_friction.rs) applies compliance to penetrating points and uses a rigid response for separated predictive points. In the [staged solver](https://github.com/dimforge/rapier/blob/3406750a38286a0d3c7d0f4be2f9d53153e81d90/src/dynamics/solver/staged_island_solver/worker.rs), the biased solve precedes position integration; an unbiased solve follows integration and removes contact softness. Therefore the final velocity can already be inelastic even if the earlier integrated position has retained overlap. This ordering supplies a concrete causal hypothesis for the speed-dependent residual. Completed-step traces alone do not establish which internal substep creates the maximum depth.

The [default contact parameters](https://github.com/dimforge/rapier/blob/3406750a38286a0d3c7d0f4be2f9d53153e81d90/src/dynamics/integration_parameters.rs) use a 30 Hz natural frequency and damping ratio 10. At a 1/60 s interval their ERP is about 0.135755, and one minus that value is about 0.864245. This is close to the measured 0.865007 overlap decay. It supports the interpretation of subsequent compliant position correction; it is not an exact derivation because the solver also uses per-group substeps, regularization and iteration ordering.

The [CCD subdivision code](https://github.com/dimforge/rapier/blob/3406750a38286a0d3c7d0f4be2f9d53153e81d90/src/pipeline/physics_pipeline/substep.rs) chooses an interval at least as large as remaining time divided by remaining substeps when it finds an earlier TOI. Its minimum CCD interval merges a short final remainder. The post-solve pose clamp still executes. The minimum interval alone therefore does not explain exceeding the geometric limit when an active valid pair cast can still clamp motion.

## Follow-up experiment boundaries

The engine specialist owns all native changes and numerical qualification. A separate gap-preserving proxy experiment is scientifically relevant because it can isolate the rounded-shape target from the contact-compliance branch. It must preserve the original global prediction distance and 5 mm acceptance bound and carry a distinct native version.

A temporary radius increment of s on each pair proxy with cast slop s changes the target to the original total radius plus s. At s=0.5 mm, this gives a nominal real gap of 0.5 mm with a 0.125 mm root-finder tolerance. Both proxies can borrow their original point clouds through ToiProxy.points() and from_points(); no real collider is inflated.

This introduces a measurable tradeoff: a geometrically valid near miss closer than that surrogate gap can be clamped. Tight near misses must therefore run on the stock-source rebuild, the earlier relative-convex candidate, and the gap candidate. Unchanged global prediction can itself affect close approaches, so a candidate-only result cannot identify which mechanism supplied a false impulse. Rotating, compound, unequal-mass and many-body scenes remain outside this translation-only experiment.

## Exact representative spacecraft geometry

Current original bare spacecraft definitions use a single box collider, with authored bow toward -Z:

| Vessel | Dry mass | Hull size X/Y/Z | Profile speed |
|---|---:|---|---:|
| Utility shuttle | 2400 kg | 3.6 / 2.0 / 5.4 m | 12 m/s |
| Survey cutter | 1900 kg | 2.4 / 1.6 / 8.4 m | 28 m/s |

The survey cutter defaults to inertial flight, so its profile speed is not a hard velocity cap. A bow-on +X fixture must rotate the hull by -π/2 around Y, placing the authored length along X. An unrotated +X fixture instead tests lateral impact. The planar adapter intentionally uses the canonical XY rectangle, respectively 3.6×2.0 m and 2.4×1.6 m. It does not silently project the volumetric bow direction into that plane. Native principal-body axes can differ from hull axes; collision geometry is transformed back so the authored hull dimensions remain correct. Cargo attachments create a compound assembly, which needs its own fixture.

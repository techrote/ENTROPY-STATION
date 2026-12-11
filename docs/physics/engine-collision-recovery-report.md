# Moving-body collision qualification — retained recovery report

## Disposition

**HOLD for general dynamic CCD and production collision admission.** Actual simultaneous Rapier2D/Rapier3D loading and the core force/transfer fixtures are separate capabilities. Do not relabel an adverse collision failure as a pass merely because it was expected.

This report preserves measurements already returned by the executor before it became unavailable. The most recent complete local checkpoint was `52ab439a1adf32448f112fcc97a3f84cbdbc81db`, tree `66c1b2aa2bd2ae95b08badb283456ba556c2539b`. It had not reached GitHub when the executor disconnected. Any recovered source must be rerun under its own exact commit; the numbers below must not be attributed to reconstructed source without a new run.

## Actual default adverse witness

The calibrated fixture ran on Linux under Godot 4.7.2 and 4.8 with the exact pinned Rapier v0.36.1 releases. Both actual backend objects reported Rapier. Each run performed **204 checks and retained 32 failures**.

Each pair consisted of equal 1 kg round bodies with radius 0.1 m, zero gravity, damping explicitly REPLACE/zero, zero friction/restitution and positive explicit inertia. Bodies received their initial velocity once, with no later position repair, artificial contact or velocity clamp. Samples came from actual PhysicsDirectBodyState callbacks and included transforms, velocities, normal contact impulses, contacts and native CCD-active status.

At 3 m/s per body the pair stopped, with about 1.294 mm maximum penetration. At 30, 60, 180 and 300 m/s per body, both dimensions crossed with zero contact samples, unchanged kinetic energy and native CCD active. The relative swept centre chord passed through the origin. Clear near misses preserved velocity/energy; collision-mask-disabled controls crossed deliberately.

The initial 600 m/s request encountered the backend's default 400 m/s cap. Raising the isolated cap to 1024 m/s made the actual 600 m/s velocity persist, but did not fix dynamic crossing. The core stationary-wall test was consequently renamed to request 300 m/s explicitly and retested 26/26 on Linux4.7.2. Earlier fixed-wall results do not prove uncapped600m/s behavior or general dynamic CCD.

## Pinned-source explanation

The native dependency archives were authenticated against upstream Cargo.lock:

- rapier2d0.36.1: SHA256 `b73d84c8e78f4fbd46fb5c800bbdb15cad6ef2bd517de6a4d31fe60edd838f8d`.
- rapier3d0.36.1: SHA256 `033e2edc815d61ab97bd74ed5d1cbea5ebe575218774a7cfedbd3551f0033317`.
- Both archives' `src/dynamics/ccd/sweeps.rs` are byte-identical: SHA256 `c0b9d1b1defea1a0aa1ef839421f4d5de9932c8e849bc56e247115fe8e84d4f9`. The spacecraft specialist independently downloaded and authenticated the2D archive.

Sources are available directly from [the2D crate archive](https://static.crates.io/crates/rapier2d/rapier2d-0.36.1.crate) and [the3D crate archive](https://static.crates.io/crates/rapier3d/rapier3d-0.36.1.crate). The wrapper's pinned source is [7bd25b62de20078419f059e6a157df5ded350902](https://github.com/appsinacup/godot-rapier-physics/tree/7bd25b62de20078419f059e6a157df5ded350902).

The source chain is specific:

1. Godot's CCD property reaches the wrapper's native `enable_ccd`.
2. Native `is_bullet` classifies a dynamic body with `ccd_enabled` as a bullet.
3. `tier_allows` deliberately excludes another bullet. This filter is used in both first-impact splitting and final continuous motion processing.
4. CCD-active status identifies sufficiently fast motion, independently of whether this pair is eligible. It does not prove that an opposing body was admitted to CCD.
5. The broad-phase target boxes remain unswept. Moving targets are treated at their solved end-of-step pose, and the pair cast uses a constant target sweep.

These are verified pinned-source behaviors and strongly explain the binary observations. Native release binaries were not independently rebuilt from this source, and the Dimforge crate metadata marks its source Git tree dirty. Do not claim instruction-level binary causality or pristine-commit reproducibility.

## Rejected workarounds

Reapplying CCD after world entry did not help. Raising CCD substeps from8 to32 did not recover excluded pairs. Soft-CCD prediction1m and20m read back correctly but did not repair crossing. Raising global speculative prediction to20m improved head-on response while creating false impulses and energy loss in clear near misses; that is rejected.

A one-sided CCD diagnostic at speeds3/30/300m/s executed133 checks for each mode. Both flags enabled and both disabled each retained16 failures. Enabling only bodyA retained13: the30m/s2D pair stopped after88.55mm overlap, the3D pair still crossed, and both dimensions still crossed at300m/s. This is not an acceptable asymmetric gameplay workaround.

The initial fixed12-tick higher-rate experiment had insufficient observation duration for some slow near misses. The later fixture uses physical elapsed duration. Initial false-contact gates also incorrectly equated predictive proximity reports with impacts; calibrated controls check actual deflection and energy. These fixture defects are distinguished from genuine crossings rather than discarded.

## Nominal geometry and fixed-rate comparison

The subsequent experiment used actual representative capsule/box geometry and mass, unactuated equal counterparts, one second minimum observation, one harness worker, both dimensions simultaneously, and60/120/240Hz. It retained all failed checks. No profile passed the existing5mm overlap gate.

| Representative case | Dimension | Maximum overlap at60Hz | At120Hz | At240Hz |
| --- | --- | ---: | ---: | ---: |
| Astronaut capsule,100kg, radius0.32m, height1.8m,4.5m/s each | 2D |50.000mm|50.000mm|14.042mm|
| Same astronaut | 3D |127.613mm|89.287mm|40.873mm|
| Utility box,2400kg,2×3.6×5.4m,12m/s each | 2D |300.000mm|101.886mm|7.184mm|
| Same utility box | 3D |300.000mm|100.517mm|5.716mm|
| Survey box,1900kg,1.6×2.4×8.4m,28m/s each | 2D |833.333mm|366.667mm|145.602mm|
| Same survey box | 3D |833.333mm|366.667mm|142.846mm|

The non-round values are an inscribed-sphere overlap lower bound, not the entire hull penetration. Each shape contains its radius-sized sphere, so excess still proves overlap even when the hull rotates. Momentum calculations rotate each explicit body-local inertia tensor by the sampled orientation.

Tail overlap generally improves: the3D astronaut4.5m/s tail maxima were4.892/8.293/7.525mm; utility and survey counterparts had separated by the tail window. Separation did not mean perfectly inelastic response: utility3D relative rebound was0.802/0.290/0.0214m/s; survey3D rebound was1.653/0.997/0.402m/s. Equal-pair total linear momentum stayed zero in recorded samples. Some3D angular-momentum error remained and is reported, not hidden by a tolerance change.

A velocity-only settling metric was initially returned. The offline postprocessor subsequently required both low velocity/spin and overlap<=5mm sustained for0.1s for the contact-resolution metric. Do not confuse velocity settling with geometric resolution. The raw outputs and full trajectories remained in the local experiment directory at disconnection; the selected values recovered here came from tool output.

The240Hz improvement is phase-dependent and does not justify migration of the common60Hz project. Changing timestep to align a contact with a sample does not establish a worst-case envelope. Rotating contacts, unequal masses, compound hulls and arbitrary timing remain unqualified.

## Timing limits and recovery

Raw `Performance.TIME_PHYSICS_PROCESS` samples were captured during the nominal run. They were highly variable on this shared host (for example utility240Hz maximum44.034ms, while another profile's monitor mean was0.426ms). They are frame-monitor observations, not per-fixed-tick percentiles. Other agents' workloads were not isolated. They support neither a reliable rate-cost ratio nor Windows11/Ryzen5600X/TITANRTX throughput acceptance.

The executable adverse fixture and nominal-rate harness are recoverable from the session's source-writing records. If reconstructed after an executor reset, label the source accordingly and obtain fresh exact-source CI results. Re-run both real server identity gates; never accept built-in physics as a substitute for the qualified extensions.

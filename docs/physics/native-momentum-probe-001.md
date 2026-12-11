# Native momentum oracle diagnostic — isolated and unqualified

This experiment resolves a specific evidence risk in the 24ff4a9 CCD matrix: the Godot wrapper's public transform access can refer to cached engine state while velocity access is native. Large hull inertias amplify a small phase discrepancy. A standalone native probe reads both bodies from one completed Rapier pipeline step and retains the original final angular-momentum bound of 0.001 kg m²/s. It makes no solver correction and cannot promote the experimental collision patch or the selected Godot backend.

## Exact source and reproducibility

The workflow is limited to `experiment/physical-native-ccd-001`. It builds one Linux diagnostic from the exact Rapier3D 0.36.1 crate, SHA-256 `033e2edc815d61ab97bd74ed5d1cbea5ebe575218774a7cfedbd3551f0033317`, using Rust 1.94.0. The previously reviewed true-hit, positive-gap and explicit-CCD-activation patches are reused byte for byte. Selected addon archives and dependency locks are untouched.

The original wrapper commit is `7bd25b62de20078419f059e6a157df5ded350902`. Its Cargo.toml (Git blob `3c4c89b856d29434874eb2932306fd0e06335df3`) and Cargo.lock (`e8b6784a45aa6e2de36613532f8801b5c2340bc3`) form a metadata-only dependency seed. No placeholder wrapper implementation is compiled. The harness reproduces the resolved Rapier3D, Parry3D, glamx and serde_json feature sets, including the wrapper's scalar-math feature union. Every used registry package/version/source/checksum must be an exact subset of that seed lock, and its actual crate archive is hashed. Source patches, the Rust instrument, complete lock derivation, command logs and executable hash are retained. The executable itself is not published as an evaluator.

Run from a checkout with the pinned Rust toolchain:

```sh
python tools/physical/native_momentum_probe.py build --work /tmp/es-native-momentum-work --reports /tmp/es-native-momentum-reports
python tools/physical/native_momentum_probe.py probe --work /tmp/es-native-momentum-work --reports /tmp/es-native-momentum-reports
```

The first command requires an empty disposable work directory outside the checkout. A failed build fails the workflow. The probe's actual nonzero exit is retained as an adverse diagnostic; an artifact-upload success does not mean physical acceptance.

## Matched fixture and independent oracles

Eighteen scenarios reproduce the capsule, utility hull and cutter hull at 60, 120 and 240 Hz, with colliding and collision-disabled controls. Body geometry, declared mass and inertia, separation, initial velocity, warm-up, solver settings, material combination rules, empty collision hooks and dedicated two-thread pool follow the pinned wrapper fixture. The hulls travel laterally along +X; this does not relabel them as bow-on impacts. The native default minimum CCD interval remains 1/60/100 second at every rate.

Actual parameters are recorded: contact frequency 30 Hz, damping ratio 10, allowed error 5 mm, prediction distance 20 mm, maximum CCD substeps 8, solver/PGS/stabilization iteration counts 4/1/1, maximum corrective velocity 3 m/s and maximum linear velocity 400 m/s. The 20 mm prediction distance is the actual recorded configuration; earlier historical patch comments that say 2 mm are not configuration evidence.

After each completed pipeline step, the instrument records native position, orientation basis, COM, velocities, mass, principal inertia/frame and effective inertia. The physical oracle reconstructs world spin in f64 as R diag(I) Rᵀ ω and orbital momentum using pose × local COM. The second oracle uses native effective angular inertia and native COM. A third records f32 physical spin. The effective angular-inertia accessor returns I in this pinned implementation; its outdated square-root comment must not cause I to be squared.

Every scenario retains complete trajectories, final and peak errors, pair contacts, reported impulses, energy, actual CCD/gyro flags and all three momentum traces. Original final momentum and energy bounds remain intact. Peak values are additional observations rather than substituted acceptance limits.

## Gyroscopic configuration and additional controls

Rapier commit `3406750a38286a0d3c7d0f4be2f9d53153e81d90`, `src/dynamics/rigid_body.rs`, sets the dynamic builder's gyroscopic-force default to true and exposes a runtime getter. The pinned wrapper constructs dynamic bodies without overriding that flag. Nominal scenarios therefore retain the builder default and record the actual getter on every sample.

Two additional collision-disabled cutter rotor scenarios explicitly select gyro on and off at 60 Hz. Opposite nonprincipal initial spins keep initial total angular momentum zero, preserving the same absolute final bound. They are labelled controls and do not replace the eighteen matched cases. The pinned gyroscopic update preserves angular-momentum magnitude during its local correction; this does not algebraically guarantee exact completed-step world-vector conservation at a finite timestep. A remaining gyro-on drift must not be misreported as a disabled flag.

## Interpretation boundary

The original 24ff matrix remains failed. This probe can establish whether a residual also exists in synchronized native states and how the two inertia oracles agree. It cannot by itself attribute every difference to caching: feature sets, body preparation, trajectories and sample horizons must be compared first. It does not qualify arbitrary rotating, compound, unequal-mass or multi-body CCD, performance on the owner's hardware, Windows native instrumentation, or any selected-backend replacement. Results are pending the new hosted build.

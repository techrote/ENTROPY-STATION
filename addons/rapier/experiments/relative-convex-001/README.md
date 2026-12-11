# Relative convex CCD experiment 001

**Disposition: experimental / HOLD.** This is an isolated native source experiment.
It does not change the selected dependency lock, primary qualification workflow,
evaluator backend, foundation engine or sibling missions.

## Reproduce

The dedicated workflow runs only on branch
`experiment/physical-native-ccd-001` (or an explicit dispatch). Its matrix
compares Linux and Windows, each with a stock-source rebuild and a candidate.
Both compile against the actual staged Godot 4.7.2 API. The original release
archives remain the authority for stock qualification.

```sh
rustup toolchain install 1.94.0 --profile minimal
python tools/physical/native_ccd_experiment.py build --mode relative-convex --engine 4.7.2-stable --work /tmp/es-native-work --reports /tmp/es-native-reports
python tools/physical/native_ccd_experiment.py probe --work /tmp/es-native-work --reports /tmp/es-native-reports
```

Use fresh work directories per mode. Linux requires libclang for the custom API
binding generator; Windows uses hosted LLVM and the MSVC Rust target. Source
compilation uses two Cargo workers, development optimization level 1 and no debug
information. This first experiment is not a release optimization or portability
qualification. Its actual compilation wall time, compiler identity and binary
hashes are retained; no duration estimate is reported as a measurement.

## Exact sources and custom identity

The wrapper checkout is commit
`7bd25b62de20078419f059e6a157df5ded350902`. Each Rapier 0.36.1 crate
is downloaded independently and checked against its Cargo.lock SHA256:

| Package | Archive SHA256 |
| --- | --- |
| rapier2d | b73d84c8e78f4fbd46fb5c800bbdb15cad6ef2bd517de6a4d31fe60edd838f8d |
| rapier3d | 033e2edc815d61ab97bd74ed5d1cbea5ebe575218774a7cfedbd3551f0033317 |

Both original sweep files have SHA256
`c0b9d1b1defea1a0aa1ef839421f4d5de9932c8e849bc56e247115fe8e84d4f9`.
The same bytes are independently available in upstream Rapier commit
`3406750a38286a0d3c7d0f4be2f9d53153e81d90`. The download checksum
remains authoritative where crate metadata reports a dirty source worktree.

The builder adds explicit local source overrides for the two crates. It refuses
any unrelated transitive lock change. Source diffs, original archives, modified
sweep text, source metadata and both lockfiles are retained. The wrapper version
changes to a mode-specific prerelease identifier with the Godot API version
appended, and the runtime must report that exact version from BOTH actual Rapier
servers. A modified binary is never identified as the unchanged v0.36.1 release.

Original Rapier source is Apache-2.0; the wrapper is MIT. Their original licences
remain with the source archives and wrapper notice. Reports do not include
redistributable native binaries; the disposable job work directory contains them.
No public licence choice for ENTROPY STATION is made by this experiment.

## Bounded algorithm change

The stock tier excludes dynamic CCD-enabled bodies from sweeping against each
other. A filter-only change would still use unswept target candidate bounds and a
stationary target cast. The additional pass instead:

- Admits solid convex proxy pairs where both bodies are dynamic and CCD-enabled.
- Uses both bodies' force-predicted poses in the pre-solve substep splitter and
  solved end poses in the post-solve pass.
- Builds a true target Sweep about the target's local centre of mass.
- Rejects any pair whose source or target rotation changes over the step.
- Uses ephemeral endpoint-union AABBs, conservative for the admitted translation.
- Respects collision/solver groups and contact-filter hooks.
- Preserves the stock positive-fraction acceptance and lets the ordinary contact
  solver resolve impulses on subsequent integration; no invented collision
  impulse or external position repair is added.

The pass deliberately scans enabled colliders. Its complexity is
O(fast bullet colliders × enabled colliders). It never writes swept bounds into
the shared broad-phase tree, which would contaminate the next step's pair set.

## Numerical evidence and remaining limits

The runner invokes the same retained adverse fixture used against stock binaries:
3, 30, 60, 180 and 300 m/s per body, equal round bodies, actual contacts, full
trajectories, momentum/energy checks, near-miss controls and disabled-mask
crossings. The 3 m/s case retains ordinary slow contact coverage. Failed checks
remain failed and preserve process exit 1. Missing results, wrong backend versions
or timeouts cannot become a pass.

A successful bounded fixture would not qualify arbitrary physics. Rotating hulls,
compound targets, sensors, mixed mass, transverse and multi-body collision chains
remain unqualified. In particular, independent body clamps can make another
pair's predicted trajectory stale after a third-body impact. Strict rotation
equality also excludes tiny solver-generated angular changes. The current actor
and vessel envelopes still require their separate penetration and settling
measurements. Headless development builds do not establish gameplay performance.

## Separate Godot 4.8 editor blocker

Fresh stock editor imports in run 48690481221 fail on both Linux
(job 149664305108) and Windows (job 149664305292): godot-ffi 0.5.5 attempts the
Godot 4.7 API method GDScriptTextDocument::foldingRange, hash 3877611628, and gets
a null method binding under Godot 4.8. Earlier runtime numerical passes do not
qualify editor import. This failure is separate from opposing-body CCD.

The build helper accepts a separately selected 4.8 engine so a later experiment
can regenerate API bindings against that engine and record a new custom identity.
That could qualify only those newly built bytes; it cannot make the unchanged
stock release editor-compatible. The initial hosted workflow stays on 4.7.2.

Primary source links: [wrapper commit](https://github.com/appsinacup/godot-rapier-physics/commit/7bd25b62de20078419f059e6a157df5ded350902),
[matching upstream sweep](https://github.com/dimforge/rapier/blob/3406750a38286a0d3c7d0f4be2f9d53153e81d90/src/dynamics/ccd/sweeps.rs),
[4.8 failure run](https://github.com/techrote/ENTROPY-STATION/actions/runs/48690481221).

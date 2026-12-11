# Fresh matched CI comparison — delegated completion 002

Disposition: **Experimental / Draft / HOLD**. No owner hardware acceptance or merge.

## Quantitative comparison

These are newly completed hosted CI runs. Artifact bytes and embedded native/portable provenance were independently authenticated after completion. Counts below are read from the actual reports, not inferred from job conclusions.

| Source / mode | Platforms | Actual core | Original support148 | Full application collision3737 | Historical priorCCD original native momentum120 |
|---|---|---:|---:|---:|---|
| d2fa5265, stock + state-v1 + cooperative | Windows/Linux | 1633/1633 | 146/148 with candidate native; production native control130/148 | 471 failures | 114 positive pass;4 negative-control checks pass;2 deliberate failures |
| d2fa5265, capsule-BVH + state-joints-v1 + cooperative | Windows/Linux | 1633/1633 | 146/148 with candidate native; production native control130/148 | 1 failure | Same expected native120 classification |
| 88bfb7ea, stock + state-joints-v1 + cooperative | Windows/Linux | 1633/1633 | 146/148 | 471 failures | Same expected native120 classification |
| 88bfb7ea, stock + state-joints-v2 + cooperative | Windows/Linux | 1633/1633 | 148/148 | 473 failures | Same expected native120 classification |

Here “stock” in the mode column means the stock **collision algorithm** rebuilt with the named momentum correction and cooperative scheduling. The separate production-native control uses the original installed backend, without that candidate momentum correction; it has18 failures in the148 population. The first two rows each install the named candidate and reduce that population to2 failures. The608-check diagnostic support matrix includes both production and candidate native stages plus original and reciprocal application controls; its aggregate28 failures must not be read as28 candidate support failures.

All four modes retain zero incoming-velocity control failures. The capsule-v1 failure is cutter-broadside60 head-on28 angular momentum, measured0.00104397325777 against unchanged0.001. Stock-v2 introduces utility-broadside120/60 head-on12 angular failures, measured0.00170941010583 and0.00183207169175 on Linux. Director D028 rejects global stock-v2 selection.

For matched v2, the original148 pass combines with core1633, reciprocal6, actuator102 and soak21 for **1910 required checks passing on both platforms**. The original unpaired6 control retains3 failures on both. This is D020 scoped support acceptance; it does not erase broader collision adversity. The priorCCD native120 uses a different collision source path from stock application libraries and is explicitly labelled; frozen D021 uses an additional exact-built-source native120 gate.

## Authenticated artifact links

| Run | Mode / platform | Artifact |
|---|---|---|
| [48826654084](https://github.com/techrote/ENTROPY-STATION/actions/runs/48826654084) | state-v1 stock, Linux | [16546917870](https://github.com/techrote/ENTROPY-STATION/actions/runs/48826654084/artifacts/16546917870) |
| Same | state-v1 stock, Windows | [16548016180](https://github.com/techrote/ENTROPY-STATION/actions/runs/48826654084/artifacts/16548016180) |
| Same | state-joints-v1 capsule, Linux | [16546692434](https://github.com/techrote/ENTROPY-STATION/actions/runs/48826654084/artifacts/16546692434) |
| Same | state-joints-v1 capsule, Windows | [16550200877](https://github.com/techrote/ENTROPY-STATION/actions/runs/48826654084/artifacts/16550200877) |
| [48828782392](https://github.com/techrote/ENTROPY-STATION/actions/runs/48828782392) | state-joints-v1 stock, Linux | [16545949436](https://github.com/techrote/ENTROPY-STATION/actions/runs/48828782392/artifacts/16545949436) |
| Same | state-joints-v1 stock, Windows | [16549842864](https://github.com/techrote/ENTROPY-STATION/actions/runs/48828782392/artifacts/16549842864) |
| Same | state-joints-v2 stock, Linux | [16546289395](https://github.com/techrote/ENTROPY-STATION/actions/runs/48828782392/artifacts/16546289395) |
| Same | state-joints-v2 stock, Windows | [16549926743](https://github.com/techrote/ENTROPY-STATION/actions/runs/48828782392/artifacts/16549926743) |

The four Windows outer archives, all four native roles per archive, build receipts and source witnesses, and every portable manifest entry (447–482 files per package) were freshly verified. Each Windows CI package launched its extracted ordinary and reciprocal executable successfully with7/7 export checks. This is authenticated CI launch evidence, not a fresh local Windows launch. Exact outer/archive/executable/native hashes, source commit/tree, engine, launchers and counts are retained in [Windows authentication](evidence/delegated-completion-002-windows-ci/authentication.json). Scientific reports are preserved there as lossless gzip files; full original logs and binaries remain in the linked Actions artifacts.

[Linux quantitative receipt](evidence/delegated-completion-002-ci/matched-linux-qualification.json), [stock regression comparison](evidence/delegated-completion-002-ci/stock-collision-comparison.json), and [GitHub artifact metadata](evidence/delegated-completion-002-ci/github-artifact-metadata.json) retain the matching identities and adverse evidence.

## Current independent candidate

D021 frozen physical source is `bf0f6e15d832aac19f76c39a9f5760a8ac40b807` (tree `269b06bde8b623a9848f52c66d568b9f3d973a42`). Workflow-only successor `783194e1d51a4d90044822ea941452f90aaadaa8` enforces source equivalence before compiling historical capsule-BVH + state-joints-v2 + cooperative join under Godot4.7.2. [Run48835327565](https://github.com/techrote/ENTROPY-STATION/actions/runs/48835327565) remains the source of new candidate qualification. New collision flags are disabled. Original advanced198/990 is a distinct gate, not represented by application3737.

For source integration, use the complete outer artifact's `native/` directory and lowercase `native-candidate.json`, retaining its relative library/receipt paths. Portable uppercase metadata is provenance only. Select the matching engine; see the [early evaluator guide](delegated-completion-002-early-evaluators.md). Early accepted scheduling and isolated4.8 evaluators remain independently selectable while physical candidates are on HOLD.

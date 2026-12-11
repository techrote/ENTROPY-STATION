# ENTROPY STATION — whole-campaign visual observations

**Analysis:** VERIFIED_COMPLETE_OBSERVATION

**Hardware performance acceptance:** NOT CLAIMED.

**Evidence kind:** recorded_benchmark_trace.

**Renderer:** software_rendered — llvmpipe (LLVM 20.1.2, 256 bits).

Verified 240 raw frames in 4 SHA256-bound chunks. Earlier scenes remain included after live-ring overwrite.

**Acquisition status:** COMPLETED_OBSERVATION. The acquisition status and performance target are separate findings.

**Actual image size:** [1920, 1080]; **requested dwell:** 60.0 seconds; **capture wall duration:** 62.507 seconds.

## Source identity

- Commit: UNRECORDED_SOURCE_CHECKOUT; tree: UNRECORDED; runner SHA256: 0cb823717f46ea92ecabffd9d71d12aa8e52d36536e7c69b778fcd5fc55c0cab.
- External qualification: aa56e6450e2a9b214f7ed24c513d8cd09b61259d; binding: MATCHED_WRAPPER_OUTPUT_DIRECTORY; status: IN_PROGRESS.

## Sustained motion by environment and quality

| Environment | Quality | Frames | Wall p50 / p95 / p99 ms | GPU p50 / p95 / p99 ms | CPU p50 / p95 / p99 ms | >16.667 ms | >100 ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: |
| es:ossuary_conduit | balanced | 81 | 246.047 / 267.014 / 323.752 | 234.809 / 264.481 / 290.967 | 0.415 / 0.540 / 26.322 | 81 | 81 |
| es:ossuary_conduit | full | 66 | 303.390 / 310.408 / 313.284 | 291.970 / 299.415 / 12568.761 | 0.536 / 0.693 / 2959.960 | 65 | 65 |
| es:ossuary_conduit | performance | 85 | 236.569 / 245.005 / 258.101 | 225.466 / 233.833 / 239.381 | 0.346 / 0.377 / 23.301 | 85 | 85 |

## Whole-campaign phase populations

| Phase | Frames | Wall p50 ms | p95 ms | p99 ms | Max ms | GPU samples | Missing GPU |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| capture_export | 6 | 248.312 | 303.560 | 303.560 | 303.560 | 6 | 0 |
| sustained_motion | 232 | 245.452 | 307.644 | 312.358 | 323.752 | 232 | 0 |
| transition_complete | 2 | 253.119 | 307.586 | 307.586 | 307.586 | 2 | 0 |

## Scenario coverage

| Index | Environment | Quality | Recorded frames | Sustained samples |
| ---: | --- | --- | ---: | ---: |
| 0 | es:ossuary_conduit | full | 68 | 66 |
| 1 | es:ossuary_conduit | balanced | 84 | 81 |
| 2 | es:ossuary_conduit | performance | 88 | 85 |

## Interpretation

- Every distribution is recomputed from verified raw samples across all indexed chunks.
- Hash checks bind raw bytes to the supplied index; they are not a signature authenticating the acquisition.
- Chunk quantiles and the cumulative retained-tail summary are never averaged or used as raw data.
- Exact percentiles use nearest rank: sorted[ceil(p * n) - 1].
- Wall intervals include scheduling and pacing; they are not GPU time.
- Viewport GPU and render-CPU timestamps can lag the wall interval and cannot be causally aligned per row.
- Null GPU/CPU values remain unavailable; no zero-cost timestamps are invented.
- Compare sustained_motion separately from transition and capture_export administrative work.
- First/last capture boundaries are retained as recorded; no fast frames, outliers or hitches are silently removed.
- Completed acquisition and verified archives do not imply a passed hardware performance target.
- A reported hardware adapter remains an observation, not independent owner hardware qualification.

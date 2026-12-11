# ENTROPY STATION — whole-campaign visual observations

**Analysis:** VERIFIED_COMPLETE_OBSERVATION

**Hardware performance acceptance:** NOT CLAIMED.

**Evidence kind:** recorded_benchmark_trace.

**Renderer:** software_rendered — llvmpipe (LLVM 20.1.2, 256 bits).

Verified 202 raw frames in 6 SHA256-bound chunks. Earlier scenes remain included after live-ring overwrite.

**Acquisition status:** COMPLETED_OBSERVATION. The acquisition status and performance target are separate findings.

**Actual image size:** [1920, 1080]; **requested dwell:** 30.0 seconds; **capture wall duration:** 76.137 seconds.

## Source identity

- Commit: UNRECORDED_SOURCE_CHECKOUT; tree: UNRECORDED; runner SHA256: 0cb823717f46ea92ecabffd9d71d12aa8e52d36536e7c69b778fcd5fc55c0cab.
- External qualification: 6b306695b6d14f1b36398491d625c2edb09b3386; binding: MATCHED_WRAPPER_OUTPUT_DIRECTORY; status: PASS.

## Sustained motion by environment and quality

| Environment | Quality | Frames | Wall p50 / p95 / p99 ms | GPU p50 / p95 / p99 ms | CPU p50 / p95 / p99 ms | >16.667 ms | >100 ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: |
| es:biomechanical_vault | balanced | 17 | 367.499 / 387.772 / 387.772 | 352.032 / 371.419 / 371.419 | 0.445 / 0.481 / 0.481 | 17 | 17 |
| es:orbital_approach | balanced | 17 | 354.151 / 365.672 / 365.672 | 338.436 / 349.175 / 349.175 | 0.471 / 0.522 / 0.522 | 17 | 17 |
| es:ossuary_conduit | balanced | 17 | 362.645 / 385.582 / 385.582 | 349.371 / 362.761 / 362.761 | 0.459 / 0.524 / 0.524 | 16 | 16 |
| es:pressure_habitat | balanced | 16 | 373.735 / 391.509 / 391.509 | 357.536 / 368.839 / 368.839 | 0.463 / 0.751 / 0.751 | 16 | 16 |
| es:salvage_hangar | balanced | 17 | 361.333 / 373.138 / 373.138 | 347.032 / 358.290 / 358.290 | 0.459 / 0.592 / 0.592 | 17 | 17 |

## Whole-campaign phase populations

| Phase | Frames | Wall p50 ms | p95 ms | p99 ms | Max ms | GPU samples | Missing GPU |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| capture_export | 10 | 368.309 | 383.728 | 383.728 | 383.728 | 10 | 0 |
| sustained_motion | 84 | 364.770 | 385.355 | 391.509 | 391.509 | 84 | 0 |
| transition | 104 | 385.743 | 409.457 | 421.664 | 444.109 | 104 | 0 |
| transition_complete | 4 | 361.425 | 367.453 | 367.453 | 367.453 | 4 | 0 |

## Scenario coverage

| Index | Environment | Quality | Recorded frames | Sustained samples |
| ---: | --- | --- | ---: | ---: |
| 0 | es:ossuary_conduit | balanced | 19 | 17 |
| 1 | es:salvage_hangar | balanced | 48 | 17 |
| 2 | es:pressure_habitat | balanced | 46 | 16 |
| 3 | es:biomechanical_vault | balanced | 45 | 17 |
| 4 | es:orbital_approach | balanced | 44 | 17 |

## Interpretation

- Every distribution is recomputed from verified raw samples across all indexed chunks.
- Hash checks bind raw bytes to the supplied index; they are not a signature authenticating the acquisition.
- Chunk quantiles and the cumulative retained-tail summary are never averaged or used as raw data.
- Exact percentiles use nearest rank: sorted[ceil(p * n) - 1].
- Wall intervals include scheduling and pacing; they are not GPU time.
- Viewport GPU and render-CPU timestamps can lag the wall interval and cannot be causally aligned per row.
- Null GPU/CPU values remain unavailable; no zero-cost timestamps are invented.
- Compare sustained_motion separately from initial_warmup, capture_boundary, transition, transition_boundary and capture_export work.
- First/last capture boundaries are retained as recorded; no fast frames, outliers or hitches are silently removed.
- Completed acquisition and verified archives do not imply a passed hardware performance target.
- A reported hardware adapter remains an observation, not independent owner hardware qualification.

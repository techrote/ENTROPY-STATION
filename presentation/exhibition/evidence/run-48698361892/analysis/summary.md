# ENTROPY STATION — whole-campaign visual observations

**Analysis:** VERIFIED_COMPLETE_OBSERVATION

**Hardware performance acceptance:** NOT CLAIMED.

**Evidence kind:** recorded_benchmark_trace.

**Renderer:** software_rendered — llvmpipe (LLVM 20.1.2, 256 bits).

Verified 224 raw frames in 6 SHA256-bound chunks. Earlier scenes remain included after live-ring overwrite.

**Acquisition status:** COMPLETED_OBSERVATION. The acquisition status and performance target are separate findings.

**Actual image size:** [1920, 1080]; **requested dwell:** 30.0 seconds; **capture wall duration:** 82.835 seconds.

## Source identity

- Commit: UNRECORDED_SOURCE_CHECKOUT; tree: UNRECORDED; runner SHA256: a909fb68bee1ab668130f18e7e13aa62183d8d68a187437c3598f7d9c692122e.
- External qualification: e9446321a8652a2d02def322f68a7d8178741ea8; binding: MATCHED_WRAPPER_OUTPUT_DIRECTORY; status: PASS.

## Sustained motion by environment and quality

| Environment | Quality | Frames | Wall p50 / p95 / p99 ms | GPU p50 / p95 / p99 ms | CPU p50 / p95 / p99 ms | >16.667 ms | >100 ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: |
| es:biomechanical_vault | balanced | 18 | 340.839 / 361.207 / 361.207 | 325.801 / 331.036 / 331.036 | 0.409 / 0.491 / 0.491 | 18 | 18 |
| es:orbital_approach | balanced | 17 | 353.833 / 368.910 / 368.910 | 338.317 / 354.566 / 354.566 | 0.441 / 0.504 / 0.504 | 17 | 17 |
| es:ossuary_conduit | balanced | 17 | 360.380 / 372.198 / 372.198 | 345.622 / 358.240 / 358.240 | 0.413 / 0.455 / 0.455 | 17 | 17 |
| es:pressure_habitat | balanced | 18 | 334.423 / 364.585 / 364.585 | 320.763 / 350.478 / 350.478 | 0.422 / 0.451 / 0.451 | 18 | 18 |
| es:salvage_hangar | balanced | 17 | 359.423 / 376.959 / 376.959 | 345.586 / 363.087 / 363.087 | 0.430 / 0.457 / 0.457 | 17 | 17 |

## Whole-campaign phase populations

| Phase | Frames | Wall p50 ms | p95 ms | p99 ms | Max ms | GPU samples | Missing GPU |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| capture_boundary | 6 | 357.447 | 1101.706 | 1101.706 | 1101.706 | 6 | 0 |
| capture_export | 10 | 356.720 | 369.468 | 369.468 | 369.468 | 10 | 0 |
| initial_warmup | 9 | 359.702 | 2047.193 | 2047.193 | 2047.193 | 7 | 2 |
| sustained_motion | 87 | 355.341 | 367.444 | 376.959 | 376.959 | 87 | 0 |
| transition | 96 | 364.720 | 401.560 | 421.239 | 421.239 | 96 | 0 |
| transition_boundary | 16 | 347.517 | 369.545 | 369.545 | 369.545 | 16 | 0 |

## Scenario coverage

| Index | Environment | Quality | Recorded frames | Sustained samples |
| ---: | --- | --- | ---: | ---: |
| 0 | es:ossuary_conduit | balanced | 34 | 17 |
| 1 | es:salvage_hangar | balanced | 47 | 17 |
| 2 | es:pressure_habitat | balanced | 48 | 18 |
| 3 | es:biomechanical_vault | balanced | 48 | 18 |
| 4 | es:orbital_approach | balanced | 47 | 17 |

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

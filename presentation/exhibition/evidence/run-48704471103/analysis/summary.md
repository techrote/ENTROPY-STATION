# ENTROPY STATION — whole-campaign visual observations

**Analysis:** VERIFIED_COMPLETE_OBSERVATION

**Hardware performance acceptance:** NOT CLAIMED.

**Evidence kind:** recorded_benchmark_trace.

**Renderer:** software_rendered — llvmpipe (LLVM 20.1.2, 256 bits).

Verified 294 raw frames in 6 SHA256-bound chunks. Earlier scenes remain included after live-ring overwrite.

**Acquisition status:** COMPLETED_OBSERVATION. The acquisition status and performance target are separate findings.

**Actual image size:** [1920, 1080]; **requested dwell:** 30.0 seconds; **capture wall duration:** 62.437 seconds.

## Source identity

- Commit: UNRECORDED_SOURCE_CHECKOUT; tree: UNRECORDED; runner SHA256: aaa2c7e5a746b4aa7f5fd11feee96e6042fa3b7500879d77987e08ce490f2d51.
- External qualification: 5bfd274c4b246b636493f83805b0adccfd10a3c1; binding: MATCHED_WRAPPER_OUTPUT_DIRECTORY; status: PASS.

## Sustained motion by environment and quality

| Environment | Quality | Frames | Wall p50 / p95 / p99 ms | GPU p50 / p95 / p99 ms | CPU p50 / p95 / p99 ms | >16.667 ms | >100 ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: |
| es:biomechanical_vault | balanced | 31 | 196.641 / 215.944 / 240.457 | 185.099 / 196.442 / 229.006 | 0.407 / 0.434 / 0.451 | 31 | 31 |
| es:orbital_approach | balanced | 31 | 196.562 / 223.873 / 241.110 | 184.383 / 197.870 / 229.646 | 0.564 / 0.604 / 0.616 | 31 | 31 |
| es:ossuary_conduit | balanced | 30 | 204.916 / 211.517 / 219.598 | 193.894 / 200.512 / 207.504 | 0.410 / 0.450 / 0.468 | 30 | 30 |
| es:pressure_habitat | balanced | 31 | 194.611 / 208.754 / 214.650 | 184.391 / 195.669 / 197.924 | 0.424 / 0.632 / 0.780 | 31 | 31 |
| es:salvage_hangar | balanced | 29 | 205.033 / 222.664 / 226.424 | 194.056 / 200.947 / 215.572 | 0.416 / 0.455 / 0.505 | 29 | 29 |

## Whole-campaign phase populations

| Phase | Frames | Wall p50 ms | p95 ms | p99 ms | Max ms | GPU samples | Missing GPU |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| capture_boundary | 6 | 201.140 | 767.935 | 767.935 | 767.935 | 6 | 0 |
| capture_export | 10 | 200.126 | 275.282 | 275.282 | 275.282 | 10 | 0 |
| initial_warmup | 10 | 206.953 | 1211.816 | 1211.816 | 1211.816 | 8 | 2 |
| sustained_motion | 152 | 199.301 | 219.689 | 240.457 | 241.110 | 152 | 0 |
| transition | 100 | 209.135 | 237.624 | 256.180 | 565.611 | 100 | 0 |
| transition_boundary | 16 | 196.809 | 230.536 | 230.536 | 230.536 | 16 | 0 |

## Scenario coverage

| Index | Environment | Quality | Recorded frames | Sustained samples |
| ---: | --- | --- | ---: | ---: |
| 0 | es:ossuary_conduit | balanced | 48 | 30 |
| 1 | es:salvage_hangar | balanced | 59 | 29 |
| 2 | es:pressure_habitat | balanced | 62 | 31 |
| 3 | es:biomechanical_vault | balanced | 61 | 31 |
| 4 | es:orbital_approach | balanced | 64 | 31 |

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

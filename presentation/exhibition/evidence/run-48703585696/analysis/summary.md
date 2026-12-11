# ENTROPY STATION — whole-campaign visual observations

**Analysis:** VERIFIED_COMPLETE_OBSERVATION

**Hardware performance acceptance:** NOT CLAIMED.

**Evidence kind:** recorded_benchmark_trace.

**Renderer:** software_rendered — llvmpipe (LLVM 20.1.2, 256 bits).

Verified 305 raw frames in 6 SHA256-bound chunks. Earlier scenes remain included after live-ring overwrite.

**Acquisition status:** COMPLETED_OBSERVATION. The acquisition status and performance target are separate findings.

**Actual image size:** [1920, 1080]; **requested dwell:** 30.0 seconds; **capture wall duration:** 61.606 seconds.

## Source identity

- Commit: UNRECORDED_SOURCE_CHECKOUT; tree: UNRECORDED; runner SHA256: aaa2c7e5a746b4aa7f5fd11feee96e6042fa3b7500879d77987e08ce490f2d51.
- External qualification: aa15904a5bdd289fe3759abf346317d155c0d12f; binding: MATCHED_WRAPPER_OUTPUT_DIRECTORY; status: PASS.

## Sustained motion by environment and quality

| Environment | Quality | Frames | Wall p50 / p95 / p99 ms | GPU p50 / p95 / p99 ms | CPU p50 / p95 / p99 ms | >16.667 ms | >100 ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: |
| es:biomechanical_vault | balanced | 31 | 193.631 / 239.936 / 244.734 | 182.636 / 225.807 / 232.702 | 0.384 / 0.574 / 0.607 | 31 | 31 |
| es:orbital_approach | balanced | 31 | 195.704 / 211.100 / 237.601 | 184.467 / 200.172 / 208.884 | 0.545 / 0.585 / 0.593 | 31 | 31 |
| es:ossuary_conduit | balanced | 32 | 191.084 / 204.741 / 207.255 | 181.131 / 193.778 / 194.281 | 0.377 / 0.399 / 0.408 | 32 | 32 |
| es:pressure_habitat | balanced | 33 | 186.900 / 205.659 / 207.113 | 176.768 / 195.391 / 197.114 | 0.384 / 0.405 / 0.413 | 33 | 33 |
| es:salvage_hangar | balanced | 32 | 189.890 / 204.787 / 206.686 | 180.443 / 190.149 / 197.550 | 0.382 / 0.419 / 0.420 | 32 | 32 |

## Whole-campaign phase populations

| Phase | Frames | Wall p50 ms | p95 ms | p99 ms | Max ms | GPU samples | Missing GPU |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| capture_boundary | 6 | 184.737 | 746.524 | 746.524 | 746.524 | 6 | 0 |
| capture_export | 10 | 195.362 | 206.996 | 206.996 | 206.996 | 10 | 0 |
| initial_warmup | 11 | 190.757 | 1078.807 | 1078.807 | 1078.807 | 9 | 2 |
| sustained_motion | 159 | 192.328 | 210.996 | 239.936 | 244.734 | 159 | 0 |
| transition | 103 | 201.112 | 222.213 | 225.383 | 561.442 | 103 | 0 |
| transition_boundary | 16 | 185.168 | 213.290 | 213.290 | 213.290 | 16 | 0 |

## Scenario coverage

| Index | Environment | Quality | Recorded frames | Sustained samples |
| ---: | --- | --- | ---: | ---: |
| 0 | es:ossuary_conduit | balanced | 51 | 32 |
| 1 | es:salvage_hangar | balanced | 63 | 32 |
| 2 | es:pressure_habitat | balanced | 65 | 33 |
| 3 | es:biomechanical_vault | balanced | 62 | 31 |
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

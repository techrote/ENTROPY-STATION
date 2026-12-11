# ENTROPY STATION — whole-campaign visual observations

**Analysis:** VERIFIED_COMPLETE_OBSERVATION

**Hardware performance acceptance:** NOT CLAIMED.

**Evidence kind:** recorded_benchmark_trace.

**Renderer:** software_rendered — llvmpipe (LLVM 20.1.2, 256 bits).

Verified 2,867 raw frames in 16 SHA256-bound chunks. Earlier scenes remain included after live-ring overwrite.

**Acquisition status:** COMPLETED_OBSERVATION. The acquisition status and performance target are separate findings.

**Actual image size:** [1920, 1080]; **requested dwell:** 900.0 seconds; **capture wall duration:** 1113.273 seconds.

## Source identity

- Commit: UNRECORDED_SOURCE_CHECKOUT; tree: UNRECORDED; runner SHA256: aaa2c7e5a746b4aa7f5fd11feee96e6042fa3b7500879d77987e08ce490f2d51.
- External qualification: 5bfd274c4b246b636493f83805b0adccfd10a3c1; binding: MATCHED_WRAPPER_OUTPUT_DIRECTORY; status: PASS.

## Sustained motion by environment and quality

| Environment | Quality | Frames | Wall p50 / p95 / p99 ms | GPU p50 / p95 / p99 ms | CPU p50 / p95 / p99 ms | >16.667 ms | >100 ms |
| --- | --- | ---: | --- | --- | --- | ---: | ---: |
| es:biomechanical_vault | balanced | 172 | 342.414 / 367.928 / 369.926 | 326.967 / 334.070 / 336.288 | 0.434 / 0.480 / 0.542 | 172 | 172 |
| es:biomechanical_vault | full | 135 | 443.956 / 464.002 / 468.631 | 428.333 / 449.338 / 453.675 | 0.578 / 0.632 / 0.658 | 135 | 135 |
| es:biomechanical_vault | performance | 180 | 329.960 / 349.817 / 354.053 | 315.779 / 334.191 / 339.453 | 0.363 / 0.403 / 0.455 | 180 | 180 |
| es:orbital_approach | balanced | 171 | 345.720 / 369.518 / 376.632 | 329.877 / 353.271 / 360.780 | 0.613 / 0.663 / 0.681 | 171 | 171 |
| es:orbital_approach | full | 142 | 420.390 / 440.039 / 450.354 | 403.186 / 421.771 / 424.161 | 0.828 / 0.915 / 1.231 | 142 | 142 |
| es:orbital_approach | performance | 179 | 332.961 / 352.705 / 364.119 | 317.098 / 334.617 / 342.998 | 0.493 / 0.555 / 0.595 | 179 | 179 |
| es:ossuary_conduit | balanced | 164 | 364.897 / 384.595 / 391.502 | 350.265 / 368.824 / 391.906 | 0.448 / 0.492 / 0.572 | 164 | 164 |
| es:ossuary_conduit | full | 136 | 442.252 / 456.700 / 460.711 | 426.132 / 441.245 / 444.776 | 0.578 / 0.637 / 0.693 | 136 | 136 |
| es:ossuary_conduit | performance | 171 | 346.843 / 367.538 / 377.009 | 332.895 / 353.345 / 362.745 | 0.353 / 0.386 / 0.414 | 171 | 171 |
| es:pressure_habitat | balanced | 175 | 338.792 / 364.626 / 368.379 | 323.841 / 340.765 / 344.969 | 0.445 / 0.489 / 0.571 | 175 | 175 |
| es:pressure_habitat | full | 148 | 405.173 / 422.981 / 436.886 | 390.552 / 406.920 / 422.951 | 0.549 / 0.635 / 0.684 | 148 | 148 |
| es:pressure_habitat | performance | 183 | 325.161 / 340.792 / 345.484 | 310.946 / 325.732 / 328.341 | 0.361 / 0.390 / 0.407 | 183 | 183 |
| es:salvage_hangar | balanced | 164 | 365.798 / 382.450 / 398.455 | 350.861 / 364.912 / 383.720 | 0.452 / 0.486 / 0.514 | 164 | 164 |
| es:salvage_hangar | full | 134 | 448.770 / 467.591 / 472.678 | 432.914 / 452.487 / 458.506 | 0.575 / 0.628 / 0.662 | 134 | 134 |
| es:salvage_hangar | performance | 171 | 348.561 / 367.455 / 372.325 | 334.091 / 353.236 / 357.631 | 0.364 / 0.405 / 0.428 | 171 | 171 |

## Whole-campaign phase populations

| Phase | Frames | Wall p50 ms | p95 ms | p99 ms | Max ms | GPU samples | Missing GPU |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| capture_boundary | 6 | 431.414 | 1179.107 | 1179.107 | 1179.107 | 6 | 0 |
| capture_export | 30 | 369.127 | 448.840 | 455.442 | 455.442 | 30 | 0 |
| initial_warmup | 9 | 436.574 | 27206.890 | 27206.890 | 27206.890 | 7 | 2 |
| sustained_motion | 2425 | 359.528 | 450.920 | 462.111 | 489.322 | 2425 | 0 |
| transition | 341 | 374.744 | 474.450 | 942.041 | 5318.802 | 341 | 0 |
| transition_boundary | 56 | 355.297 | 454.136 | 466.801 | 466.801 | 56 | 0 |

## Scenario coverage

| Index | Environment | Quality | Recorded frames | Sustained samples |
| ---: | --- | --- | ---: | ---: |
| 0 | es:ossuary_conduit | full | 153 | 136 |
| 1 | es:salvage_hangar | full | 164 | 134 |
| 2 | es:pressure_habitat | full | 178 | 148 |
| 3 | es:biomechanical_vault | full | 165 | 135 |
| 4 | es:orbital_approach | full | 172 | 142 |
| 5 | es:ossuary_conduit | balanced | 194 | 164 |
| 6 | es:salvage_hangar | balanced | 196 | 164 |
| 7 | es:pressure_habitat | balanced | 207 | 175 |
| 8 | es:biomechanical_vault | balanced | 203 | 172 |
| 9 | es:orbital_approach | balanced | 201 | 171 |
| 10 | es:ossuary_conduit | performance | 201 | 171 |
| 11 | es:salvage_hangar | performance | 201 | 171 |
| 12 | es:pressure_habitat | performance | 213 | 183 |
| 13 | es:biomechanical_vault | performance | 210 | 180 |
| 14 | es:orbital_approach | performance | 209 | 179 |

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

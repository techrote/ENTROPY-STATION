# Independent sustained review — PASS

The spatial specialist independently reviewed the completed campaign at **5bfd274c4b246b636493f83805b0adccfd10a3c1**, tree **b5435d71d769793507e77a0de493beb6ae2f362e**. No missing history, source mismatch, failed lifecycle assertion or engine error was found.

This was 1920×1080 Forward+/Vulkan through llvmpipe on an AMD EPYC 7763 runner with four exposed CPU threads. It establishes software-rendered integrity, coverage and observed lifecycle. It does not qualify Windows/TITAN RTX throughput.

- [Completed run 48705197798](https://github.com/techrote/ENTROPY-STATION/actions/runs/48705197798)
- Immutable evidence commit: `e0eb6d13719354fa0fc5bc1cb4a50d479e53c45a`.
- [Qualification receipt](https://github.com/techrote/ENTROPY-STATION/blob/e0eb6d13719354fa0fc5bc1cb4a50d479e53c45a/presentation/telemetry/evidence/sustained-48705197798/qualification.json).
- [Complete benchmark index](https://github.com/techrote/ENTROPY-STATION/blob/e0eb6d13719354fa0fc5bc1cb4a50d479e53c45a/presentation/telemetry/evidence/sustained-48705197798/benchmark/benchmark_index.json).
- [Whole-history analysis](https://github.com/techrote/ENTROPY-STATION/blob/e0eb6d13719354fa0fc5bc1cb4a50d479e53c45a/presentation/telemetry/evidence/sustained-48705197798/analysis/analysis.json).

## Complete-history and source checks

Every raw file was independently fetched and checked.

| Check | Result |
| --- | ---: |
| JSON chunks / CSV counterparts | 16 / 16 |
| Raw-file SHA256 comparisons | 32 matched |
| Recorded frames |2,867 |
| Continuous serial range |0–2,866 |
| Missing or duplicate frames |0 |
| Populated immutable contexts |75 |
| Maximum timestamp/wall-interval reconciliation error |0 ms |
| Independently recomputed distribution comparisons | 228 matched |
| Sustained-motion frames |2,425 |
| Captured wall duration |1,113.273404 s |
| Sum of actual scenario dwell |902.447277 s |
| Unique environment/profile pairs |15 |

The independent distributions came from raw samples, including populations spanning chunk boundaries. They matched the production analyzer's counts, nearest-rank p50/p95/p99/max, means, sums, budget misses and hitch counts.

The clean source inventory was identical before and after execution across 716 tracked files:

```text
fc0a4f455d9b007bc9595a83d7b9e2fa336a3f06981cacd6f2358cb6d3fb7ea5
```

The exact frozen runner and all five manifests were independently fetched from selected Git source. Their hashes matched the raw runtime contexts. Runner SHA256:

```text
aaa2c7e5a746b4aa7f5fd11feee96e6042fa3b7500879d77987e08ce490f2d51
```

Source binding remains **MATCHED_WRAPPER_OUTPUT_DIRECTORY**. The checkout has no embedded BUILD_IDENTITY.json. Its source is established by the wrapper's clean inventory and commit/tree receipt, supplemented by independent runner/manifest checks. Both preserved execution logs were fetched, their recorded SHA256 s verified and their script/shader/engine error count independently found to be zero. Both commands exited zero.

## Timing and adverse observations

All phases remain represented:

| Phase | Frames | Wall-interval sum | Wall p95 | Wall maximum |
| --- | ---: | ---: | ---: | ---: |
| Initial warmup |9 |32.804 s |27,206.890 ms |27,206.890 ms |
| Initial capture boundary |6 |3.385 s |1,179.107 ms |1,179.107 ms |
| Sustained motion |2,425 |902.408 s |450.920 ms |489.322 ms |
| Transitions |341 |141.926 s |474.450 ms |5,318.802 ms |
| Transition boundaries |56 |21.075 s |454.136 ms |466.801 ms |
| Capture exports |30 |11.346 s |448.840 ms |455.442 ms |

Initial warmup observed eight drawn frames and took 33.257125 seconds, exceeding the five-second minimum. The first boundary observed four drawn frames; subsequent boundaries observed three. All 15 boundary indices were correctly ordered.

Initial work remains in initial_warmup: 27.207 seconds maximum wall interval, 24.066 seconds maximum reported viewport GPU interval and 3.052 seconds maximum render-CPU-plus-setup interval. The first two GPU/CPU samples remain null. Every sustained-motion GPU/CPU sample was available. Initial compilation was not selected as the principal optimization target.

| Sustained metric | p50 | p95 | p99 | Maximum |
| --- | ---: | ---: | ---: | ---: |
| Wall interval |359.528 ms |450.920 ms |462.111 ms |489.322 ms |
| Viewport GPU interval |339.295 ms |434.436 ms |447.558 ms |473.638 ms |
| Render CPU plus shared setup |0.460 ms |0.783 ms |0.880 ms |1.254 ms |

The complete per-environment/profile populations are in the linked analyzer and SUSTAINED-RESULTS.json. All 2,425 sustained intervals exceeded the 60/120 Hz budgets and 100 ms threshold on this software host. These observations do not translate into owner-hardware acceptance or justify removing features. The 5.319-second transition remains adverse. Retained preparation receipts report approximately 5.84–7.90 seconds from preparation to publication; neither value isolates one causal bottleneck.

## Streaming, actor and tug lifecycle

All 32 sparse streamer records passed independent inspection: 30 scenario before/after records and two shutdown records. Each showed an idle controller, no active ticket/queued replacement, and zero in-flight requests, submitted textures, prepared textures and prepared-byte estimates. Maximum observed request high-water was four, matching the configured limit; the first scenario's before/after high-water was zero. Shutdown had no pending transition and completed its drain.

All 15 compositor receipts retained five visible layers, Lit presentation and zero per-layer full-resolution SubViewports. The primary actor remained a presentation-only live model with two buffered snapshots, no extrapolation and zero rejected updates. Its completed fixture tick increased from 150 at the first scenario's end to 2,836 at the last; accepted presentations increased from 152 to 2,852. These fixture ticks are not a physical wall-clock simulation.

| Profile | Exhaust profile | Particles | Total local lights | Generation | Tick before → after |
| --- | --- | ---: | ---: | ---: | ---: |
| Full |high |192 |3 |1 |64→1,200 |
| Balanced |balanced |124 |3 |2 |65→1,433 |
| Performance |low |66 |3 |3 |65→1,497 |

Each exterior dwell kept its generation while advancing fixture tick, accepted pose count and accepted nozzle updates. The resource shape remained 44 mesh instances, 37 unique mesh resources, eight explicit materials, two pose buffers, two persistent exhaust regions and zero retained transient-pool slots. The three lights are two nozzle lights and one work lamp.

All 12 interior receipts show a retired tug: empty model/pose, zero cached nozzle poses and zero exhaust regions/particle/light capacity. The two departures increment retirement count to one and two. The last scenario ends in the exterior and correctly retains the active craft before stage destruction.

| Engine estimate | Minimum | Maximum |
| --- | ---: | ---: |
| Texture memory |347,713,792 bytes |385,622,528 bytes |
| Buffer memory |31,962,192 bytes |32,238,004 bytes |
| Video memory |425,490,112 bytes |463,675,040 bytes |

Texture estimates were identical before/after every dwell. Buffer estimates grew 3,672 bytes during the first dwell and were unchanged during the other 14. Repeated turnover did not show accumulating sampled controller resources or engine estimates. This is not proof of driver-level memory reclamation or absence of every leak.

## Visual inspection and limits

The reviewer viewed the actual [initial interior PNG](https://github.com/techrote/ENTROPY-STATION/blob/e0eb6d13719354fa0fc5bc1cb4a50d479e53c45a/presentation/telemetry/evidence/sustained-48705197798/benchmark/start_view.png) and [final exterior PNG](https://github.com/techrote/ENTROPY-STATION/blob/e0eb6d13719354fa0fc5bc1cb4a50d479e53c45a/presentation/telemetry/evidence/sustained-48705197798/benchmark/final_view.png). The last image shows the selected open vista, primary actor and compact tug with distinct main/trim exhausts. Its status panel agrees with Performance/scenario 15.

- This is software Vulkan lifecycle observation, with no hardware throughput acceptance.
- GPU/render-CPU values have no matching wall-frame identifier. Boundary phases reduce contamination without proving exact alignment.
- Streamer records establish controller reference/request drainage; engine estimates do not establish driver residency reclamation.
- This run recorded 2,867 frames into a 36,000-frame ring and did not exercise ring overflow. Earlier reduced-capacity orchestration tests cover that behaviour.
- Exterior departures are confirmed by lifecycle receipts. Earlier dedicated rendered probes supply occlusion and retirement comparisons. This long run provides initial/final screenshots, not a frame-by-frame visual recording.
- The actor and tug remained labelled visual fixtures. No external physical simulation handoff occurred in this campaign.

No source changes or additional campaign were needed after this review.

## Editorial scope

This permanent note retains the specialist's results and scope, with layout condensed by the parent. The parent corrected one shorthand before publication: four is the maximum observed streamer high-water, not the value in the initial zero-request records. Raw evidence is unchanged.

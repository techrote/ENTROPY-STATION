# Sustained frame evidence

Instantiate frame_telemetry.gd as a Node in the running exhibition. It enables
Godot's measured render time for the containing viewport and samples wall-clock
frame intervals. No full-resolution render targets are allocated.

API: start_capture(warmup_frames=120, capacity=7200), set_context(Dictionary),
get_summary(), get_raw_samples(), write_capture("user://visual_benchmarks/capture.json").
Checkpoint consumers can use get_recorded_sample_count() and
get_raw_samples_since(first_serial); compare returned serials to the requested
range so overwritten history is never silently represented as complete.
Default memory is bounded to the most recent 7,200 samples; maximum 36,000.
The laboratory should refresh summaries at a modest UI rate, not every frame.

Context should include exact source_commit, source_tree, environment_id,
manifest SHA-256, camera/projection, viewport resolution, quality, FX switches,
driver/settings and whether an operator witnessed the rendered session.
Synthetic record_sample replay must be labelled evidence_kind=synthetic_unit_test.

The JSON preserves p50/p95/p99, maximum frame interval, 60/120 Hz budget misses,
50/100 ms hitches, GPU/CPU timestamp availability, raw chronological samples,
engine/adapter/OS/CPU identity, texture/buffer estimates and rendering counters.
Zero GPU timestamps are unavailable, not proof of zero GPU cost.

Every raw sample has a serial and context-segment ID. Changing environment,
quality or diagnostic settings starts a new metadata segment without deleting
transition hitches or relabelling earlier samples as the latest view. The
export includes context and retained-frame count for every segment. Unreferenced
metadata is retired as the frame ring advances. A separate 256-segment cap
discards oldest frames if settings change excessively; the report records those
discards. No retained sample is left with missing context metadata. Set context
before a transition and include transition_from/to when attributing loading work.

GPU timestamp retrieval can lag the corresponding wall interval; segment-level
steady-state comparisons are appropriate, while exact same-index wall/GPU
causality is not assumed.

Wall time includes pacing and work across the application. Viewport GPU time
covers this viewport. Render CPU plus shared frame setup excludes script and
simulation CPU; shared frame setup must not be added twice across viewports.
The exporter does not claim GPU utilization or full residency from estimated
engine counters. Use an external GPU profiler for overdraw, texture bandwidth,
shader cost, queue occupancy and causal attribution.

Renderer classification separates headless, known software renderers, unknown
adapter and reported hardware adapter. An adapter name alone never turns a
test into owner hardware acceptance. Every report remains observation-only.

## Reproducible owner run

1. Use the exact portable evaluator and retain its source/asset identities.
2. Select 1920x1080, Forward+/Vulkan, full quality; record VSync/frame cap.
3. Traverse all environments once, then start a new sustained capture.
4. Record at least one minute per representative view and a separate traversal
   including scene transitions. Keep transition hitches in the traversal run.
5. Repeat matched camera/FX states at balanced and performance quality without
   changing artwork or resolution. Export each JSON before the ring overwrites.
6. Preserve all adverse visual/performance results. Compare raw traces as well
   as quantiles; assess 60 FPS and scaling toward 120 FPS against actual play.

Initial shader compilation is not the principal performance objective.
Software-rendered evidence establishes visual/functionality comparisons only;
it must not be used to remove valuable graphical features or claim TITAN RTX
throughput.

## Automated exhibition benchmark

The integrated evaluator includes `exhibition_benchmark.gd`. It loads the ordinary
exhibition at runtime, requests a 1920x1080 viewport, drives an explicitly labelled
visual fixture through actor/camera/survey-light paths, visits the catalogue, and
keeps its incoming scene transitions in the trace. It does not run physical or
habitat simulation. Ordinary exhibition keys are disabled during a run; the clean
status panel, Cancel button, Escape and window close save a partial observation.
Pending asynchronous scene handoffs drain before resource retirement.

From a source checkout with Godot 4.7.2:

```sh
godot --path . --rendering-method forward_plus --rendering-driver vulkan \
  --audio-driver Dummy --disable-vsync --resolution 1920x1080 \
  --script presentation/telemetry/exhibition_benchmark.gd -- \
  --seconds=300 --warmup=5 --quality=balanced --output=/absolute/path/to/captures
```

On the portable evaluator, `RUN_BENCHMARK.bat` supplies the engine and project
paths. The parent packager passes an absolute captures directory beside the
launcher. Relative `--output` paths in the script itself are project-relative.
An existing observations directory is preserved: the next run creates a unique
UTC-stamped child directory and prints the actual output location.

| Option | Meaning |
| --- | --- |
| `--seconds=300` | Total sustained dwell across the entire plan. Five environments receive approximately 60 seconds each; loading/transition/checkpoint time is additional. The script's own default is 60 total seconds. |
| `--warmup=5` | Initial wall-clock warmup plus at least eight actually drawn frames. Warmup remains in the raw trace under `initial_warmup`; it is separate from requested sustained dwell. |
| `--quality=balanced` | `full`, `balanced`, or `performance`; original artwork resolution is preserved by the profiles. |
| `--environment=all` | Visit the full catalogue. A zero-based index selects one environment. |
| `--sweep-quality` | Visit all selected environments at each profile. `--seconds=900` gives approximately 60 seconds to each of fifteen scene/profile combinations. |
| `--output=/absolute/path` | Directory for recoverable JSON, CSV and actual rendered start/final PNGs. |
| `--headless-smoke` | Requires Godot `--headless`; clamps dwell to at most two seconds and warmup to 0.1 seconds. Labels everything orchestration-only, reports no readback dimensions, and never emits pretend screenshots. |

`benchmark_index.json` is the campaign index. It records source/runner/manifest
identities, adapter classification, actual image and logical viewport dimensions,
VSync/frame cap, all planned/completed/cancelled scenarios, per-view compositor and
FX counters, capture completeness, and links plus SHA-256 for every raw chunk.
Missing GPU timestamps remain null in JSON and blank in CSV. Wall timestamps are
monotonic CPU observations and must not be called GPU timestamps.

The live telemetry ring never exceeds 36,000 samples. The runner checkpoints at
12,000 new samples and every scenario boundary, preserving earlier views as
`chunks/chunk_XXXXX.json` and `.csv`. Consequently a long 300/900-second campaign
can retain complete raw history on disk even after the cumulative ring wraps.
Every archive records its exact half-open serial range and any missing frames.
The 4,096-chunk guard fails explicitly instead of allowing unbounded metadata.
Cancellation still writes the final partial chunk.

`observations.json`, `frames.csv` and `segments.csv` describe the current retained
ring tail. **They are not a whole-campaign summary after ring overwrite.** Read
`scenario_archive_coverage` and the indexed chunks to compare every environment.
Exact nearest-rank p50/p95/p99 are supplied for each context segment inside each
chunk. A long view split across chunks is explicitly marked; its distributions
are separate, not averaged into an invented combined quantile. Complete raw rows
remain available for external whole-view analysis.

Synchronous checkpoint cost is retained under the `capture_export` phase; it is
not relabelled as environment rendering or silently deleted. Compare
`sustained_motion` separately and inspect `transition` for streaming hitches.
Final output after the capture stops is outside measured duration. The report
always remains observation-only; neither a hardware adapter name nor favourable
numbers automatically pass the 60/120 FPS target.

## Headless orchestration qualification

```sh
python3 tests/visual/fx_benchmark_check.py --output /absolute/path/to/smoke-evidence
```

This error-aware gate runs the actual integrated exhibition, quality sweep and
asynchronous handoffs. A labelled test subclass duplicates the existing manifest
only when the checkout has one catalogue item, injects cancellation during a
handoff, and reduces the ring to 48 samples with 16-sample checkpoints. It checks
that ring overwrite actually occurs while every original serial survives on disk,
that all profiles retain coverage, that chunk hashes/CSV/quantiles agree, and that
the renderer cannot be misclassified as hardware. It is a functional test of
orchestration and retirement, not rendered visual evidence or a performance run.

API semantics checked against:
https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html
(viewport_set_measure_render_time, viewport_get_measured_render_time_gpu,
viewport_get_measured_render_time_cpu, get_frame_setup_time_cpu).

## Exact whole-campaign analysis

The standard-library companion verifies every indexed raw chunk and recomputes
the complete campaign, including scenes that have left the live 36,000-frame
ring:

```sh
python3 presentation/telemetry/analyze_benchmark.py /absolute/capture/benchmark_index.json --output /absolute/capture/analysis
python3 presentation/telemetry/analyze_benchmark.py /absolute/capture/benchmark_index.json --qualification /absolute/evidence/qualification.json
python3 tests/visual/fx_trace_analysis_test.py
```

Python 3.10 or later is sufficient. The analyzer writes `analysis.json`,
`summary.md` and `metrics.csv`. An existing report is preserved in place and a
new timestamped directory is used. Exact nearest-rank p50/p95/p99/max, means,
60/120 Hz wall-budget exceedances and 50/100 ms hitches are computed separately
for the complete campaign, each environment, quality, phase, and combined
environment/quality/phase. Each value comes from raw samples; chunk quantiles
are never averaged. The cumulative `observations.json` tail is not an input.

Both JSON and CSV chunk hashes are checked against the index, followed by
contiguous sample serials, reconciled monotonic wall intervals, context
membership, stable source/manifest identity and completed-plan coverage.
A missing, corrupt, duplicated or contradictory chunk produces a
`REJECTED_INTEGRITY` receipt and exit code 2, with no whole-campaign metrics.
Cancelled or failed acquisitions remain labelled as such even when their
available raw history is complete. Null GPU/render-CPU timestamps remain
unavailable in JSON and blank in CSV. Wall intervals are not GPU measurements.
A reported hardware adapter does not grant performance acceptance.

The optional qualification file retains an exact source commit/tree when it
matches the capture's embedded identity. For source checkouts whose runner
records `UNRECORDED_SOURCE_CHECKOUT`, the wrapper must explicitly reference
the original capture output directory. The report states this weaker binding
rather than replacing the runner's own identity. Hashes detect changes relative
to the supplied index; they do not cryptographically authenticate acquisition.

Reviewed bounds are 4,096 chunks, 2,000,000 frames, 32 MiB per raw file, 16 MiB
index, 2 GiB total input, 32,768 context IDs and 4,096 metric groups. Compact
numeric arrays retain exact populations within those bounds. An excessive
archive is rejected rather than silently truncated; split longer evaluations
into complete campaigns. `--max-samples` can lower the limit. Relative archive
paths must stay within the capture directory; absolute paths, traversal,
duplicate files and ambiguous JSON are rejected.

The integrity suite uses explicitly synthetic captures and includes raw
pooling across chunks, missing/corrupt history, ring-tail independence, source
and context changes, nullable timestamps, classification, cancelled plans and
report preservation. It does not measure rendering. Actual CI archive analysis
and rendered quality sweeps are recorded separately with their exact revisions.

## Capture and transition boundaries

The initial software quality sweep exposed a delayed render timestamp: its first
recorded wall interval was 1.641 ms while the API still returned 12,568.761 ms GPU
and 2,959.960 ms render-CPU values from earlier work. That complete observation is
preserved in run 48693435727; its full-profile GPU p99 is affected by the boundary
and must not be described as a steady rendering cost.

The runner now starts raw capture before warmup, retains at least eight actual
rendered warmup frames, and records four conservative `capture_boundary` frames
after the initial screenshot. Scene/profile changes retain three
`transition_boundary` rendered frames before sustained dwell. Headless
orchestration uses process frames and records zero rendered frames. Warmup,
boundaries, transitions and checkpoint work all remain indexed; none are deleted
from the raw archive. `archive_phase_totals`, `warmup_observation` and
`boundary_observations` state their observed coverage.

These frame counts are conservative instrumentation policy. The Godot timing APIs
do not expose an identifier that joins an individual GPU/CPU measurement to its
wall interval. Boundary phases reduce contamination without proving exact
alignment. The analyzer retains all values and computes separate exact
populations for every phase. Inspect the whole trace and boundary populations
when assessing long observations; compare `sustained_motion` deliberately.

## Streamer reference observations

Each scenario receipt includes copied `streamer_before` and `streamer_after`
status records. They expose the active/requested ticket, queued replacement,
in-flight and high-water request counts, prepared texture references and their
logical RGBA8 size estimate. The runner also retains status before and after the
shutdown transition drain. These sparse observations do not allocate per frame
and contain no texture or node references.

An idle streamer should have no active ticket, no queued request, no in-flight
requests, no prepared textures and zero prepared bytes. The focused orchestration
gate checks those invariants after ordinary, swept and cancelled handoffs. These
are controller reference observations before the stage is destroyed. GPU memory
residency, driver cache retirement and final node destruction require separate
evidence; a stable or rising rendering-memory counter alone proves neither a
leak nor residency reclamation. The whole-campaign analyzer retains these records
with each scenario and in `observation.streamer_shutdown_observation`.

# Sustained frame evidence

Instantiate frame_telemetry.gd as a Node in the running exhibition. It enables
Godot's measured render time for the containing viewport and samples wall-clock
frame intervals. No full-resolution render targets are allocated.

API: start_capture(warmup_frames=120, capacity=7200), set_context(Dictionary),
get_summary(), get_raw_samples(), write_capture("user://visual_benchmarks/capture.json").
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

API semantics checked against:
https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html
(viewport_set_measure_render_time, viewport_get_measured_render_time_gpu,
viewport_get_measured_render_time_cpu, get_frame_setup_time_cpu).

# FX qualification record

Status: Experimental / Draft / HOLD. Date: 11 December 2026 UTC.

## Preserved adverse result

Initial source d1899d06545f6aea80791c687b74b4e71581462c produced:

    SHADER ERROR: Unknown identifier in expression: 'INV_PROJECTION_MATRIX'.
    ERROR: Shader compilation failed.

The distortion shader referenced a stage builtin inside a helper function.
GDScript assertions could still finish and the process could exit zero. That
combination was rejected as a qualification pass. The shader now takes the
matrix as an explicit argument from fragment(). The behavioral suite now checks
shader reflection, and fx_check.py rejects any SCRIPT ERROR, SHADER ERROR or
ERROR line even when the executable exits zero. The parent independently
reproduced the same initial defect.

## Corrected functional execution

Local executable: Godot 4.7.2.stable.official.ed1daf0bf. The corrected suite
completed 380 checks, zero assertions and zero engine-error markers. This
includes read-only physical shard snapshots (one visual shard, no decorative
offset), generation/sequence/tick fences, interrupted event intake, quality
budget saturation, resource retirement, continuous pose interpolation and
telemetry tail/availability semantics. Exact source digests, binary digest,
commands and raw log are produced by fx_check.py.

The subsequent optional sibling adapter adds 22 passing boundary checks
(402 total): real astronaut and spacecraft snapshot forms, canonical SI
positions, rotated nozzle mounts, actual throttle, stopping absent actuations,
immutable input records, dual-identity habitat events, canonical ticks and
explicitly bound pressure-flow locations. These are shape/behavior tests, not
an execution of the sibling solvers inside the visual exhibition.

Telemetry context retention adds ten further passing checks (412 total).
Earlier scene/quality samples retain their original metadata; transition
hitches remain in the trace. Context saturation is bounded and explicitly
reports discarded oldest frames. A real JSON export was read back to verify
raw samples and context segments before its temporary test file was retired.

This is headless functional evidence. It establishes neither rendered visual
correctness nor NVIDIA TITAN RTX performance. The separate rendered probe
exercises foreground cutout ordering and all material families. The parent
will retain its screenshots, renderer identity and JSON receipt separately.

## First actual rendered run and probe-coordinate correction

GitHub Actions run 48680805107, exact integrated source
b50e72b25c00bc7e537cdc9ba51d6df18a006a08, executed Forward+ with
llvmpipe (LLVM 20.1.2, 256 bits), Vulkan API 1.4.318. This is software-rendered
evidence. PNGs show the rear hologram correctly hidden by the opaque half of a
cutout bulkhead, visible through its aperture, and visible ahead of the bulkhead
after moving it forward. All eleven effect types were also rendered.

The first numerical image probe failed because camera.unproject_position gave
logical 1920x1080 coordinates while screenshot readback was 960x540. The sampled
regions missed the visible objects, producing three zero differences. The probe
now maps logical camera coordinates to actual image pixels and records both
sizes and sample rectangles. The original failed result is
retained. Offline analysis of those preserved images using corrected rectangles
gave mean RGB differences 0.0 behind the opaque half, 0.0889532 through the
aperture, and 0.0718409 in front of the opaque half. That analysis corroborates
the images but is not represented as a rerun of the corrected probe.

The run also reported unavailable audio hardware before falling back to dummy
audio. The dedicated FX runner now explicitly selects --audio-driver Dummy for
render qualification, keeping genuine engine errors gated.

The corrected probe was then actually rerun in
[Actions run 48682110778](https://github.com/techrote/ENTROPY-STATION/actions/runs/48682110778),
at exact integrated source `b474d73d813539307d94c720dc76871deb09d605`.
All twelve functional/render gates passed with zero detected engine errors.
The [FX receipt](https://github.com/techrote/ENTROPY-STATION/blob/work/visual-rendered-002-48682110778/presentation/exhibition/evidence/run-48682110778/fx/fx_render_report.json)
records seven checks and zero failures: mean RGB difference is 0.0 behind the
opaque half, 0.08834033 through the aperture, and 0.07199295 ahead of the opaque
half. Logical viewport 1920x1080, actual readback 960x540 and calibrated sample
rectangles are recorded. All eleven FX kinds were instantiated with 720 particle
slots, six light slots and two fog volumes inside the bounded high profile.
This is actual Forward+/Vulkan software-rendered evidence on llvmpipe, not a
TITAN RTX throughput measurement. The prior adverse evidence remains relevant.

Three further functional checks (415 total) cover ownership generation changes:
presentation snaps to a newly owned completed state instead of interpolating
across an unknown ownership/sector discontinuity, and explicit wrong-environment
snapshots are rejected. Sibling normalization now retains sector_id for routing.

## Sustained benchmark orchestration

The automated exhibition benchmark has been executed against the parent's live
integration with the new snapshot-presenter actor. A dedicated headless fixture
uses the actual scene streamer, repeats a manifest only if the checkout catalogue
contains one environment, sweeps all quality profiles, and cancels during an
asynchronous handoff. A 48-frame ring and 16-frame archive target deliberately
force cumulative overwrite. All original raw serials survive in indexed chunks;
early scene/quality coverage is not lost from the campaign evidence. The original
192-check run also verified cancellation drain, explicit missing GPU measurements,
correct per-segment quantiles, and preservation of pre-existing observations.
The subsequent 250-check run additionally verifies chunk file digests. These are functional
orchestration results. No rendered or hardware throughput claim follows from them.

## Remaining gates

- Extend the passing focused Forward+ probes with final-gallery inspection of halos and translucent intersections.
- Compare matched quality states with complete environment artwork.
- Run sustained 1080p Windows hardware captures, including transitions.
- Review proxy shadow/light leakage and transparent interpenetration in real art.
- Validate real 001/003 event adapters; exhibition mock events are not simulation.

No software timing has selected feature removals or been described as hardware
performance acceptance. Initial compilation duration is not a performance goal.

## Ordinary benchmark startup defect and correction

[Actions run 48685014825](https://github.com/techrote/ENTROPY-STATION/actions/runs/48685014825)
at exact source `6d9340c8f93c60e07857b0e63bd4e10a71578b00` passed all fifteen
preceding functional and rendered gates. The ordinary non-sweep benchmark then
failed during plan construction: a conditional expression returned an untyped
Array to an Array[String] variable. The empty plan subsequently reached index 0,
and the error-aware harness stopped the process at its 600-second timeout.
No sustained timing observations were obtained. That elapsed timeout is a startup
implementation defect, not a software-rendering performance measurement.

The fix constructs the typed quality array explicitly and refuses an empty plan
before any indexing. The headless gate now exercises the ordinary default-quality
path as well as the quality sweep, plus a deliberately empty planner that must
exit with a failed receipt instead of hanging. The corrected source requires a
fresh runtime/CI run; its successful execution is not inferred from inspection.

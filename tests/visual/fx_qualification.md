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

## Remaining gates

- Execute fx_render_probe.gd under Forward+; inspect effects, halos and alpha.
- Compare matched quality states with complete environment artwork.
- Run sustained 1080p Windows hardware captures, including transitions.
- Review proxy shadow/light leakage and transparent interpenetration in real art.
- Validate real 001/003 event adapters; exhibition mock events are not simulation.

No software timing has selected feature removals or been described as hardware
performance acceptance. Initial compilation duration is not a performance goal.

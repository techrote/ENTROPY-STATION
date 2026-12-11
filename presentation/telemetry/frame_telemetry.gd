extends Node
## Sustained presentation evidence; deliberately separate from simulation telemetry.
## Wall frame interval, render CPU work and GPU timestamps are different quantities.
## Headless/zero timestamps are unavailable measurements, never "zero GPU cost".

signal capture_written(path: String, frames: int)

const MAX_SAMPLES: int = 36000
const MAX_CONTEXT_SEGMENTS: int = 256
var enabled: bool = true
var warmup_frames: int = 120
var sample_capacity: int = 7200
var context: Dictionary = {}
var _frame_ms := PackedFloat64Array()
var _gpu_ms := PackedFloat64Array()
var _render_cpu_ms := PackedFloat64Array()
var _time_us := PackedInt64Array()
var _sample_segments := PackedInt64Array()
var _sample_serials := PackedInt64Array()
var _segment_contexts: Dictionary = {}
var _segment_refcounts: Dictionary = {}
var _context_segment: int = 0
var _total_recorded: int = 0
var _context_evicted_samples: int = 0
var _cursor: int = 0
var _count: int = 0
var _seen: int = 0
var _last_tick_us: int = 0
var _started_at: String = ""
var _viewport_rid: RID
var _render_measurement_enabled: bool = false

func _ready() -> void:
	_viewport_rid = get_viewport().get_viewport_rid()
	if DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(_viewport_rid, true)
		_render_measurement_enabled = true
	start_capture(warmup_frames, sample_capacity)

func _exit_tree() -> void:
	if _render_measurement_enabled and _viewport_rid.is_valid():
		RenderingServer.viewport_set_measure_render_time(_viewport_rid, false)

func start_capture(warmup: int = 120, capacity: int = 7200) -> void:
	warmup_frames = clampi(warmup, 0, 3600)
	sample_capacity = clampi(capacity, 1, MAX_SAMPLES)
	_frame_ms.resize(sample_capacity)
	_gpu_ms.resize(sample_capacity)
	_render_cpu_ms.resize(sample_capacity)
	_time_us.resize(sample_capacity)
	_sample_segments.resize(sample_capacity)
	_sample_serials.resize(sample_capacity)
	_context_segment = 0
	_segment_contexts = {0: context.duplicate(true)}
	_segment_refcounts = {0: 0}
	_total_recorded = 0
	_context_evicted_samples = 0
	_cursor = 0
	_count = 0
	_seen = 0
	_last_tick_us = Time.get_ticks_usec()
	_started_at = Time.get_datetime_string_from_system(true, true)

func set_context(value: Dictionary) -> void:
	if context == value:
		return
	if int(_segment_refcounts.get(_context_segment, 0)) == 0:
		_segment_refcounts.erase(_context_segment)
		_segment_contexts.erase(_context_segment)
	context = value.duplicate(true)
	_context_segment += 1
	_segment_contexts[_context_segment] = context.duplicate(true)
	_segment_refcounts[_context_segment] = 0
	# Retain complete metadata for every retained frame. If context is changed
	# excessively, discard oldest frames instead of mislabelling them as the new scene.
	while _segment_contexts.size() > MAX_CONTEXT_SEGMENTS and _count > 0:
		_release_segment(_sample_segments[_physical_index(0)])
		_count -= 1
		_context_evicted_samples += 1

func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var elapsed_ms: float = float(now - _last_tick_us) / 1000.0
	_last_tick_us = now
	if not enabled or elapsed_ms <= 0.0:
		return
	_seen += 1
	if _seen <= warmup_frames:
		return
	var gpu: float = -1.0
	var cpu: float = -1.0
	if _render_measurement_enabled:
		var measured_gpu: float = RenderingServer.viewport_get_measured_render_time_gpu(_viewport_rid)
		var measured_cpu: float = RenderingServer.viewport_get_measured_render_time_cpu(_viewport_rid)
		# Some backends/drivers return 0 when unsupported. Preserve that as missing.
		if measured_gpu > 0.0 and is_finite(measured_gpu):
			gpu = measured_gpu
		if measured_cpu > 0.0 and is_finite(measured_cpu):
			cpu = measured_cpu + RenderingServer.get_frame_setup_time_cpu()
	record_sample(elapsed_ms, gpu, cpu, now)

func record_sample(frame_ms: float, gpu_ms: float = -1.0,
		render_cpu_ms: float = -1.0, timestamp_us: int = 0) -> bool:
	# Also usable for offline replay/tests. Replay evidence must be labelled in context.
	if not is_finite(frame_ms) or frame_ms <= 0.0:
		return false
	if _frame_ms.size() != sample_capacity:
		start_capture(warmup_frames, sample_capacity)
	if _count == sample_capacity:
		_release_segment(_sample_segments[_cursor])
	_frame_ms[_cursor] = frame_ms
	_gpu_ms[_cursor] = gpu_ms if is_finite(gpu_ms) and gpu_ms > 0.0 else -1.0
	_render_cpu_ms[_cursor] = render_cpu_ms if is_finite(render_cpu_ms) and render_cpu_ms > 0.0 else -1.0
	_time_us[_cursor] = timestamp_us
	_sample_segments[_cursor] = _context_segment
	_sample_serials[_cursor] = _total_recorded
	_segment_refcounts[_context_segment] = int(_segment_refcounts.get(_context_segment, 0)) + 1
	_total_recorded += 1
	_cursor = (_cursor + 1) % sample_capacity
	_count = mini(_count + 1, sample_capacity)
	return true

func get_summary() -> Dictionary:
	var frames: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var total_ms: float = 0.0
	var above_60: int = 0
	var above_120: int = 0
	var above_50: int = 0
	var above_100: int = 0
	for logical: int in _count:
		var index: int = _physical_index(logical)
		var frame: float = _frame_ms[index]
		frames.append(frame)
		total_ms += frame
		if frame > 1000.0 / 60.0: above_60 += 1
		if frame > 1000.0 / 120.0: above_120 += 1
		if frame > 50.0: above_50 += 1
		if frame > 100.0: above_100 += 1
		if _gpu_ms[index] > 0.0: gpu.append(_gpu_ms[index])
		if _render_cpu_ms[index] > 0.0: cpu.append(_render_cpu_ms[index])
	frames.sort()
	gpu.sort()
	cpu.sort()
	var identity: Dictionary = get_renderer_identity()
	var summary: Dictionary = {
		"schema_version": 1,
		"mission": "ES-LAYERED-VISUAL-RENAISSANCE-002",
		"started_at_utc": _started_at, "context": context.duplicate(true),
		"renderer": identity, "warmup_frames_excluded": warmup_frames,
		"frames_seen": _seen, "retained_frames": _count,
		"sample_capacity": sample_capacity, "samples_recorded": _total_recorded,
		"ring_overwritten": maxi(0, _total_recorded - _count - _context_evicted_samples),
		"context_evicted_samples": _context_evicted_samples,
		"context_segments": get_context_segments(),
		"captured_wall_duration_s": total_ms / 1000.0,
		"wall_frame_ms": _distribution(frames),
		"viewport_gpu_ms": _distribution(gpu),
		"viewport_render_cpu_plus_setup_ms": _distribution(cpu),
		"gpu_timestamp_samples": gpu.size(), "cpu_timestamp_samples": cpu.size(),
		"mean_fps_from_wall_intervals": float(_count) * 1000.0 / total_ms if total_ms > 0.0 else 0.0,
		"frames_over_16_667_ms": above_60, "frames_over_8_333_ms": above_120,
		"hitches_over_50_ms": above_50, "hitches_over_100_ms": above_100,
		"target_60_over_budget_fraction": float(above_60) / float(_count) if _count > 0 else 0.0,
		"target_120_over_budget_fraction": float(above_120) / float(_count) if _count > 0 else 0.0,
		"render_counters": get_render_counters(),
		"acceptance": "OBSERVATION_ONLY_OWNER_REVIEW_REQUIRED",
		"measurement_notes": [
			"Wall frame intervals include pacing, scheduling and all work, and are not GPU time.",
			"Viewport GPU timestamps cover this viewport only; 0/unsupported values are missing.",
			"Render CPU adds shared frame-setup work once; script and simulation CPU are not included.",
			"Particles and translucent overdraw need external GPU capture for causal attribution.",
			"Warmup is excluded explicitly; scene-transition hitches after warmup remain in this capture.",
			"Ring retains the newest samples when full; export before overwriting if every frame is needed.",
			"Raw frame segment IDs preserve the scene/quality context at sample time; summary context is the current view.",
			"GPU timestamps can lag wall intervals; use steady segments for causal comparisons, not one-frame alignment."
		]
	}
	return summary

func get_raw_samples() -> Array[Dictionary]:
	return get_raw_samples_since(0)

func get_recorded_sample_count() -> int:
	## Monotonic capture serial, including frames that have left the bounded ring.
	return _total_recorded

func get_raw_samples_since(first_serial: int) -> Array[Dictionary]:
	## A bounded checkpoint reader. Callers must compare the first returned serial
	## with the requested serial to identify any history already overwritten.
	var samples: Array[Dictionary] = []
	for logical: int in _count:
		var index: int = _physical_index(logical)
		if _sample_serials[index] < first_serial:
			continue
		samples.append({
			"sample_serial": _sample_serials[index], "context_segment": _sample_segments[index],
			"timestamp_us": _time_us[index],
			"wall_frame_ms": _frame_ms[index],
			"gpu_ms": _gpu_ms[index] if _gpu_ms[index] > 0.0 else null,
			"render_cpu_plus_setup_ms": _render_cpu_ms[index] if _render_cpu_ms[index] > 0.0 else null
		})
	return samples

func get_context_segments() -> Array[Dictionary]:
	var segments: Array[Dictionary] = []
	var ids: Array = _segment_contexts.keys()
	ids.sort()
	for id: int in ids:
		segments.append({"id": id, "retained_frames": int(_segment_refcounts.get(id, 0)), "context": _segment_contexts[id].duplicate(true)})
	return segments

func write_capture(path: String = "user://visual_benchmarks/capture.json") -> Dictionary:
	# Evidence export is deliberately restricted to the application's writable data folder.
	if not path.begins_with("user://") or ".." in path or not path.ends_with(".json"):
		return {"ok": false, "reason": "capture path must be a safe user:// JSON path"}
	var directory: String = ProjectSettings.globalize_path(path.get_base_dir())
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(directory)
	if directory_error != OK:
		return {"ok": false, "reason": "cannot create evidence directory", "error": directory_error}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "reason": "cannot open evidence file", "error": FileAccess.get_open_error()}
	var report: Dictionary = get_summary()
	report["samples"] = get_raw_samples()
	file.store_string(JSON.stringify(report, "\t", true, true))
	file.flush()
	file.close()
	capture_written.emit(path, _count)
	return {"ok": true, "path": ProjectSettings.globalize_path(path), "frames": _count}

static func get_renderer_identity() -> Dictionary:
	var adapter: String = RenderingServer.get_video_adapter_name()
	var classification: String = classify_renderer(DisplayServer.get_name(), adapter)
	var device_type: int = RenderingServer.get_video_adapter_type()
	if device_type == RenderingDevice.DEVICE_TYPE_CPU and classification != "headless_functional":
		classification = "software_rendered"
	return {
		"classification": classification,
		"adapter": adapter, "vendor": RenderingServer.get_video_adapter_vendor(),
		"api_version": RenderingServer.get_video_adapter_api_version(),
		"device_type": device_type, "rendering_method": RenderingServer.get_current_rendering_method(),
		"display_server": DisplayServer.get_name(), "os": OS.get_name(),
		"cpu": OS.get_processor_name(), "cpu_threads": OS.get_processor_count(),
		"engine_version": Engine.get_version_info(),
		"hardware_acceptance_claimed": false
	}

static func classify_renderer(display_server: String, adapter: String) -> String:
	if display_server.to_lower() == "headless":
		return "headless_functional"
	var lower: String = adapter.to_lower()
	for marker: String in ["llvmpipe", "lavapipe", "swiftshader", "software", "basic render", "softpipe"]:
		if marker in lower:
			return "software_rendered"
	if adapter.is_empty():
		return "renderer_unknown"
	return "hardware_adapter_reported"

static func get_render_counters() -> Dictionary:
	return {
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"texture_memory_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"buffer_memory_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
		"video_memory_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"note": "Engine estimates, not a full GPU residency or utilization measurement."
	}

func _physical_index(logical: int) -> int:
	return (_cursor - _count + logical + sample_capacity) % sample_capacity

func _release_segment(id: int) -> void:
	var remaining: int = maxi(0, int(_segment_refcounts.get(id, 0)) - 1)
	_segment_refcounts[id] = remaining
	if remaining == 0 and id != _context_segment:
		_segment_refcounts.erase(id)
		_segment_contexts.erase(id)

static func _distribution(sorted_values: Array[float]) -> Dictionary:
	if sorted_values.is_empty():
		return {"available": false, "count": 0, "p50": null, "p95": null, "p99": null, "max": null}
	return {
		"available": true, "count": sorted_values.size(),
		"p50": percentile(sorted_values, 0.50), "p95": percentile(sorted_values, 0.95),
		"p99": percentile(sorted_values, 0.99), "max": sorted_values[-1]
	}

static func percentile(sorted_values: Array[float], fraction: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	# Nearest rank: deterministic and preserves actual tail samples.
	var index: int = clampi(int(ceil(clampf(fraction, 0.0, 1.0) * sorted_values.size())) - 1, 0, sorted_values.size() - 1)
	return sorted_values[index]

extends RefCounted
## Explicit normal-play measurement. Sampling never changes simulation authority.
const MAX_SAMPLES: int = 120000
var active: bool = false
var requested_s: float = 60.0
var start_usec: int = 0
var previous_frame_usec: int = 0
var start_tick: int = 0
var initial_context: Dictionary = {}
var frame_intervals_us: Array[int] = []
var frame_intervals_ms: Array[float] = []
var control_callback_us: Array[float] = []
var process_monitor_ms: Array[float] = []
var physics_monitor_ms: Array[float] = []
var peak_active_2d: int = 0
var peak_active_3d: int = 0
var peak_pairs_2d: int = 0
var peak_pairs_3d: int = 0

static func declared_build_identity(receipt: Variant, receipt_name: String) -> Dictionary:
    if not receipt is Dictionary or not receipt.get("source") is Dictionary:
        return {"status":"missing_or_invalid_provenance","receipt":receipt_name,"source":{},
            "runtime_binary_hashes_verified":false}
    var dependencies: Variant = receipt.get("dependencies",receipt.get("dependency_receipt",{}))
    return {"status":"declared_receipt_not_rehashed","receipt":receipt_name,"source":receipt.source.duplicate(true),
        "declared_dependencies":dependencies.duplicate(true) if dependencies is Dictionary else {},
        "experimental_native_override":receipt.get("experimental_native_override",null),
        "native_library_layout":receipt.get("native_library_layout",[]),
        "declared_engine":receipt.get("engine_version",receipt.get("engine","")),
        "runtime_binary_hashes_verified":false}

func begin(context: Dictionary, duration_s: float = 60.0) -> Dictionary:
    if active:
        return {"accepted": false, "reason": "capture_already_active"}
    if not is_finite(duration_s) or duration_s < 0.25 or duration_s > 120.0:
        return {"accepted": false, "reason": "duration_out_of_range"}
    initial_context = context.duplicate(true)
    requested_s = duration_s
    start_usec = Time.get_ticks_usec()
    previous_frame_usec = 0
    start_tick = Engine.get_physics_frames()
    frame_intervals_us.clear()
    frame_intervals_ms.clear()
    control_callback_us.clear()
    process_monitor_ms.clear()
    physics_monitor_ms.clear()
    peak_active_2d = 0
    peak_active_3d = 0
    peak_pairs_2d = 0
    peak_pairs_3d = 0
    active = true
    return {"accepted": true, "requested_duration_s": requested_s}

func observe_frame() -> bool:
    if not active:
        return false
    var now: int = Time.get_ticks_usec()
    if previous_frame_usec > 0 and now > previous_frame_usec:
        var interval_us: int = now - previous_frame_usec
        frame_intervals_us.append(interval_us)
        frame_intervals_ms.append(float(interval_us) / 1000.0)
        process_monitor_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
        physics_monitor_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
    previous_frame_usec = now
    peak_active_2d = maxi(peak_active_2d, PhysicsServer2D.get_process_info(PhysicsServer2D.INFO_ACTIVE_OBJECTS))
    peak_active_3d = maxi(peak_active_3d, PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS))
    peak_pairs_2d = maxi(peak_pairs_2d, PhysicsServer2D.get_process_info(PhysicsServer2D.INFO_COLLISION_PAIRS))
    peak_pairs_3d = maxi(peak_pairs_3d, PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_COLLISION_PAIRS))
    return float(now - start_usec) >= requested_s * 1000000.0 or frame_intervals_ms.size() >= MAX_SAMPLES

func observe_control_callback(elapsed_us: float) -> void:
    if active and control_callback_us.size() < MAX_SAMPLES and is_finite(elapsed_us) and elapsed_us >= 0.0:
        control_callback_us.append(elapsed_us)

static func distribution(values: Array[float]) -> Dictionary:
    if values.is_empty():
        return {"count": 0}
    var ordered: Array[float] = values.duplicate()
    ordered.sort()
    var total: float = 0.0
    for value: float in values:
        total += value
    return {"count": values.size(), "total": total, "mean": total / float(values.size()),
        "p50": ordered[int((ordered.size() - 1) * 0.50)],
        "p95": ordered[int((ordered.size() - 1) * 0.95)],
        "p99": ordered[int((ordered.size() - 1) * 0.99)], "maximum": ordered.back()}

func finish(context: Dictionary, reason: String = "manual") -> Dictionary:
    if not active:
        return {"accepted": false, "reason": "no_active_capture"}
    active = false
    var elapsed_s: float = float(Time.get_ticks_usec() - start_usec) / 1000000.0
    var frames: Dictionary = distribution(frame_intervals_ms)
    var headless: bool = DisplayServer.get_name() == "headless"
    var total_ms: float = float(frames.get("total", 0.0))
    var report: Dictionary = {
        "schema_version": 2, "accepted": true, "status": "CAPTURED",
        "evidence_class": ("scripted_rendered_wall_clock_capture" if str(initial_context.get("control_source",""))=="scripted" else "interactive_rendered_wall_clock_capture") if not headless else "headless_wall_clock_capture",
        "owner_hardware_acceptance": false, "utc": Time.get_datetime_string_from_system(true),
        "stop_reason": reason, "requested_duration_s": requested_s, "elapsed_s": elapsed_s,
        "requested_duration_completed": elapsed_s >= requested_s,
        "sample_capacity_reached": frame_intervals_ms.size() >= MAX_SAMPLES,
        "source": initial_context.get("source", {}).duplicate(true),
        "build_identity":initial_context.get("build_identity",{}).duplicate(true),
        "initial_context": initial_context.duplicate(true), "final_context": context.duplicate(true),
        "engine": Engine.get_version_info(), "physics_ticks_per_second": Engine.physics_ticks_per_second,
        "actual_physics_ticks": Engine.get_physics_frames() - start_tick,
        "time_scale": Engine.time_scale, "headless": headless, "display_server": DisplayServer.get_name(),
        "operating_system": OS.get_name(), "processor": OS.get_processor_name(),
        "logical_processors": OS.get_processor_count(),
        "logical_viewport_size":context.get("logical_viewport_size",[]),"window_pixels":context.get("window_pixels",[]),
        "display_window_pixels":context.get("display_window_pixels",[]),
        "content_scale_mode":context.get("content_scale_mode",-1),"content_scale_factor":context.get("content_scale_factor",1.0),
        "scaling_3d_scale":context.get("scaling_3d_scale",1.0),
        "renderer": "headless" if headless else RenderingServer.get_current_rendering_method(),
        "adapter": "unavailable" if headless else RenderingServer.get_video_adapter_name(),
        "backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
        "frame_interval_ms": frames, "average_sampled_fps": float(frame_intervals_ms.size()) * 1000.0 / total_ms if total_ms > 0.0 else 0.0,
        "parent_control_callback_us": distribution(control_callback_us),
        "engine_process_monitor_ms_sampled_per_frame": distribution(process_monitor_ms),
        "engine_physics_monitor_ms_sampled_per_frame": distribution(physics_monitor_ms),
        "peak_active_objects_2d": peak_active_2d, "peak_active_objects_3d": peak_active_3d,
        "peak_collision_pairs_2d": peak_pairs_2d, "peak_collision_pairs_3d": peak_pairs_3d,
        "raw_frame_intervals_us":frame_intervals_us.duplicate(),
        "raw_frame_intervals_ms": frame_intervals_ms.duplicate(),
        "authoritative_timing_samples":"integer microseconds from Time.get_ticks_usec; millisecond summaries are derived",
        "raw_parent_control_callback_us": control_callback_us.duplicate(),
        "scope": "Explicitly started live capture; wall-clock intervals between presentation callbacks. Engine monitors are sampled once per presentation callback. Parent control cost excludes actor, vessel and native solver callbacks. This is not GPU timer-query evidence or automatic hardware acceptance."
    }
    return report

static func write_report(report: Dictionary) -> Dictionary:
    if not bool(report.get("accepted", false)) or str(report.get("status", "")) != "CAPTURED":
        return {"accepted": false, "reason": "invalid_capture"}
    var directory: String = "user://physical-captures"
    var result: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
    if result != OK:
        return {"accepted": false, "reason": "capture_directory_failed", "error": result}
    var filename: String = "ES-PHYSICAL-" + Time.get_datetime_string_from_system(true).replace(":", "-") + "-" + str(Time.get_ticks_usec()) + ".json"
    var path: String = directory.path_join(filename)
    var stream: FileAccess = FileAccess.open(path, FileAccess.WRITE)
    if stream == null:
        return {"accepted": false, "reason": "capture_write_failed", "error": FileAccess.get_open_error()}
    stream.store_string(JSON.stringify(report, "  ", true, true) + "\n")
    stream.flush()
    var write_error: Error = stream.get_error()
    stream.close()
    if write_error != OK:
        return {"accepted": false, "reason": "capture_write_incomplete", "error": write_error}
    return {"accepted": true, "filename": filename, "path": path, "absolute_path": ProjectSettings.globalize_path(path)}

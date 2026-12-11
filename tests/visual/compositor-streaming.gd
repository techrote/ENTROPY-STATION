extends SceneTree
## Main-thread publication, cancellation, latest-request selection and resource ownership.

const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const Streamer = preload("res://presentation/layered/environment_streamer.gd")
var failures: int = 0
var checks: int = 0
var published: Array[int] = []
var rejected: Array[int] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("STREAMING: " + message)

func _pack(id: String) -> Dictionary:
	return {"schema_version": 2, "environment_id": id, "projection": "side",
		"extent_m": [16, 9], "anchors": [], "colliders": [],
		"layers": [{"id": "rear", "depth_m": 2, "order": 0,
			"albedo": "res://tests/visual/compositor-fixture.svg",
			"alpha_mode": "cutout", "parallax": 0.4}]}

func _drain(streamer: Node) -> bool:
	for frame in 900:
		if streamer.is_idle():
			return true
		await process_frame
	return false

func _run() -> void:
	var compositor := LayeredRenderer.new()
	root.add_child(compositor)
	var streamer := Streamer.new()
	streamer.renderer = compositor
	streamer.max_concurrent_requests = 2
	root.add_child(streamer)
	streamer.environment_ready.connect(func(ticket: int, _id: String, _result: Dictionary): published.append(ticket))
	streamer.environment_failed.connect(func(ticket: int, _errors: Array): rejected.append(ticket))
	var first: int = streamer.request_environment(_pack("first"))
	var latest: int = streamer.request_environment(_pack("latest"))
	_check(await _drain(streamer), "initial preparation drains")
	_check(not first in published and latest in published, "only newest queued request publishes")
	_check(compositor.get_manifest().environment_id == "latest", "selected environment is active")
	_check(streamer.get_status().prepared_textures == 0, "preparation releases references after publication")
	_check(streamer.get_status().high_water_requests <= 2, "loader concurrency bounded")
	var active_generation: int = compositor.get_statistics().generation
	var cancelled: int = streamer.request_environment(_pack("cancelled"))
	await process_frame
	streamer.cancel_pending()
	_check(await _drain(streamer), "inflight cancellation drains outstanding requests")
	_check(not cancelled in published, "cancelled ticket never publishes")
	_check(compositor.get_statistics().generation == active_generation, "cancellation retains current environment")
	var invalid := _pack("missing")
	invalid.layers[0].albedo = "res://tests/visual/absent.png"
	var invalid_ticket: int = streamer.request_environment(invalid)
	_check(invalid_ticket in rejected, "missing resource rejected before thread submission")
	_check(compositor.get_manifest().environment_id == "latest", "bad environment leaves active presentation intact")
	for iteration in 20:
		var ticket: int = streamer.request_environment(_pack("cycle:%d" % iteration))
		_check(await _drain(streamer), "transition %d drains" % iteration)
		_check(ticket in published, "transition %d publishes requested generation" % iteration)
	_check(streamer.get_status().inflight_texture_requests == 0, "no inflight requests remain")
	_check(streamer.get_status().prepared_rgba8_estimate_bytes == 0, "no stale preparation budget remains")
	await streamer.cancel_and_drain()
	streamer.queue_free()
	compositor.clear_environment()
	compositor.queue_free()
	await process_frame
	print(JSON.stringify({"suite": "compositor-streaming", "checks": checks, "failures": failures, "render_evidence": false}))
	quit(0 if failures == 0 else 1)

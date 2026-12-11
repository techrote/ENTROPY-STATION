extends Node
## Bounded, generation-fenced preparation for a LayeredEnvironment.
## Texture jobs use Godot's loader; scene publication always occurs on the main thread.
## Keep this node alive across sectors. Await cancel_and_drain() before retiring it.

signal environment_ready(ticket: int, environment_id: String, result: Dictionary)
signal environment_failed(ticket: int, errors: Array)
signal request_cancelled(ticket: int)
signal progress_changed(status: Dictionary)

const Guard = preload("res://presentation/layered/manifest_guard.gd")
const MAX_PREPARED_BYTES: int = 1536 * 1024 * 1024

var renderer: Node
var max_concurrent_requests: int = 4
var _generation: int = 0
var _desired: Dictionary = {}
var _active: Dictionary = {}
var _inflight: Dictionary = {}
var _resources: Dictionary = {}
var _prepared_bytes: int = 0
var _last_result: Dictionary = {}
var _high_water_requests: int = 0
var _shutting_down: bool = false

func _ready() -> void:
	set_process(true)

func request_environment(source: Variant) -> int:
	_generation += 1
	var ticket: int = _generation
	_desired = {}
	var parsed: Dictionary = Guard.parse_source(source)
	if not parsed.ok:
		environment_failed.emit(ticket, parsed.errors)
		return ticket
	if not is_instance_valid(renderer) or not renderer.has_method("load_manifest"):
		environment_failed.emit(ticket, ["Environment streamer has no LayeredEnvironment renderer."])
		return ticket
	var missing: Array[String] = []
	for path in Guard.texture_paths(parsed.manifest):
		if not ResourceLoader.exists(path):
			missing.append("Texture is unavailable or not imported: %s." % path)
	if not missing.is_empty():
		environment_failed.emit(ticket, missing)
		return ticket
	_desired = {"ticket": ticket, "manifest": parsed.manifest}
	set_process(true)
	return ticket

func cancel_pending() -> void:
	_generation += 1
	_desired = {}

func cancel_and_drain() -> void:
	## ResourceLoader has no cancellation API. Stop submitting work, then consume completed
	## outstanding jobs so they cannot retain a stale environment after this node is retired.
	cancel_pending()
	while not is_idle():
		await get_tree().process_frame

func is_idle() -> bool:
	return _desired.is_empty() and _active.is_empty() and _inflight.is_empty()

func get_status() -> Dictionary:
	return {
		"requested_ticket": _generation, "active_ticket": _active.get("ticket", -1),
		"active_environment_id": _active.get("manifest", {}).get("environment_id", ""),
		"queued_latest": not _desired.is_empty(), "inflight_texture_requests": _inflight.size(),
		"max_concurrent_requests": clampi(max_concurrent_requests, 1, 8),
		"high_water_requests": _high_water_requests, "prepared_textures": _resources.size(),
		"prepared_rgba8_estimate_bytes": _prepared_bytes,
		"submitted_textures": _active.get("cursor", 0),
		"total_textures": _active.get("paths", []).size(),
		"last_result": _last_result.duplicate(true), "idle": is_idle()
	}

func _process(_delta: float) -> void:
	if _shutting_down:
		return
	if _active.is_empty():
		if _desired.is_empty():
			return
		_begin_desired()
	_poll_inflight()
	if _active.is_empty():
		return
	var current: bool = int(_active.ticket) == _generation
	var errors: Array = _active.errors
	if current and errors.is_empty():
		_submit_jobs()
	var all_submitted: bool = int(_active.cursor) >= _active.paths.size()
	if _inflight.is_empty() and (not current or not errors.is_empty() or all_submitted):
		_finish_active(current)
	progress_changed.emit(get_status())

func _begin_desired() -> void:
	var desired: Dictionary = _desired
	_desired = {}
	_active = {
		"ticket": int(desired.ticket), "manifest": desired.manifest,
		"paths": Guard.texture_paths(desired.manifest), "cursor": 0,
		"errors": [], "started_us": Time.get_ticks_usec()
	}
	_resources.clear()
	_prepared_bytes = 0

func _submit_jobs() -> void:
	var limit: int = clampi(max_concurrent_requests, 1, 8)
	while _inflight.size() < limit and int(_active.cursor) < _active.paths.size():
		var path: String = _active.paths[int(_active.cursor)]
		_active.cursor = int(_active.cursor) + 1
		var error: Error = ResourceLoader.load_threaded_request(path, "Texture2D", false, ResourceLoader.CACHE_MODE_REUSE)
		if error != OK:
			# A resource may already have a request from another presentation component.
			var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
			if status not in [ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]:
				_active.errors.append("Threaded texture request failed (%s): %s." % [error, path])
				break
		_inflight[path] = true
		_high_water_requests = maxi(_high_water_requests, _inflight.size())

func _poll_inflight() -> void:
	for path in _inflight.keys():
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_inflight.erase(path)
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			if not _active.is_empty():
				_active.errors.append("Threaded texture load failed: %s." % path)
			continue
		# get() is nonblocking only after THREAD_LOAD_LOADED.
		var resource: Resource = ResourceLoader.load_threaded_get(path)
		if _active.is_empty() or int(_active.ticket) != _generation:
			continue
		var texture := resource as Texture2D
		if texture == null:
			_active.errors.append("Prepared resource is not a Texture2D: %s." % path)
			continue
		if texture.get_width() > Guard.MAX_TEXTURE_DIMENSION or texture.get_height() > Guard.MAX_TEXTURE_DIMENSION:
			_active.errors.append("Prepared texture exceeds the 8192-pixel dimension limit: %s." % path)
			continue
		_prepared_bytes += texture.get_width() * texture.get_height() * 4
		if _prepared_bytes > MAX_PREPARED_BYTES:
			_active.errors.append("Prepared texture estimate exceeded the 1536 MiB staging budget.")
			continue
		_resources[path] = texture

func _finish_active(current: bool) -> void:
	var completed: Dictionary = _active
	_active = {}
	if not current:
		_resources.clear()
		_prepared_bytes = 0
		request_cancelled.emit(int(completed.ticket))
		return
	if not completed.errors.is_empty():
		_resources.clear()
		_prepared_bytes = 0
		environment_failed.emit(int(completed.ticket), completed.errors)
		return
	if not is_instance_valid(renderer):
		_resources.clear()
		_prepared_bytes = 0
		environment_failed.emit(int(completed.ticket), ["Renderer was retired before environment publication."])
		return
	# The staging references keep textures warm until the compositor owns them.
	var result: Dictionary = renderer.load_manifest(completed.manifest)
	result["ticket"] = int(completed.ticket)
	result["prepare_and_publish_ms"] = float(Time.get_ticks_usec() - int(completed.started_us)) / 1000.0
	result["publication_kind"] = "main_thread_transaction_after_bounded_texture_preparation"
	_last_result = result.duplicate(true)
	_resources.clear()
	_prepared_bytes = 0
	if result.ok:
		environment_ready.emit(int(completed.ticket), str(completed.manifest.environment_id), result)
	else:
		environment_failed.emit(int(completed.ticket), result.errors)

func _exit_tree() -> void:
	_shutting_down = true
	# Fallback only: callers should await cancel_and_drain() before removal. Joining at
	# shutdown consumes at most eight outstanding loads; ordinary traversal never does this.
	for path in _inflight:
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status in [ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]:
			ResourceLoader.load_threaded_get(path)
	_inflight.clear()
	_resources.clear()
	_active.clear()
	_desired.clear()

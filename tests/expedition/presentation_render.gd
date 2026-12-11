extends SceneTree
## Actual cumulative application: command-only flight, docking, EVA and airlock.
## Software Vulkan is rendered functionality evidence, never owner GPU admission.
const App = preload("res://scenes/expedition/anchorage.tscn")
var app: Node
var images: Array = []
var failures: Array = []
var output: String = "user://expedition_render"
var start_us: int = 0
var short_run: bool = false

func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		if arg == "--departure-only":
			short_run = true
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("ES_EXPEDITION_RENDER=SKIP headless has no rendered pixels")
		quit(2)
		return
	start_us = Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	root.size = Vector2i(1920, 1080)
	app = App.instantiate()
	root.add_child(app)
	await _settle(3)
	await _capture("00-main-menu", "Actual cumulative application new/continue flow")
	app.test_control = true
	var started: Dictionary = app.start_new()
	if not started.get("ok", false):
		failures.append({"stage": "start", "receipt": started})
		_finish()
		return
	await _ticks(12)
	await _capture("01-departure", "Actual spacecraft, actor payload, initial constrained berth and layered scene")
	if short_run:
		_finish()
		return
	var physical: Node = app.physical
	var released: Dictionary = physical.toggle_dock()
	if not released.get("accepted", false):
		failures.append({"stage": "departure_release", "receipt": released})
		_finish()
		return
	physical.inject_input({"translation": Vector3.ZERO, "rotation": Vector3.ZERO})
	physical.set_guidance(true)
	var tick: int = Engine.get_physics_frames()
	var captured_approach: bool = false
	while not physical.ship.docked and Engine.get_physics_frames() - tick < 1800:
		await _ticks(1)
		if not captured_approach and physical.ship.global_position.z < -11.0:
			captured_approach = true
			await _capture("02-powered-approach", "Actual thruster-actuated 3D flight; all emitters follow completed physical actuator fractions")
	if not physical.ship.docked or physical.ship.global_position.z > -25.0:
		failures.append({"stage": "destination_docking", "position": str(physical.ship.global_position)})
		_finish()
		return
	await _ticks(20)
	await _capture("03-secured-berth", "Actual mechanical docking constraint at the station")
	var exit_receipt: Dictionary = physical.exit_ship()
	if not exit_receipt.get("accepted", false):
		failures.append({"stage": "disembark", "receipt": exit_receipt})
		_finish()
		return
	await _ticks(5)
	physical.toggle_tether()
	await _ticks(5)
	await _capture("04-exterior-tether", "Actual physical explorer after disembarkation with supplied tether endpoints")
	physical.actor.release_tether()
	if not await _fly_actor_to(physical.EXTERIOR_HATCH):
		failures.append({"stage": "EVA_airlock", "position": str(physical.actor_position_m())})
		_finish()
		return
	await _ticks(30)
	await _capture("05-airlock-exterior", "Physical EVA reached the registered entrance without scripted position changes")
	var transfer: Dictionary = physical.interact()
	if not transfer.get("accepted", false):
		failures.append({"stage": "airlock_request", "receipt": transfer})
		_finish()
		return
	await _ticks(12)
	if not physical.actor is RigidBody2D:
		failures.append({"stage": "airlock_commit", "events": physical.events})
	else:
		await _capture("06-maintenance-entry", "Actual generation-fenced 3D-to-2D transfer; physical explorer inside live habitat")
		app.field_panel.show()
		await _capture("07-field-work", "Actual nearby-action, inventory and inspection interface")
		app.field_panel.hide()
		app.diagnostics.show()
		await _capture("08-diagnostics", "Ordinary gameplay quality, physics and frame diagnostics remain accessible")
	_finish()

func _ticks(count: int) -> void:
	for index in range(count):
		await physics_frame
		await process_frame

func _settle(frames: int) -> void:
	for index in range(frames):
		await process_frame
		await RenderingServer.frame_post_draw

func _fly_actor_to(target: Vector3) -> bool:
	var physical: Node = app.physical
	for index in range(1800):
		var error: Vector3 = target - physical.actor_position_m()
		if error.length() < 0.18 and physical.actor.linear_velocity.length() < 0.35:
			physical.inject_input({"move": Vector3.ZERO, "brake": true})
			return true
		var desired: Vector3 = error.limit_length(1.6)
		var local: Vector3 = physical.actor.global_basis.transposed() * desired / float(physical.actor.session.profile.eva_speed_m_s)
		physical.inject_input({"move": local, "rotate": Vector3.ZERO})
		await _ticks(1)
	return false

func _capture(name_value: String, purpose: String) -> void:
	await _settle(4)
	var pixels: Image = root.get_texture().get_image()
	if pixels == null or pixels.is_empty():
		failures.append({"stage": name_value, "error": "missing viewport pixels"})
		return
	var path: String = output.path_join(name_value + ".png")
	var error: Error = pixels.save_png(path)
	if error != OK:
		failures.append({"stage": name_value, "error": error})
		return
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(pixels.get_data())
	var sample: Dictionary = {}
	for y in range(60, pixels.get_height() - 60, 31):
		for x in range(60, pixels.get_width() - 60, 31):
			sample[pixels.get_pixel(x, y).to_html(false)] = true
	images.append({"file": name_value + ".png", "purpose": purpose,
		"width": pixels.get_width(), "height": pixels.get_height(), "distinct_sampled_colours": sample.size(),
		"decoded_sha256": digest.finish().hex_encode(), "physical_tick": Engine.get_physics_frames(),
		"physical": app.physical.capture_state() if app.running else {},
		"presentation": app.presentation.snapshot() if app.running else {},
		"input_source": "actual application command API; no body pose edits"})
	print("ES_EXPEDITION_RENDER_CAPTURE ", path)
	_write_index()

func _write_index() -> void:
	var file := FileAccess.open(output.path_join("rendered-expedition.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"suite": "ES-004-cumulative-rendered-route", "captures": images, "failures": failures,
			"renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(),
			"display_server": DisplayServer.get_name(), "elapsed_s": float(Time.get_ticks_usec() - start_us) / 1000000.0,
			"software_renderer": true, "hardware_performance_accepted": false, "owner_acceptance": false}, "\t"))

func _finish() -> void:
	_write_index()
	print("ES_EXPEDITION_RENDER_RESULT ", JSON.stringify({"captures": images.size(), "failures": failures,
		"output": output, "renderer": RenderingServer.get_current_rendering_method(), "hardware_acceptance": false}))
	app.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

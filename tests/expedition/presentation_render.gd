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
var causal_checks: Array = []
var expected_pause: bool = false
var watchdog_failed: bool = false

func _process(_delta: float) -> bool:
	if app == null or not is_instance_valid(app) or not app.running or watchdog_failed:
		return false
	if paused and not expected_pause:
		watchdog_failed = true
		call_deferred("_watchdog_stop", "unexpected_application_pause")
	elif start_us > 0 and Time.get_ticks_usec() - start_us > 240000000:
		watchdog_failed = true
		call_deferred("_watchdog_stop", "rendered_route_wall_clock_limit")
	return false

func _watchdog_stop(reason: String) -> void:
	# Observe a blocked application; never resume a rejected authority interval
	# or mark a pending request successful to allow the walkthrough to continue.
	failures.append({"stage": reason, "tree_paused": paused, "habitat_paused": app.habitat.paused,
		"physical_tick": Engine.get_physics_frames(), "habitat_elapsed_s": app.habitat.elapsed_s,
		"pending_s": app.habitat.pending_s, "message": app.message_label.text,
		"view": app.presentation.snapshot(), "location": app.physical.location_snapshot()})
	_write_index()
	var pixels: Image = root.get_texture().get_image()
	if pixels != null and not pixels.is_empty():
		pixels.save_png(output.path_join("watchdog-application-state.png"))
	print("ES_EXPEDITION_RENDER_RESULT ", JSON.stringify({"captures": images.size(), "failures": failures, "output": output, "hardware_acceptance": false}))
	quit(1)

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
	await _check_occluded_silhouette()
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
		app.chart_panel.show()
		app._refresh_hud()
		await _capture("07b-survey-chart", "Actual body position, observed pressure and registered hatch states in the ordinary chart")
		app.chart_panel.hide()
		app.diagnostics.show()
		await _capture("08-diagnostics", "Ordinary gameplay quality, physics and frame diagnostics remain accessible")
		app.diagnostics.hide()
		var saved: Dictionary = app.save_game()
		if not saved.get("ok", false):
			failures.append({"stage": "manual_checkpoint", "receipt": saved})
		expected_pause = true
		app.set_paused(true)
		await _capture("09-paused-expedition", "Ordinary pause freezes physical and habitat authorities")
		app._open_checkpoints()
		await _capture("10-checkpoint-selection", "Ordinary committed checkpoint chooser and recovery entries")
		app.checkpoint_panel.hide()
		app.set_paused(false)
		expected_pause = false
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

func _check_occluded_silhouette() -> void:
	# Freeze the actual authority at the physically reached entrance. Only the
	# optional presentation overlay changes between these rendered controls.
	expected_pause = true
	app.set_paused(true)
	app.pause_panel.hide()
	var before_pose: Vector3 = app.physical.actor_position_m()
	var before_generation: int = app.physical.actor.generation
	var before_habitat_time: float = app.habitat.elapsed_s
	app.presentation.set_occlusion_assist(false)
	await _settle(2)
	var disabled: Image = root.get_texture().get_image()
	disabled.save_png(output.path_join("05a-occlusion-assist-off.png"))
	app.presentation.set_occlusion_assist(true)
	await _settle(2)
	var enabled: Image = root.get_texture().get_image()
	enabled.save_png(output.path_join("05b-occlusion-assist-on.png"))
	var view: Node = app.presentation
	var bounds := Rect2()
	var first: bool = true
	for x: float in [-0.65, 0.65]:
		for y: float in [-1.15, 1.15]:
			for z: float in [-0.55, 0.55]:
				var pixel: Vector2 = view.camera.unproject_position(view.actor.global_transform * Vector3(x, y, z))
				if first:
					bounds = Rect2(pixel, Vector2.ZERO)
					first = false
				else:
					bounds = bounds.expand(pixel)
	var changed: int = 0
	var sampled: int = 0
	for y in range(maxi(0, int(floor(bounds.position.y))), mini(enabled.get_height(), int(ceil(bounds.end.y)))):
		for x in range(maxi(0, int(floor(bounds.position.x))), mini(enabled.get_width(), int(ceil(bounds.end.x)))):
			var a: Color = disabled.get_pixel(x, y)
			var b: Color = enabled.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.025:
				changed += 1
			sampled += 1
	var unchanged: bool = app.physical.actor_position_m().is_equal_approx(before_pose) and app.physical.actor.generation == before_generation and is_equal_approx(app.habitat.elapsed_s, before_habitat_time)
	var result: Dictionary = {"kind": "actual_airlock_occlusion_assist", "pixels_changed_in_actor_bounds": changed, "pixels_sampled": sampled,
		"authority_unchanged": unchanged, "bounds_px": [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y],
		"off": "05a-occlusion-assist-off.png", "on": "05b-occlusion-assist-on.png",
		"physical_actor": app.physical.coordinator.snapshot(app.physical.PLAYER), "interpretation": "Optional sensor silhouette; original foreground depth remains intact"}
	causal_checks.append(result)
	if not unchanged:
		failures.append({"stage": "occlusion_control", "reason": "physical or habitat state changed during paused presentation comparison"})
	if changed < 20:
		failures.append({"stage": "occlusion_control", "reason": "No useful visible silhouette contribution at the actual occluded airlock", "result": result})
	app.set_paused(false)
	expected_pause = false
	_write_index()

func _source_hashes() -> Dictionary:
	var paths: Array[String] = ["res://scenes/expedition/anchorage.gd", "res://scenes/expedition/chart.gd", "res://scenes/expedition/soundscape.gd", "res://physics/expedition/expedition_physics.gd", "res://gameplay/expedition/expedition_bridge.gd",
		"res://presentation/expedition/expedition_view.gd", "res://presentation/expedition/registration.gd", "res://presentation/expedition/expedition_ship.gd",
		"res://presentation/expedition/registered_props.gd", "res://tests/expedition/presentation_render.gd"]
	var result: Dictionary = {}
	for path: String in paths:
		var script: Script = load(path)
		result[path] = script.source_code.sha256_text() if script != null else "unavailable"
	var shader: Shader = load("res://presentation/expedition/occluded_silhouette.gdshader")
	result["res://presentation/expedition/occluded_silhouette.gdshader"] = shader.code.sha256_text()
	var deck_shader: Shader = load("res://presentation/expedition/deck_metal.gdshader")
	result["res://presentation/expedition/deck_metal.gdshader"] = deck_shader.code.sha256_text()
	return result

func _write_index() -> void:
	var file := FileAccess.open(output.path_join("rendered-expedition.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"suite": "ES-004-cumulative-rendered-route", "captures": images, "failures": failures,
			"causal_checks": causal_checks, "loaded_source_sha256": _source_hashes(), "engine_version": Engine.get_version_info(),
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

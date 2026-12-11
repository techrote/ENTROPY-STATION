extends SceneTree
## Effects-enabled crane pose evidence and independently queried carrier attachment points.
const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
var output: String = "out/es006-machinery/pose-render"
var checks: Array[Dictionary] = []
var captures: Array[Dictionary] = []
func _initialize() -> void:
	call_deferred("_run")
func _check(ok: bool, name_value: String, value: Variant = null) -> void:
	checks.append({"passed": ok, "name": name_value, "detail": value})
	if not ok:
		push_error("MACHINERY006 POSE: " + name_value)
func _capture(stage: Node, name_value: String) -> Image:
	for i in 5:
		await process_frame
		await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = output.path_join(name_value + ".png")
	_check(image.save_png(path) == OK, "pose capture: " + name_value)
	captures.append({"name": name_value, "path": path, "sha256": FileAccess.get_sha256(path), "state": stage.fixture.get_state("white_keel_crane")})
	return image
func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.substr(9)
	DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() == "headless":
		push_error("Rendered display required for pose evidence.")
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	var stage = Scene.instantiate()
	root.add_child(stage)
	await process_frame
	_check(stage.ready_ok and stage.load_environment_index(2), "actual White Keel location loads")
	if not stage.ready_ok:
		quit(1)
		return
	stage.set_presentation_visible(false)
	stage.set_paused(true)
	stage.spatial.set_camera_follow(false)
	stage.set_quality("balanced")
	stage.set_effects_enabled(true)
	stage.set_debug_view("lit")
	var base_texture: Texture2D = load("res://content/environments_006/white_keel_yard/crane_base.png")
	var base_pixels: Image = base_texture.get_image()
	if base_pixels.is_compressed():
		base_pixels.decompress()
	for witness: Vector2i in [Vector2i(280, 790), Vector2i(276, 803), Vector2i(277, 777)]:
		_check(base_pixels.get_pixelv(witness).a > 0.99, "fixed cylinder mounting point has opaque source support", [witness.x, witness.y])
	var deployed_on: Image
	var deployed_off: Image
	for fraction: float in [0.0, 0.5, 1.0]:
		var requested: Dictionary = stage.request_machine_command("white_keel_crane", "set_position", fraction)
		_check(requested.ok and stage.last_command.accepted, "pose command accepted at %.1f" % fraction)
		for i in 240:
			stage.fixture.advance(1.0 / 60.0)
		stage.machinery.apply_interpolation(1.0)
		var base: Dictionary = stage.machinery.get_registered_point("white_keel_crane", "crane_base", [280, 790])
		var rod_base: Dictionary = stage.machinery.get_registered_point("white_keel_crane", "crane_cylinder", [280, 790])
		var joint: Dictionary = stage.machinery.get_registered_point("white_keel_crane", "crane_outer_boom", [371, 704])
		var rod_end: Dictionary = stage.machinery.get_registered_point("white_keel_crane", "crane_cylinder", [371, 704])
		var root_pivot: Dictionary = stage.machinery.get_registered_point("white_keel_crane", "crane_inner_boom", [237, 803])
		var fixed_pivot: Dictionary = stage.machinery.get_registered_point("white_keel_crane", "crane_base", [237, 803])
		_check(_distance(base.art_position_m, rod_base.art_position_m) < 0.0001, "rod base remains attached through actual mesh transform", fraction)
		_check(_distance(joint.art_position_m, rod_end.art_position_m) < 0.0001, "rod end follows outer bracket through actual mesh transform", fraction)
		_check(_distance(root_pivot.art_position_m, fixed_pivot.art_position_m) < 0.0001, "root hinge remains fixed through pose", fraction)
		var pose_image: Image = await _capture(stage, "white_keel_pose_%d_effects_on" % int(fraction * 100))
		if fraction == 0.0:
			deployed_on = pose_image
			stage.set_effects_enabled(false)
			deployed_off = await _capture(stage, "white_keel_deployed_shadows_off")
			stage.set_effects_enabled(true)
	var on: Image = await _capture(stage, "white_keel_shadows_on")
	stage.set_effects_enabled(false)
	var off: Image = await _capture(stage, "white_keel_shadows_off")
	var changed: int = 0
	for y in range(680, 1080, 2):
		for x in range(0, 850, 2):
			var a: Color = on.get_pixel(x, y)
			var b: Color = off.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.025:
				changed += 1
	_check(changed > 20, "pose-coupled authored shadow produces actual rendered coverage", changed)
	var changed_shadow: int = 0
	var stable_samples: int = 0
	for y in range(680, 1080, 2):
		for x in range(0, 850, 2):
			# Only compare ground pixels unchanged when effects are off. This
			# excludes the moving crane's own visible pixels from shadow evidence.
			var before_ground: Color = deployed_off.get_pixel(x, y)
			var after_ground: Color = off.get_pixel(x, y)
			if _rgb_difference(before_ground, after_ground) > 0.005:
				continue
			stable_samples += 1
			var before_shadow: Color = deployed_on.get_pixel(x, y) - before_ground
			var after_shadow: Color = on.get_pixel(x, y) - after_ground
			if _rgb_difference(before_shadow, after_shadow) > 0.015:
				changed_shadow += 1
	_check(changed_shadow > 20, "shadow changes with pose over independently stable backing pixels", {"changed": changed_shadow, "stable_samples": stable_samples})
	var failed: int = 0
	for check: Dictionary in checks:
		if not check.passed:
			failed += 1
	var report: Dictionary = {"suite": "machinery006-pose-render", "checks": checks,
		"passed": checks.size() - failed, "failed": failed, "captures": captures,
		"device": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"render_evidence": true, "physical_solver_claim": false,
		"shadow_truth": "authored affine alpha projection tied to actual carrier pose; no calibrated 3D sun or physical cast-shadow claim"}
	var file := FileAccess.open(output.path_join("pose-render.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify({"suite": report.suite, "passed": report.passed, "failed": failed, "captures": captures.size()}))
	stage.queue_free()
	await process_frame
	quit(0 if failed == 0 else 1)
static func _distance(a: Array, b: Array) -> float:
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2]))

static func _rgb_difference(a: Color, b: Color) -> float:
	return maxf(absf(a.r-b.r), maxf(absf(a.g-b.g), absf(a.b-b.b)))

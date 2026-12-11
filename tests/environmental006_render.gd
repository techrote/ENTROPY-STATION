extends SceneTree
## Actual Forward+ pixel evidence of the integrated locations, controls and mechanisms.
const Scene = preload("res://scenes/laboratories/environmental_006/atlas.tscn")
const Telemetry = preload("res://presentation/telemetry/frame_telemetry.gd")
var checks: Array[Dictionary] = []
var captures: Array[Dictionary] = []
var output: String = "res://out/environmental006/rendered"
var only_location: String = ""

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, name_value: String, detail: Variant = null) -> void:
	checks.append({"passed": ok, "name": name_value, "detail": detail})
	print(("PASS " if ok else "FAIL ") + name_value)

func settle(frames: int = 3) -> void:
	for index in frames:
		await process_frame
		await RenderingServer.frame_post_draw

func capture(name_value: String) -> Image:
	await settle()
	var image := root.get_texture().get_image()
	var path: String = output.path_join(name_value + ".png")
	var saved: int = image.save_png(path)
	check(saved == OK, "PNG capture written: " + name_value)
	captures.append({"name": name_value, "path": path, "width": image.get_width(), "height": image.get_height(),
		"sha256": FileAccess.get_sha256(path) if saved == OK else ""})
	return image

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
		if argument.begins_with("--only-location="): only_location = argument.trim_prefix("--only-location=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	check(DisplayServer.get_name() != "headless", "Actual rendered display surface exists")
	if DisplayServer.get_name() == "headless":
		_finish()
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	var stage = Scene.instantiate()
	root.add_child(stage)
	await process_frame
	check(stage.ready_ok, "Integrated atlas is ready on the real rendering path", stage.last_error)
	if not stage.ready_ok:
		stage.queue_free()
		await process_frame
		_finish()
		return
	stage.set_presentation_visible(false)
	stage.set_effects_enabled(false)
	for index in stage.catalogue.size():
		if not only_location.is_empty() and str(stage.catalogue[index].id).trim_prefix("es:") != only_location: continue
		check(stage.load_environment_index(index), "Rendered location %d opens" % index, stage.last_error)
		await physics_frame
		await physics_frame
		stage.set_paused(true)
		stage.spatial.set_camera_follow(false)
		stage.machinery.set_camera_pan(stage.compositor.get_camera_pan())
		stage.set_quality("balanced")
		stage.set_debug_view("lit")
		var id: String = str(stage.current_entry.id).trim_prefix("es:")
		if id == "cartographers_wake":
			# The square insert is at the far-right source edge. Entrance-side
			# framing clips it even though the neighbouring ring remains visible.
			# Inspect the actual interaction where a player can reach its control.
			stage.set_paused(false)
			stage.spatial.set_camera_follow(true)
			stage.spatial.set_fixture_controls(Vector2.RIGHT)
			var approached: bool = false
			for frame in 900:
				await physics_frame
				var pose: Dictionary = stage.spatial.get_actor_pose()
				var position: Array = pose.position_art_m
				var pixel: Vector2 = stage.spatial.art_to_pixel(Vector3(position[0], position[1], position[2]))
				if pixel.x >= 1380.0:
					approached = true
					break
			stage.spatial.clear_fixture_controls()
			for frame in 3: await physics_frame
			stage.set_paused(true)
			stage.spatial.set_camera_follow(false)
			check(approached, "Cartographer native actor walks from entrance to reachable instrument control", stage.spatial.get_actor_pose())
			stage.machinery.set_camera_pan(stage.compositor.get_camera_pan())
		var before := await capture(id + "-before")
		var range_value: Vector2 = luminance_range(before)
		check(range_value.y - range_value.x > 0.18, id + " contains visible art, not a black/blank capture", [range_value.x, range_value.y])
		var machine: Dictionary = stage.machinery.get_package().mechanisms[0]
		var requested: Dictionary = stage.spatial.request_anchor("machine_control") if id == "cartographers_wake" else stage.request_machine_command(str(machine.id), str(machine.get("default_command", "toggle")))
		check(requested.ok and stage.last_command.get("accepted", false), id + " accepts its normal fixture interaction", stage.last_command)
		for tick in 240: stage.fixture.advance(1.0 / 60.0)
		stage.machinery.apply_interpolation(1.0)
		var after := await capture(id + "-after")
		var changed: Dictionary = compare_pixels(before, after)
		check(int(changed.changed_samples) >= 8, id + " machinery causes an actual rendered pixel change", changed)
		if id == "cartographers_wake":
			check(stage.fixture.get_state(str(machine.id)).insert_state == "smoked", "Cartographer normal interaction reaches smoked endpoint")
			for endpoint: String in ["opaque", "clear"]:
				var interaction: Dictionary = stage.spatial.request_anchor("machine_control")
				check(interaction.ok and stage.last_command.get("accepted", false), "Cartographer reachable control accepts " + endpoint)
				stage.machinery.apply_interpolation(1.0)
				var next_image: Image = await capture(id + "-" + endpoint)
				var difference: Dictionary = compare_pixels(after, next_image)
				check(stage.fixture.get_state(str(machine.id)).insert_state == endpoint and int(difference.changed_samples) >= 8, "Cartographer " + endpoint + " endpoint visibly changes the insert", difference)
				after = next_image
		stage.set_diagnostics_visible(true)
		await capture(id + "-geometry")
		stage.set_diagnostics_visible(false)
	# The shipped, reachable panel is rendered with the game still visible behind it.
	stage.load_environment_index(0)
	stage.set_paused(false)
	stage.set_presentation_visible(true)
	stage.set_lab_visible(true)
	await capture("laboratory-controls")
	stage.set_debug_view("alpha")
	await capture("neutral-alpha-inspection")
	check(stage.get_inspection_state().active, "Rendered map inspection uses neutral output")
	stage.set_debug_view("lit")
	stage.set_lab_visible(false)
	await capture("ordinary-exploration")
	check(not stage.get_inspection_state().active, "Ordinary exploration restores the requested display")
	stage.queue_free()
	await process_frame
	_finish()

func _finish() -> void:
	var failed: int = 0
	for item in checks:
		if not item.passed: failed += 1
	var receipt := {"schema_version": 1, "classification": "actual_forward_plus_rendered_pixels",
		"renderer": Telemetry.get_renderer_identity(), "checks": checks, "captures": captures,
		"passed": checks.size() - failed, "failed": failed,
		"status": "PASS" if failed == 0 else "FAIL", "owner_hardware_acceptance": false,
		"limits": ["Screenshots validate presentation; collision and machinery authority have separate native gates.",
			"A software adapter is not physical GPU acceptance or a target FPS measurement."]}
	var file := FileAccess.open(output.path_join("rendered.json"), FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(receipt, "\t") + "\n")
	else: failed += 1
	print("ES006_RENDER_RESULT=" + JSON.stringify({"passed": checks.size() - failed, "failed": failed, "captures": captures.size()}))
	quit(0 if failed == 0 else 1)

static func luminance_range(image: Image) -> Vector2:
	var low: float = 1.0
	var high: float = 0.0
	for y in range(30, image.get_height() - 30, 37):
		for x in range(30, image.get_width() - 30, 41):
			var pixel: Color = image.get_pixel(x, y)
			var luminance: float = 0.2126 * pixel.r + 0.7152 * pixel.g + 0.0722 * pixel.b
			low = minf(low, luminance)
			high = maxf(high, luminance)
	return Vector2(low, high)

static func compare_pixels(before: Image, after: Image) -> Dictionary:
	var changed: int = 0
	var sampled: int = 0
	var maximum: float = 0.0
	for y in range(0, mini(before.get_height(), after.get_height()), 4):
		for x in range(0, mini(before.get_width(), after.get_width()), 4):
			var a: Color = before.get_pixel(x, y)
			var b: Color = after.get_pixel(x, y)
			var difference: float = maxf(absf(a.r-b.r), maxf(absf(a.g-b.g), absf(a.b-b.b)))
			if difference > 0.025: changed += 1
			maximum = maxf(maximum, difference)
			sampled += 1
	return {"changed_samples": changed, "samples": sampled, "maximum_rgb_difference": maximum,
		"threshold": 0.025, "stride_px": 4, "static_scene": "fixture actor, camera, particles held fixed"}

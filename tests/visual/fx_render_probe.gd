extends SceneTree
## Rendered depth-occlusion probe. Requires a display/rendering driver, not --headless.
## Runs on hardware or software renderers, and labels which actually executed.

const FX = preload("res://presentation/fx/spatial_fx.gd")
const TELEMETRY = preload("res://presentation/telemetry/frame_telemetry.gd")
var _failures: Array[String] = []
var _checks: int = 0
var _output: String = "user://visual_benchmarks/fx_probe"
var _world: Node3D
var _camera: Camera3D
var _fx
var _environment: Environment

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("ES_FX_RENDER_PROBE=SKIPPED_NO_RENDERER")
		quit(2)
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			_output = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_output))
	root.size = Vector2i(960, 540)
	_world = Node3D.new()
	root.add_child(_world)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 6.0
	_camera.position = Vector3(0, 0, 12)
	_camera.near = 0.1
	_camera.far = 50
	_world.add_child(_camera)
	_camera.current = true
	var world_environment := WorldEnvironment.new()
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = Color(0.025, 0.035, 0.045)
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color(0.4, 0.5, 0.6)
	_environment.ambient_light_energy = 0.7
	_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world_environment.environment = _environment
	_world.add_child(world_environment)
	var blocker: MeshInstance3D = _make_cutout_bulkhead()
	_world.add_child(blocker)
	_fx = FX.new()
	_world.add_child(_fx)
	_fx.set_environment({
		"environment_id": "test:render_occlusion",
		"fx_regions": [{
			"id": "hologram", "kind": "hologram", "position_m": [0, 0, 0],
			"extent_m": [4, 4, 0.1], "intensity": 1.0, "colour": [0.05, 0.9, 0.3]
		}]
	})
	await _frames(8)
	_fx.set_enabled(false)
	await _frames(3)
	var baseline: Image = await _capture("01_baseline.png")
	_fx.set_enabled(true)
	await _frames(3)
	var behind: Image = await _capture("02_effect_behind.png")
	var left: Rect2i = _screen_rect(Vector2(-1.6, -1.6), Vector2(-0.2, 1.6), baseline.get_size())
	var right: Rect2i = _screen_rect(Vector2(0.2, -1.6), Vector2(1.6, 1.6), baseline.get_size())
	var hidden_difference: float = _mean_difference(baseline, behind, left)
	var open_difference: float = _mean_difference(baseline, behind, right)
	_check(hidden_difference < 0.003, "foreground cutout opaque half occludes rear hologram")
	_check(open_difference > 0.001, "transparent cutout half reveals rear hologram")
	_fx.get_region_nodes()["hologram"].position.z = 2.0
	await _frames(3)
	var front: Image = await _capture("03_effect_in_front.png")
	var front_difference: float = _mean_difference(baseline, front, left)
	_check(front_difference > 0.001, "front hologram appears ahead of bulkhead")
	blocker.queue_free()
	await _frames(1)
	var all_regions: Array = []
	for index: int in FX.KINDS.size():
		var x: float = float(index % 6) * 1.55 - 3.9
		var y: float = 1.3 if index < 6 else -1.2
		all_regions.append({
			"id": "kind_%02d" % index, "kind": FX.KINDS[index],
			"position_m": [x, y, -0.4], "extent_m": [1.1, 1.0, 0.8],
			"direction_xyz": [0, 1, 0], "intensity": 0.8
		})
	_fx.set_environment({"environment_id": "test:all_spatial_fx", "fx_regions": all_regions})
	_environment.volumetric_fog_enabled = true
	_environment.volumetric_fog_density = 0.0
	_environment.volumetric_fog_length = 24.0
	_environment.glow_enabled = true
	await _frames(100)
	await _capture("04_all_effects.png")
	var report: Dictionary = {
		"schema_version": 1, "test": "fx_render_probe", "checks": _checks,
		"failures": _failures, "renderer": TELEMETRY.get_renderer_identity(),
		"mean_viewport_rgb_difference": {
			"behind_opaque_half": hidden_difference, "behind_open_half": open_difference,
			"in_front_of_opaque_half": front_difference
		},
		"capture_geometry": {"image_size": [baseline.get_width(), baseline.get_height()],
			"logical_viewport_size": [root.get_visible_rect().size.x, root.get_visible_rect().size.y],
			"left_sample_rect": [left.position.x, left.position.y, left.size.x, left.size.y],
			"right_sample_rect": [right.position.x, right.position.y, right.size.x, right.size.y]},
		"fx_statistics": _fx.get_statistics(),
		"hardware_performance_acceptance": "NOT_MEASURED_BY_THIS_PROBE",
		"scope": "Real cutout/depth ordering with rendered hologram; all FX materials exercised in gallery."
	}
	var file := FileAccess.open(_output.path_join("fx_render_report.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t", true, true))
		file.close()
	else:
		_failures.append("cannot write report")
	print("ES_FX_RENDER_REPORT=" + JSON.stringify(report))
	quit(0 if _failures.is_empty() else 1)

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(label)
		push_error(label)

func _frames(count: int) -> void:
	for index: int in count:
		await process_frame
		await RenderingServer.frame_post_draw

func _capture(filename: String) -> Image:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var error: Error = image.save_png(_output.path_join(filename))
	_check(error == OK, "write rendered frame " + filename)
	return image

func _screen_rect(a: Vector2, b: Vector2, image_size: Vector2i) -> Rect2i:
	var p0: Vector2 = _camera.unproject_position(Vector3(a.x, a.y, 1.0))
	var p1: Vector2 = _camera.unproject_position(Vector3(b.x, b.y, 1.0))
	# Canvas stretch can make camera coordinates logical pixels while readback uses
	# physical pixels. Never sample a 960x540 image with unscaled 1920x1080 points.
	var logical_size: Vector2 = root.get_visible_rect().size
	var pixel_scale: Vector2 = Vector2(image_size) / logical_size
	p0 *= pixel_scale
	p1 *= pixel_scale
	return Rect2i(Vector2i(p0.min(p1)), Vector2i((p1 - p0).abs())).grow(-2)

func _mean_difference(a: Image, b: Image, area: Rect2i) -> float:
	var total: float = 0.0
	var count: int = 0
	var clipped: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	for y: int in range(clipped.position.y, clipped.end.y):
		for x: int in range(clipped.position.x, clipped.end.x):
			var ca: Color = a.get_pixel(x, y)
			var cb: Color = b.get_pixel(x, y)
			total += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			count += 1
	return total / float(maxi(count, 1))

func _make_cutout_bulkhead() -> MeshInstance3D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.65, 0.08, 0.02, 0.0))
	for y: int in 64:
		for x: int in 32:
			image.set_pixel(x, y, Color(0.65, 0.08, 0.02, 1.0))
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var quad := QuadMesh.new()
	quad.size = Vector2(4, 4)
	quad.material = material
	var result := MeshInstance3D.new()
	result.name = "AuthoredCutoutBulkhead"
	result.mesh = quad
	result.position.z = 1.0
	return result

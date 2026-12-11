extends SceneTree
## Rendered shader evidence: fixed coverage and a moving backing. One small diagnostic
## viewport; ordinary machinery uses no additional full-resolution viewports.

const Presenter = preload("res://presentation/machinery_006/machinery_presenter.gd")
var checks: int = 0
var failures: int = 0
var output: String = "out/es006-machinery/render"
var _viewport: SubViewport
var _camera: Camera3D
var _presenter: Node3D
var _backing: MeshInstance3D
var _material: StandardMaterial3D
var _serial: int = 0
var observations: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("MACHINERY006 RENDER: " + message)

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.substr(9)
	DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() == "headless":
		push_error("A rendered display is required; headless is not image evidence.")
		quit(2)
		return
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(128, 128)
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	root.add_child(_viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.BLACK
	environment.ambient_light_energy = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.glow_enabled = false
	environment.fog_enabled = false
	var world := WorldEnvironment.new()
	world.environment = environment
	_viewport.add_child(world)
	_camera = Camera3D.new()
	_camera.position = Vector3(0, 0, 10)
	_camera.set_orthogonal(2.0, 0.1, 50)
	_viewport.add_child(_camera)
	_camera.current = true
	_backing = MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2(4, 4)
	_backing.mesh = plane
	_backing.position.z = -1
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = Color.BLACK
	_backing.material_override = _material
	_viewport.add_child(_backing)
	_presenter = Presenter.new()
	_presenter.automatic_interpolation = false
	_viewport.add_child(_presenter)
	var manifest: Dictionary = {"environment_id": "render_fixture", "projection": "side", "extent_m": [2, 2],
		"camera": {"position_m": [0, 0, 10], "target_m": [0, 0, 0], "up_xyz": [0, 1, 0]}}
	var colour: Dictionary = _component("colour", "colour", "dry")
	colour.field = "frost_fraction"
	colour.alternate_albedo = "res://tests/machinery006_fixtures/frost.png"
	var package: Dictionary = _package(colour)
	var result: Dictionary = _presenter.load_package(package, manifest)
	_check(result.ok, "fixed-coverage render package loads")
	if not result.ok:
		print(result)
		quit(1)
		return
	_presenter.visible = false
	var black: Color = await _capture("reference_black", Color.BLACK)
	var white: Color = await _capture("reference_white", Color.WHITE)
	_presenter.visible = true
	var dry_black := Color.BLACK
	var frost_black := Color.BLACK
	var middle_black := Color.BLACK
	for amount: float in [0.0, 0.5, 1.0]:
		_presenter.apply_snapshot("probe", _snapshot({"frost_fraction": amount, "installed": true}))
		_presenter.apply_interpolation(1.0)
		var low: Color = await _capture("colour_%d_black" % int(amount * 100), Color.BLACK)
		var high: Color = await _capture("colour_%d_white" % int(amount * 100), Color.WHITE)
		var response: Vector3 = _response(low, high, black, white)
		var observed_uncovered: float = (response.x + response.y + response.z) / 3.0
		_check(absf(observed_uncovered - 3.0 / 255.0) < 0.018, "single-composite alpha stays near252/255 at material fraction %.2f" % amount)
		observations.append({"material_fraction": amount, "uncovered_backdrop_response": observed_uncovered,
			"expected_uncovered": 3.0 / 255.0, "naive_two_half_opacity_uncovered": 0.2559})
		if amount == 0.0:
			dry_black = low
		elif amount == 1.0:
			frost_black = low
		else:
			middle_black = low
	var linear_middle: Color = middle_black.srgb_to_linear()
	var expected: Color = dry_black.srgb_to_linear().lerp(frost_black.srgb_to_linear(), 0.5)
	var colour_error: float = maxf(absf(linear_middle.r - expected.r), maxf(absf(linear_middle.g - expected.g), absf(linear_middle.b - expected.b)))
	_check(colour_error < 0.012, "midpoint RGB matches linear-light endpoint interpolation")
	var insert: Dictionary = _component("insert", "pose", "clear")
	insert.field = "insert_state"
	insert.states = {"clear": "res://tests/machinery006_fixtures/clear.png", "smoked": "res://tests/machinery006_fixtures/smoked.png", "absent": "res://tests/machinery006_fixtures/absent.png"}
	_check(_presenter.load_package(_package(insert), manifest).ok, "transparent insert package loads")
	for entry: Array in [["clear", 32], ["smoked", 128], ["absent", 0]]:
		_presenter.apply_snapshot("probe", _snapshot({"insert_state": entry[0], "installed": true}))
		var low: Color = await _capture("insert_%s_backing_left" % entry[0], Color.BLACK)
		# Translate a white plate into the sample's ray. The foreground is unchanged;
		# this tests a genuinely changing object behind the insert, not baked brightness.
		_material.albedo_color = Color.WHITE
		_backing.position.x = 4
		await _frames(3)
		_backing.position.x = 0
		var high: Color = await _capture("insert_%s_backing_right" % entry[0], Color.WHITE)
		var response: Vector3 = _response(low, high, black, white)
		var measured: float = (response.x + response.y + response.z) / 3.0
		var expected_response: float = 1.0 - float(entry[1]) / 255.0
		_check(absf(measured - expected_response) < 0.02, "moving backdrop reaches RGBA %s insert at declared digital coverage" % entry[0])
		observations.append({"insert_state": entry[0], "linear_backdrop_response": measured, "expected_digital_response": expected_response})
	_check(_presenter.set_debug_view("alpha"), "alpha inspection reaches state shader")
	var alpha_pixel: Color = await _capture("alpha_inspection", Color.BLACK)
	var report: Dictionary = {"suite": "machinery006-render", "checks": checks, "failures": failures,
		"observations": observations, "linear_midpoint_error": colour_error,
		"device": RenderingServer.get_video_adapter_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"display": DisplayServer.get_name(), "engine": Engine.get_version_info(),
		"image_size_px": [128, 128], "render_evidence": true, "hardware_performance_claim": false,
		"optics_claim": "digital RGBA compositing only; no physical transmission or refraction measurement",
		"alpha_inspection_sample": [alpha_pixel.r, alpha_pixel.g, alpha_pixel.b, alpha_pixel.a]}
	var file := FileAccess.open(output.path_join("measurements.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify(report))
	_viewport.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

func _component(id: String, motion: String, texture: String) -> Dictionary:
	return {"id": id, "motion": motion, "albedo": "res://tests/machinery006_fixtures/%s.png" % texture,
		"dimensions_px": [64, 64], "extent_m": [2, 2], "depth_m": 0, "parallax": 1.0,
		"alpha_mode": "blend", "lit": false}

func _package(component: Dictionary) -> Dictionary:
	return {"schema_version": 1, "environment_id": "render_fixture", "mechanisms": [{"id": "probe",
		"binding": {"entity_id": "fixture:probe", "sector_id": "fixture:render", "source_kind": "laboratory_fixture"},
		"commands": [], "components": [component]}]}

func _snapshot(state: Dictionary) -> Dictionary:
	_serial += 1
	return {"schema_version": 1, "entity_id": "fixture:probe", "sector_id": "fixture:render",
		"generation": 0, "tick": _serial, "sequence": _serial, "state": state}

func _capture(name: String, backing_color: Color) -> Color:
	_material.albedo_color = backing_color
	await _frames(4)
	var image: Image = _viewport.get_texture().get_image()
	_check(image != null and not image.is_empty(), "render target produced " + name)
	image.save_png(output.path_join(name + ".png"))
	return image.get_pixel(64, 64)

func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw

static func _response(low: Color, high: Color, black: Color, white: Color) -> Vector3:
	var a: Color = low.srgb_to_linear()
	var b: Color = high.srgb_to_linear()
	var zero: Color = black.srgb_to_linear()
	var one: Color = white.srgb_to_linear()
	return Vector3((b.r - a.r) / maxf(one.r - zero.r, 0.0001),
		(b.g - a.g) / maxf(one.g - zero.g, 0.0001), (b.b - a.b) / maxf(one.b - zero.b, 0.0001))

extends SceneTree
## Real rendered evidence that source-locked plates occlude live geometry.
const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const Telemetry = preload("res://presentation/telemetry/frame_telemetry.gd")
var output: String = "out/es006-assets/occlusion"
var checks: Array[Dictionary] = []
var observations: Array[Dictionary] = []
var stage: Node3D
var camera: Camera3D
var compositor: Node3D
var marker: MeshInstance3D

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String, details: Variant = null) -> void:
	checks.append({"passed": ok, "name": label, "details": details})
	print(("PASS " if ok else "FAIL ") + label)

func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output = argument.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	check(DisplayServer.get_name() != "headless", "Rendered display exists")
	if DisplayServer.get_name() == "headless":
		_finish()
		return
	root.size = Vector2i(512, 512)
	root.content_scale_size = Vector2i(512, 512)
	stage = Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_energy = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.glow_enabled = false
	world.environment = environment
	stage.add_child(world)
	camera = Camera3D.new()
	camera.set_orthogonal(2.0, 0.05, 100.0)
	camera.current = true
	stage.add_child(camera)
	compositor = LayeredRenderer.new()
	stage.add_child(compositor)
	marker = MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.24, 0.24)
	marker.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.0, 1.0, 1.0)
	marker.material_override = material
	stage.add_child(marker)
	var locations := {
		"low_bell_bunks": [Vector2i(951, 260), Vector2i(800, 700)],
		"inversion_clinic": [Vector2i(42, 800), Vector2i(800, 600)],
		"white_keel_yard": [Vector2i(1279, 532), Vector2i(900, 600)],
		"brine_conservatory": [Vector2i(1400, 930), Vector2i(800, 600)],
		"cartographers_wake": [Vector2i(180, 600), Vector2i(800, 500)]}
	for key: String in locations:
		var prefix: String = "res://content/environments_006/" + key + "/"
		var loaded: Dictionary = compositor.load_manifest(prefix + "environment.json")
		check(bool(loaded.get("ok", false)), key + " loads", loaded.get("errors", []))
		if not bool(loaded.get("ok", false)): continue
		var manifest: Dictionary = compositor.get_manifest()
		var alpha_image := Image.load_from_file(prefix + "near_occluder.png")
		var witness: Vector2i = _opaque_witness(alpha_image, locations[key][0])
		check(witness.x >= 0, key + " has an independently selected opaque witness", [witness.x, witness.y])
		if witness.x < 0: continue
		var extent := Vector2(float(manifest.extent_m[0]), float(manifest.extent_m[1]))
		var dimensions := Vector2(alpha_image.get_width(), alpha_image.get_height())
		var position: Vector2 = _to_art(Vector2(witness) + Vector2(0.5, 0.5), dimensions, extent)
		camera.position = Vector3(position.x, position.y, 32.0)
		marker.position = Vector3(position.x, position.y, -0.45)
		marker.visible = false
		var reference := await _capture(key + "_opaque_reference")
		marker.visible = true
		var behind := await _capture(key + "_live_quad_behind")
		marker.position.z = 0.5
		var ahead := await _capture(key + "_live_quad_ahead")
		var hidden_error: float = _difference(reference, behind)
		var visible_delta: float = _difference(reference, ahead)
		check(hidden_error < 0.025, key + " opaque source plate hides live geometry behind", hidden_error)
		check(visible_delta > 0.15, key + " same live geometry is visible in front", visible_delta)
		var opening: Vector2i = locations[key][1]
		check(alpha_image.get_pixelv(opening).a == 0.0, key + " independent opening is truly alpha zero")
		position = _to_art(Vector2(opening) + Vector2(0.5, 0.5), dimensions, extent)
		camera.position = Vector3(position.x, position.y, 32.0)
		marker.position = Vector3(position.x, position.y, -0.45)
		marker.visible = false
		var hole_reference := await _capture(key + "_opening_reference")
		marker.visible = true
		var hole_live := await _capture(key + "_opening_live_geometry")
		var opening_delta: float = _difference(hole_reference, hole_live)
		check(opening_delta > 0.15, key + " transparent opening reveals live geometry", opening_delta)
		observations.append({"environment_id": key, "source_witness_px": [witness.x, witness.y], "hidden_max_rgb_error": hidden_error, "front_max_rgb_change": visible_delta, "opening_max_rgb_change": opening_delta})
	stage.queue_free()
	await process_frame
	_finish()

func _capture(name_value: String) -> Color:
	for index in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(output.path_join(name_value + ".png"))
	return image.get_pixel(image.get_width() / 2, image.get_height() / 2)

static func _to_art(pixel: Vector2, dimensions: Vector2, extent: Vector2) -> Vector2:
	return Vector2((pixel.x / dimensions.x - 0.5) * extent.x, (0.5 - pixel.y / dimensions.y) * extent.y)

static func _opaque_witness(image: Image, target: Vector2i) -> Vector2i:
	for radius in range(0, 16):
		for y in range(maxi(0, target.y-radius), mini(image.get_height(), target.y+radius+1)):
			for x in range(maxi(0, target.x-radius), mini(image.get_width(), target.x+radius+1)):
				if image.get_pixel(x,y).a >= 0.99: return Vector2i(x,y)
	return Vector2i(-1,-1)

static func _difference(a: Color, b: Color) -> float:
	return maxf(absf(a.r-b.r), maxf(absf(a.g-b.g), absf(a.b-b.b)))

func _finish() -> void:
	var failed: int = 0
	for item: Dictionary in checks:
		if not bool(item.passed): failed += 1
	var receipt := {"schema_version":1,"classification":"actual_forward_plus_stationary_occlusion_pixels","renderer":Telemetry.get_renderer_identity(),"passed":checks.size()-failed,"failed":failed,"checks":checks,"observations":observations,"limits":["Live quad probes verify graphical depth interleaving, not physical collision.","Source-locked foreground cannot be independently offset until hidden backing is authored.","Software rendering is not owner GPU performance qualification."]}
	var file := FileAccess.open(output.path_join("occlusion.json"),FileAccess.WRITE)
	if file != null:file.store_string(JSON.stringify(receipt,"\t")+"\n")
	else:failed += 1
	print("ES006_SOURCE_OCCLUSION="+JSON.stringify({"passed":checks.size()-failed,"failed":failed}))
	quit(0 if failed==0 else 1)

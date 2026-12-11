extends SceneTree
## Small, precise rendered witnesses. Run with a real display backend (Xvfb is acceptable
## for software correctness, never for the TITAN RTX performance acceptance).

const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const ShadowProxies = preload("res://presentation/layered/shadow_proxy_set.gd")
const HybridActor = preload("res://presentation/layered/hybrid_actor_presenter.gd")
const BASE := "res://tests/visual/compositor-"
var checks: int = 0
var failures: int = 0
var receipts: Array[Dictionary] = []
var samples: Dictionary = {}
var output_dir: String
var compositor: Node3D
var camera: Camera3D
var world: Node3D
var actors: Node3D
var light: OmniLight3D

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String, observed: Variant = null) -> void:
	checks += 1
	receipts.append({"check": message, "pass": condition, "observed": observed})
	if not condition:
		failures += 1
		push_error("RENDER WITNESS: " + message)

func _layer(id: String, image: String, depth: float, alpha: String = "opaque") -> Dictionary:
	return {"id": id, "depth_m": depth, "order": 0, "albedo": BASE + image + ".svg",
		"alpha_mode": alpha, "parallax": 1.0, "dimensions_px": [64, 64], "lit": false}

func _pack(id: String, layers: Array) -> Dictionary:
	return {"schema_version": 2, "environment_id": id, "projection": "side",
		"extent_m": [8, 4.5], "anchors": [], "colliders": [], "layers": layers,
		"camera": {"position_m": [0, 0, 12], "target_m": [0, 0, 0], "vertical_size_m": 4.5, "near_m": 0.1, "far_m": 40}}

func _frames(count: int = 4) -> void:
	for index in count:
		await process_frame
	await RenderingServer.frame_post_draw

func _capture(name: String) -> Image:
	await _frames()
	var image: Image = root.get_texture().get_image()
	_check(image != null and not image.is_empty(), "nonempty rendered capture " + name)
	if image != null and not image.is_empty():
		var error := image.save_png(output_dir.path_join(name + ".png"))
		_check(error == OK, "saved rendered capture " + name, error)
	return image

func _pixel(image: Image, point: Vector3) -> Color:
	var screen: Vector2 = camera.unproject_position(point)
	# Camera coordinates are in the logical viewport. Project canvas stretching may
	# keep that viewport at 1920x1080 while the captured window is 640x360. Sampling
	# screen directly would silently clamp unrelated pixels at the image edges.
	var viewport_rect: Rect2 = camera.get_viewport().get_visible_rect()
	var normalized: Vector2 = (screen - viewport_rect.position) / viewport_rect.size
	var pixel: Vector2 = normalized * Vector2(image.get_size())
	return image.get_pixel(clampi(int(pixel.x), 0, image.get_width() - 1), clampi(int(pixel.y), 0, image.get_height() - 1))

func _rgb(colour: Color) -> Array:
	return [colour.r, colour.g, colour.b, colour.a]

func _luminance(colour: Color) -> float:
	return colour.r * 0.2126 + colour.g * 0.7152 + colour.b * 0.0722

func _mean_difference(first: Image, second: Image) -> float:
	var difference: float = 0.0
	var count: int = 0
	for y in range(0, mini(first.get_height(), second.get_height()), 2):
		for x in range(0, mini(first.get_width(), second.get_width()), 2):
			var a: Color = first.get_pixel(x, y)
			var b: Color = second.get_pixel(x, y)
			difference += (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0
			count += 1
	return difference / float(maxi(count, 1))

func _box(position: Vector3, colour: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.7, 0.5, 0.25)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	actors.add_child(instance)

func _soft_effect(position: Vector3) -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.8, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 1.0, 0.0, 0.7)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	actors.add_child(instance)

func _sprite_actor(position: Vector3) -> void:
	var presenter := HybridActor.new()
	actors.add_child(presenter)
	_check(presenter.load_sprite({"albedo": BASE + "blue.svg", "lit": false}, Vector2(0.7, 0.5)).ok, "hybrid actor card loads")
	_check(presenter.set_representation("sprite"), "hybrid sprite representation activates")
	_check(presenter.submit_snapshot({
		"schema_version": 1, "entity_id": "witness:card:%s" % position.x,
		"sector_id": "witness:occlusion", "physics_domain": "2d", "generation": 0,
		"pose_m": {"position_xyz": [position.x, position.y, position.z], "quaternion_xyzw": [0, 0, 0, 1]}
	}, 0, 0).ok, "hybrid actor card consumes a completed shared pose")

func _run() -> void:
	output_dir = OS.get_environment("ES_VISUAL_EVIDENCE_DIR")
	if output_dir.is_empty():
		output_dir = ProjectSettings.globalize_path("user://compositor-evidence")
	DirAccess.make_dir_recursive_absolute(output_dir)
	if DisplayServer.get_name() == "headless":
		print(JSON.stringify({"suite": "compositor-render", "status": "SKIP", "reason": "A headless display has no rendered pixel evidence."}))
		quit(2)
		return
	root.size = Vector2i(640, 360)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_DISABLED
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	root.use_taa = false
	world = Node3D.new()
	root.add_child(world)
	var world_environment := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.BLACK
	environment.ambient_light_energy = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = 1.0
	environment.glow_enabled = false
	world_environment.environment = environment
	world.add_child(world_environment)
	compositor = LayeredRenderer.new()
	world.add_child(compositor)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	actors = Node3D.new()
	world.add_child(actors)
	light = OmniLight3D.new()
	light.omni_range = 30.0
	light.omni_attenuation = 1.0
	light.light_energy = 0.0
	world.add_child(light)

	var occlusion := _pack("witness:occlusion", [_layer("background", "green", 2), _layer("foreground", "red", -1, "cutout")])
	_check(compositor.load_manifest(occlusion).ok, "occlusion manifest loads")
	compositor.configure_camera(camera)
	_box(Vector3(-2, 0, 0), Color.BLUE)
	_box(Vector3(2, 0, 0), Color.BLUE)
	_box(Vector3(-2, 1, 2), Color.BLUE)
	_soft_effect(Vector3(-2, -1, 0))
	_soft_effect(Vector3(2, -1, 0))
	_sprite_actor(Vector3(-1, 1, 0))
	_sprite_actor(Vector3(1, 1, 0))
	var occluded := await _capture("01-cutout-actor-effects")
	samples["pixel_sampling"] = {
		"logical_viewport_px": [camera.get_viewport().get_visible_rect().size.x, camera.get_viewport().get_visible_rect().size.y],
		"capture_px": [occluded.get_width(), occluded.get_height()],
		"policy": "Camera logical coordinates normalized into actual captured image dimensions."
	}
	var behind: Color = _pixel(occluded, Vector3(-2, 0, 0))
	var open_actor: Color = _pixel(occluded, Vector3(2, 0, 0))
	var front_actor: Color = _pixel(occluded, Vector3(-2, 1, 2))
	var hidden_effect: Color = _pixel(occluded, Vector3(-2, -1, 0))
	var open_effect: Color = _pixel(occluded, Vector3(2, -1, 0))
	_check(behind.r > 0.8 and behind.b < 0.1, "foreground cutout occludes a live actor", _rgb(behind))
	_check(open_actor.b > 0.8 and open_actor.r < 0.1, "actor visible through transparent foreground area", _rgb(open_actor))
	_check(front_actor.b > 0.8 and front_actor.r < 0.1, "actor in front of bulkhead remains visible", _rgb(front_actor))
	_check(hidden_effect.r > 0.8 and hidden_effect.g < 0.1, "cutout bulkhead occludes transparent spatial effect", _rgb(hidden_effect))
	_check(open_effect.r > 0.4 and open_effect.g > 0.8 and open_effect.b < 0.1, "effect at same depth visible through aperture", _rgb(open_effect))
	var hidden_sprite: Color = _pixel(occluded, Vector3(-1, 1.25, 0))
	var open_sprite: Color = _pixel(occluded, Vector3(1, 1.25, 0))
	_check(hidden_sprite.r > 0.8 and hidden_sprite.b < 0.1, "foreground cutout occludes hybrid actor sprite", _rgb(hidden_sprite))
	_check(open_sprite.b > 0.8 and open_sprite.r < 0.1, "hybrid sprite appears through architectural aperture", _rgb(open_sprite))
	occlusion.layers[1].alpha_cutoff = 0.0
	_check(compositor.load_manifest(occlusion).ok, "zero cutoff comparison loads")
	await _frames()
	var zero_cutoff: Image = root.get_texture().get_image()
	var open_at_zero: Color = _pixel(zero_cutoff, Vector3(2, 0, 0))
	_check(open_at_zero.b > 0.8 and open_at_zero.r < 0.1, "fully transparent coverage stays empty at zero cutoff", _rgb(open_at_zero))
	actors.queue_free()
	await process_frame

	var blend := _pack("witness:straight-alpha", [_layer("background", "blue", 2), _layer("alpha", "alpha", -1, "blend")])
	_check(compositor.load_manifest(blend).ok, "straight-alpha comparison loads")
	var blended := await _capture("02-straight-alpha-blend")
	var clear: Color = _pixel(blended, Vector3(-3, 0, 0))
	var quarter: Color = _pixel(blended, Vector3(-1, 0, 0))
	var solid: Color = _pixel(blended, Vector3(3, 0, 0))
	_check(clear.b > 0.8 and clear.r < 0.1, "zero-alpha texels preserve background", _rgb(clear))
	_check(quarter.r > 0.3 and quarter.b > 0.6 and quarter.g < 0.08, "straight-alpha edge mixes red/blue without white or green halo", _rgb(quarter))
	_check(solid.r > 0.8 and solid.b < 0.1, "opaque core of blended source remains opaque", _rgb(solid))
	blend.layers[1].alpha_mode = "cutout"
	_check(compositor.load_manifest(blend).ok, "cutout comparison loads")
	var cutout := await _capture("03-alpha-cutout-comparison")
	var cut_quarter: Color = _pixel(cutout, Vector3(-1, 0, 0))
	_check(cut_quarter.b > 0.8 and cut_quarter.r < 0.1, "coverage mode intentionally discards subthreshold edge", _rgb(cut_quarter))

	var surface := _layer("surface", "gray", 0)
	surface.lit = true
	surface.maps = {"normal": BASE + "normal.svg", "emissive": BASE + "emissive.svg"}
	surface.normal_space = "camera_opengl"
	surface.emission_strength = 0.0
	var relight := _pack("witness:relighting", [surface])
	_check(compositor.load_manifest(relight).ok, "normal/emissive surface loads")
	light.light_energy = 4.0
	light.position = Vector3(6, 0, 3)
	var right_light := await _capture("04-normal-light-right")
	light.position = Vector3(-6, 0, 3)
	var left_light := await _capture("05-normal-light-left")
	var left_with_right: float = _luminance(_pixel(right_light, Vector3(-2, 0, 0)))
	var left_with_left: float = _luminance(_pixel(left_light, Vector3(-2, 0, 0)))
	var right_with_right: float = _luminance(_pixel(right_light, Vector3(2, 0, 0)))
	var right_with_left: float = _luminance(_pixel(left_light, Vector3(2, 0, 0)))
	_check(left_with_right > left_with_left + 0.08, "authored +X normals respond to right-side light", [left_with_right, left_with_left])
	_check(right_with_left > right_with_right + 0.08, "authored -X normals respond to left-side light", [right_with_left, right_with_right])
	light.light_energy = 0.0
	compositor.set_debug_view("albedo")
	var albedo := await _capture("06-srgb-colour-space")
	var gray: Color = _pixel(albedo, Vector3(-2, 0, 0))
	_check(absf(gray.r - 128.0 / 255.0) < 0.09, "sRGB colour artwork round-trips through linear shading", _rgb(gray))
	compositor.set_debug_view("normal")
	var normal_preview := await _capture("07-linear-normal-data")
	var normal_pixel: Color = _pixel(normal_preview, Vector3(-2, 0, 0))
	_check(absf(normal_pixel.r - 218.0 / 255.0) < 0.09 and absf(normal_pixel.g - 128.0 / 255.0) < 0.09, "normal data sampled without sRGB decoding", _rgb(normal_pixel))
	compositor.set_debug_view("lit")
	var dark := await _capture("08-emission-off")
	surface.emission_strength = 2.0
	relight.layers = [surface]
	_check(compositor.load_manifest(relight).ok, "emissive calibration reloads")
	var emitted := await _capture("09-hdr-emission-on")
	var emission_off: Color = _pixel(dark, Vector3(0, 0, 0))
	var emission_on: Color = _pixel(emitted, Vector3(0, 0, 0))
	_check(_luminance(emission_on) > _luminance(emission_off) + 0.3, "emissive channel illuminates pixels with all lights off", [_rgb(emission_off), _rgb(emission_on)])

	var reconstruction := _layer("ramp", "grid", 0, "opaque")
	reconstruction.maps = {"depth": BASE + "depth.svg"}
	reconstruction.depth_encoding = {"mode": "linear_offset", "min_m": -1.0, "max_m": 1.0, "reference": "authored_geometry"}
	reconstruction.depth_subdivisions = 64
	var depth_pack := _pack("witness:depth-ramp", [reconstruction])
	depth_pack.projection = "perspective"
	_check(compositor.load_manifest(depth_pack).ok, "calibrated perspective ramp loads")
	compositor.set_camera_pan(Vector2(1.25, 0))
	compositor.set_depth_enabled(false)
	await _capture("10-plane-depth-disabled")
	compositor.set_depth_enabled(true)
	compositor.set_quality("full")
	await _capture("11-reconstructed-depth-enabled")
	_check(compositor.get_statistics().triangles > 2, "optional reconstruction uses bounded tessellated carriers", compositor.get_statistics().triangles)
	var camera_samples: Array = []
	for index in 24:
		compositor.set_camera_pan(Vector2(float(index) * 0.001, 0.0))
		camera_samples.append(camera.position.x)
	_check(absf(float(camera_samples[1]) - float(camera_samples[0]) - 0.001) < 0.000001, "rendered camera coordinate samples remain subpixel-continuous")
	samples["camera_positions_m"] = camera_samples
	var shadow_surface := _layer("wall", "gray", 2)
	shadow_surface.lit = true
	var shadow_pack := _pack("witness:shadow-proxy", [shadow_surface])
	_check(compositor.load_manifest(shadow_pack).ok, "shadow receiving artwork loads")
	compositor.set_depth_enabled(false)
	light.position = Vector3(0, 2, 4)
	light.light_energy = 3.0
	light.shadow_enabled = true
	light.shadow_bias = 0.03
	light.shadow_normal_bias = 0.05
	var unshadowed := await _capture("12-shadow-proxy-absent")
	var proxy_set := ShadowProxies.new()
	world.add_child(proxy_set)
	_check(proxy_set.load_proxies([{"id": "bulkhead", "shape": "box", "position_m": [0, 0, 1], "size_m": [1, 3, 0.3]}]).ok, "independently authored bulkhead shadow proxy stages")
	var shadowed := await _capture("13-shadow-proxy-present")
	var without_shadow: float = _luminance(_pixel(unshadowed, Vector3(0, 0, -2)))
	var with_shadow: float = _luminance(_pixel(shadowed, Vector3(0, 0, -2)))
	_check(without_shadow > with_shadow + 0.08, "proxy occludes light reaching pre-rendered architecture", [without_shadow, with_shadow])
	proxy_set.queue_free()
	light.shadow_enabled = false
	var oblique_surface := _layer("oblique", "gray", 0)
	oblique_surface.lit = true
	oblique_surface.maps = {"normal": BASE + "normal.svg"}
	oblique_surface.normal_space = "camera_opengl"
	var oblique_pack := _pack("witness:oblique-basis", [oblique_surface])
	oblique_pack.projection = "oblique"
	oblique_pack.camera.position_m = [3, 2, 12]
	_check(compositor.load_manifest(oblique_pack).ok, "true oblique source camera calibration loads")
	light.light_energy = 4.0
	light.position = compositor.art_to_sector(Vector3(6, 0, 3))
	var oblique_right := await _capture("14-oblique-normal-light-right")
	light.position = compositor.art_to_sector(Vector3(-6, 0, 3))
	var oblique_left := await _capture("15-oblique-normal-light-left")
	var sample_left: Vector3 = compositor.art_to_sector(Vector3(-2, 0, 0))
	var sample_right: Vector3 = compositor.art_to_sector(Vector3(2, 0, 0))
	var oblique_left_response := [_luminance(_pixel(oblique_right, sample_left)), _luminance(_pixel(oblique_left, sample_left))]
	var oblique_right_response := [_luminance(_pixel(oblique_right, sample_right)), _luminance(_pixel(oblique_left, sample_right))]
	_check(oblique_left_response[0] > oblique_left_response[1] + 0.08, "oblique camera +X normals preserve authored light direction", oblique_left_response)
	_check(oblique_right_response[1] > oblique_right_response[0] + 0.08, "oblique camera -X normals preserve authored light direction", oblique_right_response)
	var offset_ramp := reconstruction.duplicate(true)
	offset_ramp.offset_m = [1.5, 0.5]
	offset_ramp.extent_m = [4.0, 2.0]
	var offset_pack := _pack("witness:off-centre-depth", [offset_ramp])
	offset_pack.projection = "perspective"
	_check(compositor.load_manifest(offset_pack).ok, "off-centre perspective depth package loads")
	compositor.set_depth_enabled(false)
	var offset_flat := await _capture("16-offset-carrier-depth-disabled")
	compositor.set_depth_enabled(true)
	var offset_depth := await _capture("17-offset-carrier-depth-enabled")
	var registration_difference := _mean_difference(offset_flat, offset_depth)
	_check(registration_difference < 0.01, "off-centre reconstruction preserves the authored reference-camera image", registration_difference)
	samples["depth_registration_mean_rgb_difference"] = registration_difference
	var adapter: String = RenderingServer.get_video_adapter_name()
	var report := {
		"suite": "compositor-render", "checks": checks, "failures": failures,
		"engine": Engine.get_version_info(), "adapter": adapter,
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"display_driver": DisplayServer.get_name(),
		"measurement_kind": "rendered pixel correctness; not hardware performance acceptance",
		"viewport_px": [root.size.x, root.size.y],
		"receipts": receipts, "samples": samples,
		"depth_reconstruction_limit": "Tessellated camera-depth approximation; not exact per-pixel geometry or collision.",
		"transparent_limit": "Intersecting blended surfaces remain subject to object sorting."
	}
	var file := FileAccess.open(output_dir.path_join("compositor-render.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify(report))
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

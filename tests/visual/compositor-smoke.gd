extends SceneTree
## Functional/headless checks. These do not certify rendered pixels or hardware frame rate.

const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const Guard = preload("res://presentation/layered/manifest_guard.gd")
const ShadowProxies = preload("res://presentation/layered/shadow_proxy_set.gd")
const FIXTURE := "res://tests/visual/compositor-fixture.svg"
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("COMPOSITOR: " + message)

func _pack() -> Dictionary:
	return {
		"schema_version": 2, "environment_id": "test:compositor", "projection": "side",
		"extent_m": [16, 9], "anchors": [], "colliders": [],
		"camera": {"position_m": [0, 0, 20], "target_m": [0, 0, 0], "vertical_size_m": 9},
		"layers": [
			{"id": "foreground", "depth_m": -2.0, "order": 0, "albedo": FIXTURE, "alpha_mode": "cutout", "parallax": 1.2, "dimensions_px": [64, 64],
			 "maps": {"depth": FIXTURE, "normal": FIXTURE, "emissive": FIXTURE},
			 "depth_encoding": {"mode": "linear_offset", "min_m": -0.2, "max_m": 0.3, "reference": "authored_geometry"}, "depth_subdivisions": 64},
			{"id": "tie_b", "depth_m": 0.0, "order": 1, "albedo": FIXTURE, "alpha_mode": "blend", "parallax": 1.0},
			{"id": "back", "depth_m": 6.0, "order": 0, "albedo": FIXTURE, "alpha_mode": "opaque", "parallax": 0.2},
			{"id": "tie_a", "depth_m": 0.0, "order": 1, "albedo": FIXTURE, "alpha_mode": "cutout", "parallax": 1.0}
		]
	}

func _run() -> void:
	_check(Guard.safe_resource_path(FIXTURE, true), "valid project image path accepted")
	for bad in ["res://../escape.png", "res://art/../escape.png", "res://art/./x.png", "res://%2e%2e/x.png", "res://art\\x.png", "res://art//x.png", "res://.godot/x.png", "user://x.png", "/tmp/x.png", "https://x/x.png", "res://art/x.gd", "res://art/x.tscn", "res://art/x:bad.png", "res://art/\nx.png"]:
		_check(not Guard.safe_resource_path(bad, true), "unsafe path rejected: " + bad)
	_check(Guard.validate(_pack()).ok, "valid v2 pack accepted")
	var png_depth := _pack()
	png_depth.layers[0].maps.depth = "res://tests/visual/depth16.png"
	var png_receipt: Dictionary = Guard.validate(png_depth)
	_check(png_receipt.ok and "8 bits per channel" in str(png_receipt.warnings), "PNG depth precision boundary is explicit before import")
	_check(Guard.validate(JSON.parse_string(JSON.stringify(_pack()))).ok, "JSON numeric schema values accepted")
	_check(Guard.parse_source("res://tests/visual/compositor-valid.json").ok, "actual JSON manifest path parses")
	var colour_error := _pack()
	colour_error.layers[0].map_color_spaces = {"normal": "srgb"}
	_check(not Guard.validate(colour_error).ok, "linear auxiliary map declaration enforced")
	colour_error.layers[0].emissive_color_space = ["invalid", "type"]
	colour_error.layers[0].map_color_spaces = {"emissive": "srgb"}
	_check(not Guard.validate(colour_error).ok, "malformed colour-space metadata rejects without throwing")
	var oversized := _pack()
	oversized.extent_m = [1.0e100, 18.0]
	_check(not Guard.validate(oversized).ok, "finite float64 extent cannot overflow renderer coordinates")
	var huge_response := _pack()
	huge_response.layers[0].normal_strength = 1.0e30
	_check(not Guard.validate(huge_response).ok, "oversized normal response cannot overflow shader normalization")
	var near_crossing := _pack()
	near_crossing.layers[0].depth_encoding.min_m = -30.0
	_check(not Guard.validate(near_crossing).ok, "calibrated reconstruction cannot cross the near plane")
	var shared := _pack()
	for layer in shared.layers:
		layer.dimensions_px = [4096, 4096]
	for index in 40:
		var copy: Dictionary = shared.layers[0].duplicate(true)
		copy.id = "reuse:%d" % index
		shared.layers.append(copy)
	_check(Guard.validate(shared).ok, "budget counts shared image resources once")
	var v1 := _pack()
	v1.schema_version = 1
	_check(Guard.validate(v1).ok, "v1 core input accepted")
	for mutation in ["duplicate_id", "nan_depth", "negative_parallax", "zero_extent", "unsafe_map", "uncalibrated_depth", "wrong_alpha_encoding", "wrong_normal_space", "bad_camera", "camera_behind", "giant_dimensions", "bad_schema", "bad_lit"]:
		var invalid := _pack()
		match mutation:
			"duplicate_id": invalid.layers[1].id = "foreground"
			"nan_depth": invalid.layers[0].depth_m = NAN
			"negative_parallax": invalid.layers[0].parallax = -1.0
			"zero_extent": invalid.extent_m = [0, 9]
			"unsafe_map": invalid.layers[0].maps.normal = "res://x/../secret.png"
			"uncalibrated_depth": invalid.layers[0].erase("depth_encoding")
			"wrong_alpha_encoding": invalid.layers[0].alpha_encoding = "premultiplied"
			"wrong_normal_space": invalid.layers[0].normal_space = "unknown"
			"bad_camera": invalid.camera.up_xyz = [0, 0, 1]
			"camera_behind": invalid.layers[0].depth_m = -30
			"giant_dimensions": invalid.layers[0].dimensions_px = [16384, 16384]
			"bad_schema": invalid.schema_version = 500
			"bad_lit": invalid.layers[0].lit = "yes"
		_check(not Guard.validate(invalid).ok, "guard rejects " + mutation)
	_check(not Guard.parse_source("res://../unsafe.json").ok, "manifest traversal rejected")
	_check(not Guard.parse_source(42).ok, "non-object source rejected")
	var rotated := _pack()
	rotated.camera.position_m = [12, 4, 20]
	_check(Guard.validate(rotated).ok, "explicit oblique camera calibration accepted")

	var world := Node3D.new()
	root.add_child(world)
	var proxies := ShadowProxies.new()
	world.add_child(proxies)
	var proxy_source := [{"id": "bulkhead", "shape": "box", "position_m": [0, 0, 1], "size_m": [1, 3, 0.2]}]
	_check(proxies.load_proxies(proxy_source).ok, "independent shadow geometry stages")
	var bad_proxy := proxy_source.duplicate(true)
	bad_proxy[0].size_m[1] = 0.0
	_check(not proxies.load_proxies(bad_proxy).ok, "degenerate shadow geometry rejected")
	_check(proxies.get_statistics().count == 1, "bad proxy staging preserves previous geometry")
	var shadow_mesh: MeshInstance3D = proxies.get_child(0).get_child(0)
	_check(shadow_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "proxies do not appear as replacement realtime environment art")
	proxies.set_preview_enabled(true)
	_check(shadow_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "proxy inspection is accessible")
	proxies.clear_proxies()
	var compositor := LayeredRenderer.new()
	world.add_child(compositor)
	var camera := Camera3D.new()
	world.add_child(camera)
	_check(compositor.load_manifest("res://tests/visual/compositor-valid.json").ok, "actual JSON manifest path stages resources")
	var loaded: Dictionary = compositor.load_manifest(_pack())
	_check(loaded.ok, "fixture resources stage successfully")
	if not loaded.ok:
		print(JSON.stringify(loaded))
		world.queue_free()
		quit(1)
		return
	_check(compositor.configure_camera(camera), "camera configured")
	_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "side projection uses orthographic camera")
	var records: Array[Dictionary] = compositor.get_layer_records()
	_check(records[0].id == "back" and records[1].id == "tie_a" and records[2].id == "tie_b" and records[3].id == "foreground", "deterministic depth/order/id sorting")
	_check(float(records[2].tie_offset_m) > float(records[1].tie_offset_m), "equal-depth tie gets a stable geometric offset")
	_check(absf(float(records[2].tie_offset_m)) < 0.0011, "tie offset is below 1.1 mm")
	_check(compositor.get_statistics().unique_textures == 1, "duplicate texture paths share one resource reference")
	_check(compositor.get_statistics().full_resolution_layer_viewports == 0, "no per-layer render targets")
	_check(compositor.set_camera_pan(Vector2(0.001, 0.0)), "subpixel pan accepted")
	records = compositor.get_layer_records()
	_check(absf(float(records[0].position_art_m[0]) - 0.0008) < 0.000001, "remote layer responds continuously at 0.001 m")
	_check(absf(float(records[3].position_art_m[0]) + 0.0002) < 0.000001, "foreground parallax responds continuously")
	_check(absf(camera.global_position.x - 0.001) < 0.000001, "camera has no integer/pixel quantisation")
	_check(not compositor.set_camera_pan(Vector2(NAN, 0.0)), "nonfinite camera pan rejected")
	_check(compositor.get_camera_pan().is_equal_approx(Vector2(0.001, 0.0)), "invalid pan preserves previous pose")
	_check(compositor.set_debug_view("normal"), "normal debug view available")
	_check(not compositor.set_debug_view("unrecognised"), "unknown debug mode rejected")
	_check(compositor.set_layer_visible("foreground", false), "foreground can be inspected without removal")
	_check(compositor.get_statistics().visible_layers == 3, "visibility statistics reflect hidden layer")
	_check(compositor.solo_layer("back"), "solo layer inspection")
	_check(compositor.get_statistics().visible_layers == 1, "solo mode keeps one layer")
	_check(not compositor.solo_layer("missing"), "bad solo ID cannot hide the environment")
	_check(compositor.solo_layer(), "restore all layers")
	compositor.set_depth_enabled(true)
	_check(compositor.set_quality("full"), "full quality accepted")
	var high_triangles: int = compositor.get_statistics().triangles
	_check(compositor.set_quality("performance"), "performance quality accepted")
	_check(compositor.get_statistics().triangles < high_triangles, "depth tessellation scales with quality")
	_check(compositor.get_statistics().layer_count == 4, "quality retains every authored layer")
	_check(not compositor.set_quality("missing"), "unknown quality rejected")
	_check(not compositor.set_normal_strength(-1.0), "invalid normal response rejected")
	_check(compositor.set_emission_strength(1.5), "emission response adjustable")
	_check(compositor.set_camera_zoom(1.1), "continuous zoom")
	_check(not compositor.set_camera_zoom(INF), "nonfinite zoom rejected")

	var old_generation: int = compositor.get_statistics().generation
	var missing := _pack()
	missing.layers[0].albedo = "res://tests/visual/nonexistent.png"
	_check(not compositor.load_manifest(missing).ok, "missing asset rejects staged environment")
	_check(compositor.get_statistics().generation == old_generation and compositor.get_statistics().layer_count == 4, "failed staging preserves active environment")
	var mismatched := _pack()
	mismatched.layers[0].dimensions_px = [128, 64]
	_check(not compositor.load_manifest(mismatched).ok, "actual versus declared dimensions validated")
	_check(compositor.get_statistics().generation == old_generation, "dimension failure is transactional")
	var copy: Dictionary = compositor.get_manifest()
	copy.environment_id = "mutated"
	_check(compositor.get_manifest().environment_id == "test:compositor", "public manifest cannot mutate renderer state")

	var perspective := _pack()
	perspective.projection = "perspective"
	_check(compositor.load_manifest(perspective).ok, "perspective pack stages")
	_check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "projection changes on existing camera")
	compositor.set_camera_pan(Vector2(0.1, 0.0))
	records = compositor.get_layer_records()
	_check(absf(float(records[0].position_art_m[0]) - 0.074) < 0.000001, "perspective parallax compensates registered layer scale")
	var wide_depth := _pack()
	wide_depth.projection = "perspective"
	wide_depth.layers = [wide_depth.layers[0].duplicate(true)]
	wide_depth.layers[0].offset_m = [80, 0]
	wide_depth.layers[0].extent_m = [100, 50]
	_check(compositor.load_manifest(wide_depth).ok, "wide off-centre calibrated carrier stages")
	var carrier: MeshInstance3D = compositor.get_node("LayeredEnvironment/AuthoredCameraFrame/foreground")
	var carrier_bounds: AABB = carrier.mesh.get_aabb().grow(carrier.extra_cull_margin)
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for depth_offset in [-0.2, 0.3]:
				var corner := carrier.position + Vector3(x * carrier.mesh.size.x * 0.5, y * carrier.mesh.size.y * 0.5, 0)
				var distance := 20.0 - corner.z
				var ray_point := Vector3(corner.x * (distance + depth_offset) / distance, corner.y * (distance + depth_offset) / distance, corner.z - depth_offset)
				_check(carrier_bounds.has_point(ray_point - carrier.position), "culling retains displaced off-centre source ray corner")
	_check(compositor.load_manifest(rotated).ok, "camera-frame pack stages")
	var point := Vector3(1.2, -0.3, -2.0)
	_check(compositor.sector_to_art(compositor.art_to_sector(point)).is_equal_approx(point), "art/sector basis round trip")
	for iteration in 24:
		_check(compositor.load_manifest(_pack()).ok, "repeated environment transition %d" % iteration)
		await process_frame
	_check(compositor.get_child_count() == 1, "retired containers do not accumulate")
	compositor.clear_environment()
	await process_frame
	_check(compositor.get_statistics().layer_count == 0 and compositor.get_statistics().unique_textures == 0, "clear retires layer and texture ownership")
	_check(compositor.get_child_count() == 0, "clear removes render container")
	world.queue_free()
	await process_frame
	print(JSON.stringify({"suite": "compositor-functional", "checks": checks, "failures": failures, "render_evidence": false, "hardware_performance_evidence": false}))
	quit(0 if failures == 0 else 1)

extends SceneTree
## Exact external concept plates exercised through the ordinary layered renderer.
## Source PNGs remain untouched. This is a visual fixture, never collision authority.

const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const FIXTURE := "res://content/architecture/donor_fossil_exchange/"
const SOURCE_REVISION := "f282718d1e9c7c8b7d2036788542c5c8253f7fd7"
const SOURCE_SIZE := Vector2i(1536, 1024)
const ART_EXTENT := Vector2(30.0, 20.0)
const EXPECTED_BLOBS := {
	"clean_backing.png": "7a40857a35f618e15418d4742dcf81dd5c4bce5b",
	"bridge_intact.png": "f969c223931dfb18c39828a5f037e88322b484f0",
	"bridge_breached.png": "a6df858a4ae26adbd8e40587a83631c72bbbe37d"
}
const OPENING := Rect2i(950, 835, 120, 55)
const BODY := Rect2i(360, 820, 430, 75)
const SAMPLE_OFFSETS: Array[Vector2i] = [Vector2i.ZERO, Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, -2), Vector2i(0, 2)]
var checks: int = 0
var failures: int = 0
var receipts: Array[Dictionary] = []
var observations: Dictionary = {}
var artifacts: Array[String] = []
var output_dir: String
var phase: String = "initializing"
var finished: bool = false
var world: Node3D
var compositor: Node3D
var camera: Camera3D
var atmosphere: Environment
var actors: Node3D
var body_actor: MeshInstance3D
var opening_actor: MeshInstance3D

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String, observed: Variant = null) -> void:
	checks += 1
	receipts.append({"check": message, "pass": condition, "observed": observed})
	if not condition:
		failures += 1
		push_error("DONOR RENDER WITNESS: " + message)

func _git_blob(path: String) -> String:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var header: PackedByteArray = ("blob %d" % bytes.size()).to_utf8_buffer()
	header.append(0)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA1)
	hash.update(header)
	hash.update(bytes)
	return hash.finish().hex_encode()

func _authenticate() -> bool:
	var valid: bool = true
	for filename: String in EXPECTED_BLOBS:
		var path: String = FIXTURE + filename
		var exists: bool = FileAccess.file_exists(path)
		_check(exists, "exact donor asset exists: " + filename)
		if not exists:
			valid = false
			continue
		var actual: String = _git_blob(path)
		var matches: bool = actual == EXPECTED_BLOBS[filename]
		_check(matches, "donor Git blob identity: " + filename, actual)
		valid = valid and matches
	for name: String in ["intact.json", "breached.json"]:
		var exists: bool = FileAccess.file_exists(FIXTURE + name)
		_check(exists, "artistic placement manifest exists: " + name)
		valid = valid and exists
	return valid

func _alpha_receipt(image: Image) -> Dictionary:
	image.convert(Image.FORMAT_RGBA8)
	var bytes: PackedByteArray = image.get_data()
	var zero: int = 0
	var opaque: int = 0
	var maximum: int = 0
	var cutout_retained: int = 0
	for index in range(3, bytes.size(), 4):
		var alpha: int = bytes[index]
		if alpha == 0:
			zero += 1
		elif alpha == 255:
			opaque += 1
		if alpha >= 108:
			cutout_retained += 1
		maximum = maxi(maximum, alpha)
	return {"width": image.get_width(), "height": image.get_height(),
		"zero_pixels": zero, "opaque_pixels": opaque,
		"partial_pixels": image.get_width() * image.get_height() - zero - opaque,
		"maximum_alpha_byte": maximum, "cutout_0_42_retained_pixels": cutout_retained}

func _opening_count(image: Image) -> int:
	var count: int = 0
	for y in range(OPENING.position.y, OPENING.end.y):
		for x in range(OPENING.position.x, OPENING.end.x):
			if image.get_pixel(x, y).a < 16.0 / 255.0:
				count += 1
	return count

func _seed(intact: Image, breached: Image, region: Rect2i, hole: bool) -> Vector2i:
	var best := Vector2i(-1, -1)
	var distance: float = INF
	var center: Vector2 = Vector2(region.position) + Vector2(region.size) * 0.5
	# Erode the source masks before selecting a point. A threshold-edge or thin
	# mullion cannot accidentally become the actor's readback calibration point.
	for y in range(region.position.y + 7, region.end.y - 7, 2):
		for x in range(region.position.x + 7, region.end.x - 7, 2):
			var valid: bool = true
			for dy in range(-6, 7, 3):
				for dx in range(-6, 7, 3):
					var a: float = intact.get_pixel(x + dx, y + dy).a
					var b: float = breached.get_pixel(x + dx, y + dy).a
					if a < 0.95 or (hole and b > 0.04) or (not hole and b < 0.95):
						valid = false
						break
				if not valid:
					break
			var candidate := Vector2i(x, y)
			var candidate_distance: float = Vector2(candidate).distance_squared_to(center)
			if valid and candidate_distance < distance:
				best = candidate
				distance = candidate_distance
	return best

func _point(source_pixel: Vector2i, z: float = 0.0) -> Vector3:
	var uv: Vector2 = (Vector2(source_pixel) + Vector2(0.5, 0.5)) / Vector2(SOURCE_SIZE)
	return Vector3((uv.x - 0.5) * ART_EXTENT.x, (0.5 - uv.y) * ART_EXTENT.y, z)

func _pixel(image: Image, source_pixel: Vector2i, z: float = 0.0) -> Color:
	var screen: Vector2 = camera.unproject_position(_point(source_pixel, z))
	var viewport_rect: Rect2 = camera.get_viewport().get_visible_rect()
	var uv: Vector2 = (screen - viewport_rect.position) / viewport_rect.size
	var target: Vector2 = uv * Vector2(image.get_size())
	return image.get_pixel(clampi(int(target.x), 0, image.get_width() - 1), clampi(int(target.y), 0, image.get_height() - 1))

func _difference(first: Color, second: Color) -> float:
	return (absf(first.r - second.r) + absf(first.g - second.g) + absf(first.b - second.b)) / 3.0

func _region_difference(first: Image, second: Image, region: Rect2i) -> float:
	var total: float = 0.0
	var count: int = 0
	for y in range(region.position.y, region.end.y, 6):
		for x in range(region.position.x, region.end.x, 6):
			total += _difference(_pixel(first, Vector2i(x, y)), _pixel(second, Vector2i(x, y)))
			count += 1
	return total / float(maxi(count, 1))

func _frames() -> void:
	for index in 4:
		await process_frame
	await RenderingServer.frame_post_draw

func _capture(name: String) -> Image:
	phase = name
	await _frames()
	var frame: Image = root.get_texture().get_image()
	var valid: bool = frame != null and not frame.is_empty()
	_check(valid, "nonempty actual rendered capture: " + name)
	if not valid:
		frame = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		frame.fill(Color.BLACK)
	var error: Error = frame.save_png(output_dir.path_join(name + ".png"))
	_check(error == OK, "save rendered capture: " + name, error)
	artifacts.append(name + ".png")
	return frame

func _pair(first: Image, second: Image, name: String) -> void:
	var plate := Image.create(first.get_width() + second.get_width(), maxi(first.get_height(), second.get_height()), false, Image.FORMAT_RGBA8)
	plate.fill(Color.BLACK)
	var first_rgba: Image = first.duplicate()
	var second_rgba: Image = second.duplicate()
	first_rgba.convert(Image.FORMAT_RGBA8)
	second_rgba.convert(Image.FORMAT_RGBA8)
	plate.blit_rect(first_rgba, Rect2i(Vector2i.ZERO, first_rgba.get_size()), Vector2i.ZERO)
	plate.blit_rect(second_rgba, Rect2i(Vector2i.ZERO, second_rgba.get_size()), Vector2i(first_rgba.get_width(), 0))
	_check(plate.save_png(output_dir.path_join(name + ".png")) == OK, "save side by side readback: " + name)
	artifacts.append(name + ".png")

func _load(path: String) -> bool:
	var result: Dictionary = compositor.load_manifest(path)
	_check(bool(result.get("ok", false)), "load actual donor manifest: " + path, result.get("errors", []))
	if not result.get("ok", false):
		return false
	var manifest: Dictionary = compositor.get_manifest()
	_check(manifest.get("projection", "") == "side", "donor uses declared side projection")
	_check(manifest.extent_m[0] == 30.0 and manifest.extent_m[1] == 20.0, "native 3:2 image aspect is preserved")
	_check(manifest.layers.size() == 2, "donor fixture has exactly two authored image planes")
	_check(manifest.get("colliders", []).is_empty(), "concept study introduces no collision authority")
	var expected_bridge: String = FIXTURE + "bridge_intact.png"
	if path.ends_with("breached.json"):
		expected_bridge = FIXTURE + "bridge_breached.png"
	var backing_found: bool = false
	var bridge_found: bool = false
	for layer: Dictionary in manifest.layers:
		_check(layer.get("maps", {}).is_empty(), "no synthetic auxiliary maps: " + str(layer.id))
		_check(not layer.get("lit", true), "baked donor artwork stays unlit: " + str(layer.id))
		if layer.albedo == FIXTURE + "clean_backing.png":
			backing_found = true
			_check(layer.alpha_mode == "opaque" and is_equal_approx(float(layer.depth_m), 12.0), "authenticated backing uses its declared opaque artistic depth")
		elif layer.albedo == expected_bridge:
			bridge_found = true
			_check(layer.alpha_mode == "cutout" and is_equal_approx(float(layer.get("alpha_cutoff", 0.42)), 0.42), "authenticated bridge uses explicit cutout coverage")
			_check(is_equal_approx(float(layer.depth_m), -1.2), "authenticated bridge uses its declared near artistic depth")
		else:
			_check(false, "manifest texture points to an authenticated donor source", layer.albedo)
	_check(backing_found and bridge_found, "actual compositor input uses both authenticated source plates")
	_check(compositor.configure_camera(camera, 1.5), "donor camera configures at native aspect")
	compositor.set_camera_pan(Vector2.ZERO)
	return true

func _box(source_pixel: Vector2i, colour: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(32.0 / SOURCE_SIZE.x * ART_EXTENT.x, 20.0 / SOURCE_SIZE.y * ART_EXTENT.y, 0.1)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	var marker := MeshInstance3D.new()
	marker.mesh = mesh
	marker.material_override = material
	marker.position = _point(source_pixel)
	actors.add_child(marker)
	return marker

func _hidden(before: Image, after: Image, point: Vector2i, label: String) -> void:
	var maximum: float = 0.0
	for offset: Vector2i in SAMPLE_OFFSETS:
		maximum = maxf(maximum, _difference(_pixel(before, point + offset), _pixel(after, point + offset)))
	_check(maximum < 0.015, label, maximum)

func _visible(frame: Image, point: Vector2i, colour: Color, label: String) -> void:
	var maximum: float = 0.0
	for offset: Vector2i in SAMPLE_OFFSETS:
		maximum = maxf(maximum, _difference(colour, _pixel(frame, point + offset)))
	_check(maximum < 0.06, label, maximum)

func _timeout() -> void:
	_check(false, "render witness completed within 120 seconds", phase)
	_finish()

func _finish() -> void:
	if finished:
		return
	finished = true
	var report := {"suite": "compositor-donor-render", "checks": checks, "failures": failures,
		"source_repository": "https://github.com/techrote/entsta-maps", "source_revision": SOURCE_REVISION,
		"source_blobs": EXPECTED_BLOBS, "engine": Engine.get_version_info(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"display_driver": DisplayServer.get_name(), "measurement_kind": "actual rendered pixel correctness, not hardware performance acceptance",
		"placement_status": "30x20 arbitrary artistic metres; not measured architecture",
		"known_adverse_results": ["Existing left-ramp mismatch retained.", "Variant terminal details change; not a seamless state swap.", "Clean backing reconstructs concealed architecture by inference."],
		"receipts": receipts, "observations": observations, "artifacts": artifacts}
	var file := FileAccess.open(output_dir.path_join("compositor-donor-render.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify(report))
	quit(0 if failures == 0 else 1)

func _run() -> void:
	output_dir = OS.get_environment("ES_VISUAL_EVIDENCE_DIR")
	if output_dir.is_empty():
		output_dir = ProjectSettings.globalize_path("user://compositor-donor-evidence")
	DirAccess.make_dir_recursive_absolute(output_dir)
	if DisplayServer.get_name() == "headless":
		print(JSON.stringify({"suite": "compositor-donor-render", "status": "SKIP", "reason": "Headless display cannot provide actual pixel evidence."}))
		quit(2)
		return
	if not _authenticate():
		_finish()
		return
	var intact: Image = Image.load_from_file(FIXTURE + "bridge_intact.png")
	var breached: Image = Image.load_from_file(FIXTURE + "bridge_breached.png")
	_check(intact != null and breached != null, "source alpha images decode")
	if intact == null or breached == null:
		_finish()
		return
	_check(intact.get_size() == SOURCE_SIZE and breached.get_size() == SOURCE_SIZE, "both exact donor alpha canvases are 1536x1024")
	if intact.get_size() != SOURCE_SIZE or breached.get_size() != SOURCE_SIZE:
		_finish()
		return
	var intact_alpha: Dictionary = _alpha_receipt(intact)
	var breached_alpha: Dictionary = _alpha_receipt(breached)
	observations["source_alpha"] = {"intact": intact_alpha, "breached": breached_alpha}
	_check(intact_alpha.zero_pixels == 1385860 and intact_alpha.partial_pixels == 187004 and intact_alpha.opaque_pixels == 0, "intact alpha counts match the donor's exact-source receipt", intact_alpha)
	_check(breached_alpha.zero_pixels == 1391991 and breached_alpha.partial_pixels == 180873 and breached_alpha.opaque_pixels == 0, "breached alpha counts match the donor's exact-source receipt", breached_alpha)
	var opening_counts := [_opening_count(intact), _opening_count(breached)]
	_check(opening_counts[0] == 0 and opening_counts[1] == 5720, "documented opening changes true alpha coverage", opening_counts)
	var body: Vector2i = _seed(intact, breached, BODY, false)
	var aperture: Vector2i = _seed(intact, breached, OPENING, true)
	_check(body.x >= 0 and aperture.x >= 0, "source masks provide eroded opaque and aperture calibration points", [[body.x, body.y], [aperture.x, aperture.y]])
	if body.x < 0 or aperture.x < 0:
		_finish()
		return
	observations["source_sample_pixels"] = {"body": [body.x, body.y], "aperture": [aperture.x, aperture.y], "erosion_radius_px": 6}
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(960, 640)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_DISABLED
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	root.use_taa = false
	world = Node3D.new()
	root.add_child(world)
	atmosphere = Environment.new()
	atmosphere.background_mode = Environment.BG_COLOR
	atmosphere.background_color = Color.BLACK
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color = Color.BLACK
	atmosphere.ambient_light_energy = 0.0
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	atmosphere.tonemap_exposure = 1.0
	atmosphere.glow_enabled = false
	var environment_node := WorldEnvironment.new()
	environment_node.environment = atmosphere
	world.add_child(environment_node)
	compositor = LayeredRenderer.new()
	world.add_child(compositor)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	actors = Node3D.new()
	world.add_child(actors)
	create_timer(120.0).timeout.connect(_timeout)
	if not _load(FIXTURE + "intact.json"):
		_finish()
		return
	var intact_empty: Image = await _capture("01-intact-no-actors")
	if not _load(FIXTURE + "breached.json"):
		_finish()
		return
	var breached_empty: Image = await _capture("02-breached-no-actors")
	_pair(intact_empty, breached_empty, "comparison-variants")
	var upper_difference: float = _region_difference(intact_empty, breached_empty, Rect2i(0, 0, 1536, 740))
	_check(upper_difference < 1.0 / 255.0, "variant preserves the unchanged upper architecture", upper_difference)
	observations["adverse_anchor_difference_mean_rgb"] = {
		"left_roi_198_767_146_156": _region_difference(intact_empty, breached_empty, Rect2i(198, 767, 146, 156)),
		"right_roi_1380_775_156_168": _region_difference(intact_empty, breached_empty, Rect2i(1380, 775, 156, 168))}
	body_actor = _box(body, Color.MAGENTA)
	opening_actor = _box(aperture, Color.CYAN)
	if not _load(FIXTURE + "intact.json"):
		_finish()
		return
	var intact_behind: Image = await _capture("03-intact-actors-behind")
	_hidden(intact_empty, intact_behind, body, "intact bridge body occludes a genuine 3D marker behind it")
	_hidden(intact_empty, intact_behind, aperture, "intact window bay occludes the marker at the future breach")
	if not _load(FIXTURE + "breached.json"):
		_finish()
		return
	var breached_behind: Image = await _capture("04-breached-actors-behind")
	_hidden(breached_empty, breached_behind, body, "remaining breached bridge body still occludes its rear marker")
	_visible(breached_behind, aperture, Color.CYAN, "real alpha breach reveals the rear marker through the opening")
	body_actor.position.z = 2.5
	opening_actor.position.z = 2.5
	var breached_front: Image = await _capture("05-breached-actors-front")
	_visible(breached_front, body, Color.MAGENTA, "a genuine 3D marker in front passes across the bridge body")
	_visible(breached_front, aperture, Color.CYAN, "front marker remains visible across the aperture")
	_pair(breached_behind, breached_front, "comparison-actor-depth")
	actors.visible = false
	var blend_manifest: Dictionary = compositor.get_manifest()
	var backing_id: String = ""
	for layer: Dictionary in blend_manifest.layers:
		if str(layer.albedo).ends_with("bridge_breached.png"):
			layer.alpha_mode = "blend"
		else:
			backing_id = str(layer.id)
	var blend_result: Dictionary = compositor.load_manifest(blend_manifest)
	_check(blend_result.get("ok", false), "non-mutating blend comparison loads")
	compositor.configure_camera(camera, 1.5)
	var blended: Image = await _capture("06-breached-blend-comparison")
	_pair(breached_empty, blended, "comparison-cutout-blend")
	observations["cutout_vs_blend_mean_rgb"] = _region_difference(breached_empty, blended, Rect2i(180, 740, 1356, 250))
	_check(compositor.set_layer_visible(backing_id, false), "backing can be isolated from the source alpha plane")
	atmosphere.background_color = Color.BLACK
	var black_matte: Image = await _capture("07-bridge-blend-black-matte")
	atmosphere.background_color = Color.WHITE
	var white_matte: Image = await _capture("08-bridge-blend-white-matte")
	_pair(black_matte, white_matte, "comparison-alpha-mattes")
	_check(_difference(_pixel(black_matte, Vector2i(768, 100)), Color.BLACK) < 0.01, "transparent canvas reveals black matte")
	_check(_difference(_pixel(white_matte, Vector2i(768, 100)), Color.WHITE) < 0.01, "transparent canvas reveals white matte")
	atmosphere.background_color = Color.BLACK
	if not _load(FIXTURE + "breached.json"):
		_finish()
		return
	compositor.set_camera_pan(Vector2(-0.6, 0.0))
	var pan_left: Image = await _capture("09-artistic-parallax-left")
	compositor.set_camera_pan(Vector2(0.6, 0.0))
	var pan_right: Image = await _capture("10-artistic-parallax-right")
	_pair(pan_left, pan_right, "comparison-artistic-parallax")
	compositor.set_camera_pan(Vector2.ZERO)
	var origin: float = camera.position.x
	compositor.set_camera_pan(Vector2(0.001, 0.0))
	_check(absf(camera.position.x - origin - 0.001) < 0.000001, "donor camera pan remains continuously subpixel")
	observations["pixel_mapping"] = {"native_source_px": [1536, 1024], "capture_px": [breached_empty.get_width(), breached_empty.get_height()],
		"logical_viewport_px": [camera.get_viewport().get_visible_rect().size.x, camera.get_viewport().get_visible_rect().size.y],
		"policy": "Source pixels map into the declared 30x20 plane; Camera3D logical coordinates normalize into the captured image."}
	observations["compositor"] = compositor.get_statistics()
	_finish()

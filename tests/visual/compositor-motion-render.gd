extends SceneTree
## Actual image evidence for subpixel motion. Captured phases are not a frame-rate benchmark.

const LayeredRenderer = preload("res://presentation/layered/layered_environment.gd")
const INPUT := "res://content/architecture/ossuary_conduit/environment.json"
const SELF := "res://tests/visual/compositor-motion-render.gd"
const SIZE := Vector2i(1920, 1080)
const PHASES: int = 16
const STEP_SOURCE_PIXELS: float = 0.1
const DETAIL := Rect2i(256, 256, 384, 192)
const CODE_INPUTS: Array[String] = [
	SELF, "res://presentation/layered/layered_environment.gd",
	"res://presentation/layered/manifest_guard.gd", "res://presentation/layered/layer_material.gd",
	"res://presentation/layered/shaders/layer_surface.gdshaderinc",
	"res://presentation/layered/shaders/layer_opaque.gdshader",
	"res://presentation/layered/shaders/layer_cutout.gdshader",
	"res://presentation/layered/shaders/layer_blend.gdshader"
]
var checks: int = 0
var failures: int = 0
var receipts: Array[Dictionary] = []
var continuous: Array[Dictionary] = []
var quantized: Array[Dictionary] = []
var crossing: Array[Dictionary] = []
var artifacts: Array[String] = []
var source: Dictionary = {}
var observations: Dictionary = {}
var saved_hashes: Dictionary = {}
var output_dir: String
var phase: String = "initializing"
var finished: bool = false
var world: Node3D
var compositor: Node3D
var camera: Camera3D
var extent := Vector2(32, 18)

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String, value: Variant = null) -> void:
	checks += 1
	receipts.append({"check": message, "pass": condition, "observed": value})
	if not condition:
		failures += 1
		push_error("MOTION RENDER WITNESS: " + message)

func _file_receipt(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	_check(file != null, "source file is readable: " + path)
	if file == null:
		return {"path": path, "error": "unreadable"}
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	while file.get_position() < file.get_length():
		digest.update(file.get_buffer(1024 * 1024))
	return {"path": path, "bytes": file.get_length(), "sha256": digest.finish().hex_encode()}

func _source_receipt(manifest: Dictionary) -> Dictionary:
	var paths: Dictionary = {INPUT: true}
	for path: String in CODE_INPUTS:
		paths[path] = true
	for layer: Dictionary in manifest.layers:
		paths[str(layer.albedo)] = true
		for path: String in layer.get("maps", {}).values():
			paths[path] = true
	var sorted_paths: Array = paths.keys()
	sorted_paths.sort()
	var files: Array[Dictionary] = []
	for path: String in sorted_paths:
		files.append(_file_receipt(path))
	return {"manifest": INPUT, "files": files,
		"game_commit_hint_from_ci_environment": OS.get_environment("GITHUB_SHA"),
		"identity_scope": "Actual input bytes and renderer source are hashed. Outer qualification receipt authenticates the Git commit/tree.",
		"projection": manifest.projection, "environment_id": manifest.environment_id,
		"extent_m": manifest.extent_m, "capture_px": [SIZE.x, SIZE.y],
		"shading": "Original source colour diagnostic; fixed exposure; no lights, FX, actor or UI in pan phases."}

func _frames() -> void:
	for index in 2:
		await process_frame
	await RenderingServer.frame_post_draw

func _capture(name: String, always_save: bool = false) -> Dictionary:
	phase = name
	await _frames()
	var pixels: Image = root.get_texture().get_image()
	var valid: bool = pixels != null and not pixels.is_empty()
	_check(valid, "nonempty actual readback: " + name)
	if not valid:
		pixels = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		pixels.fill(Color.BLACK)
	_check(pixels.get_size() == SIZE, "native full-HD readback: " + name, [pixels.get_width(), pixels.get_height()])
	pixels.convert(Image.FORMAT_RGBA8)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(pixels.get_data())
	var hash: String = digest.finish().hex_encode()
	var filename: String = str(saved_hashes.get(hash, name + ".png"))
	if always_save or not saved_hashes.has(hash):
		filename = name + ".png"
		_check(pixels.save_png(output_dir.path_join(filename)) == OK, "save actual readback: " + name)
		artifacts.append(filename)
		if not saved_hashes.has(hash):
			saved_hashes[hash] = filename
	return {"pixels": pixels, "file": filename, "decoded_rgba8_sha256": hash,
		"captured_at_usec": Time.get_ticks_usec()}

func _difference(first: Color, second: Color) -> float:
	return (absf(first.r - second.r) + absf(first.g - second.g) + absf(first.b - second.b)) / 3.0

func _image_difference(first: Image, second: Image) -> Dictionary:
	var total: float = 0.0
	var changed: int = 0
	var count: int = 0
	var maximum: float = 0.0
	# Interior samples exclude exposed image bounds; boundary changes cannot fake
	# the test. Full-image SHA-256 additionally detects every decoded pixel byte.
	for y in range(64, SIZE.y - 64, 8):
		for x in range(64, SIZE.x - 64, 8):
			var difference: float = _difference(first.get_pixel(x, y), second.get_pixel(x, y))
			total += difference
			maximum = maxf(maximum, difference)
			if difference > 0.0:
				changed += 1
			count += 1
	return {"sample_count": count, "changed_samples": changed,
		"mean_abs_rgb": total / float(maxi(count, 1)), "max_abs_rgb": maximum,
		"sample_stride_px": 8, "excluded_border_px": 64}

func _metadata(capture: Dictionary, index: int, requested: float, applied: float) -> Dictionary:
	return {"index": index, "requested_source_pixels": requested, "applied_source_pixels": applied,
		"camera_position_m": [camera.position.x, camera.position.y, camera.position.z],
		"file": capture.file, "decoded_rgba8_sha256": capture.decoded_rgba8_sha256,
		"captured_at_usec": capture.captured_at_usec}

func _sheet() -> Image:
	var sheet := Image.create(DETAIL.size.x * 4, DETAIL.size.y * 4, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.BLACK)
	return sheet

func _tile_origin(index: int) -> Vector2i:
	return Vector2i((index % 4) * DETAIL.size.x, (index >> 2) * DETAIL.size.y)

func _difference_tile(first_crop: Image, second: Image) -> Image:
	var result := Image.create(DETAIL.size.x, DETAIL.size.y, false, Image.FORMAT_RGBA8)
	for y in DETAIL.size.y:
		for x in DETAIL.size.x:
			var a: Color = first_crop.get_pixel(x, y)
			var b: Color = second.get_pixel(x + DETAIL.position.x, y + DETAIL.position.y)
			result.set_pixel(x, y, Color(minf(1.0, absf(a.r - b.r) * 16.0),
				minf(1.0, absf(a.g - b.g) * 16.0), minf(1.0, absf(a.b - b.b) * 16.0), 1.0))
	return result

func _save_sheet(sheet: Image, name: String) -> void:
	_check(sheet.save_png(output_dir.path_join(name)) == OK, "save diagnostic sheet: " + name)
	artifacts.append(name)

func _point(pixel: Vector2, z: float = 0.0) -> Vector3:
	var uv: Vector2 = (pixel + Vector2(0.5, 0.5)) / Vector2(SIZE)
	return Vector3((uv.x - 0.5) * extent.x, (0.5 - uv.y) * extent.y, z)

func _pixel(image: Image, point: Vector3) -> Color:
	var screen: Vector2 = camera.unproject_position(point)
	var rect: Rect2 = camera.get_viewport().get_visible_rect()
	var uv: Vector2 = (screen - rect.position) / rect.size
	var target: Vector2 = uv * Vector2(image.get_size())
	return image.get_pixel(clampi(int(target.x), 0, image.get_width() - 1), clampi(int(target.y), 0, image.get_height() - 1))

func _eroded(image: Image, point: Vector2i, opaque: bool) -> bool:
	# The 0.23m marker projects to a 13.8px radius at the source calibration.
	# Keep a full 18px margin and inspect every pixel, including image bounds.
	if point.x < 18 or point.y < 18 or point.x >= image.get_width() - 18 or point.y >= image.get_height() - 18:
		return false
	for dy in range(-18, 19):
		for dx in range(-18, 19):
			var alpha: float = image.get_pixel(point.x + dx, point.y + dy).a
			if (opaque and alpha < 0.95) or (not opaque and alpha > 0.04):
				return false
	return true

func _alpha_range(image: Image, point: Vector2i) -> Array[float]:
	var minimum: float = 1.0
	var maximum: float = 0.0
	for dy in range(-18, 19):
		for dx in range(-18, 19):
			var alpha: float = image.get_pixel(point.x + dx, point.y + dy).a
			minimum = minf(minimum, alpha)
			maximum = maxf(maximum, alpha)
	return [minimum, maximum]

func _find_crossing(mask: Image) -> Dictionary:
	# Framing architecture can live at either image margin. Search the complete
	# safe canvas in both horizontal directions; do not assume a central column.
	# Rows nearest the vertical centre are considered first for a readable route.
	var rows: Array[int] = []
	var centre_y: int = mask.get_height() >> 1
	for offset in range(0, mask.get_height(), 8):
		var below: int = centre_y + offset
		var above: int = centre_y - offset
		if below >= 24 and below < mask.get_height() - 24:
			rows.append(below)
		if offset > 0 and above >= 24 and above < mask.get_height() - 24:
			rows.append(above)
	var examined: int = 0
	for y: int in rows:
		for x in range(24, mask.get_width() - 24, 8):
			var opaque := Vector2i(x, y)
			examined += 1
			if not _eroded(mask, opaque, true):
				continue
			for distance: int in [32, 64, 96, 128, 192, 256]:
				for direction: int in [1, -1]:
					var clear := Vector2i(x + direction * distance, y)
					if _eroded(mask, clear, false):
						return {"opaque": opaque, "clear": clear,
							"erosion_radius_px": 18, "erosion_sample_step_px": 1,
							"search_margin_px": 24, "search_grid_px": 8,
							"candidate_centres_tested": examined,
							"opaque_alpha_range": _alpha_range(mask, opaque),
							"aperture_alpha_range": _alpha_range(mask, clear)}
	return {}

func _actor() -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.23
	mesh.height = 0.46
	mesh.radial_segments = 20
	mesh.rings = 10
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color.CYAN
	var actor := MeshInstance3D.new()
	actor.mesh = mesh
	actor.material_override = material
	world.add_child(actor)
	return actor

func _write_viewer() -> void:
	var phases: Dictionary = {"continuous": continuous, "quantized": quantized, "crossing": crossing}
	var html := "<!doctype html><meta charset=\"utf-8\"><title>Entropy Station - rendered subpixel phases</title>"
	html += "<style>body{background:#10171a;color:#e5e5db;font:16px system-ui;margin:24px}button,input{margin:8px}main{display:grid;grid-template-columns:1fr 1fr;gap:12px}canvas{width:100%;image-rendering:pixelated;background:#000}small{color:#b4c6c5}</style>"
	html += "<h1>Actual rendered subpixel phases</h1><p>Sixteen unrounded camera phases, each 0.1 authored-source pixel apart, against a deliberately rounded reference. This replay samples spatial positions; its display rate is <strong>not measured game FPS</strong>.</p>"
	html += "<button id=\"play\">Play phases</button><input id=\"phase\" type=\"range\" min=\"0\" max=\"15\" step=\"1\" value=\"0\"><label><input id=\"detail\" type=\"checkbox\" checked>Magnified native detail</label><p id=\"readout\"></p>"
	html += "<main><section><h2>Continuous camera</h2><canvas id=\"continuous\"></canvas></section><section><h2>Rounded reference</h2><canvas id=\"quantized\"></canvas></section></main>"
	html += "<p><a href=\"compositor-motion-render.json\">Exact source hashes, positions and pixel differences</a> | <a href=\"contact-continuous.png\">Continuous contact sheet</a> | <a href=\"contact-quantized.png\">Rounded contact sheet</a> | <a href=\"difference-times16.png\">Difference at 16 times gain</a></p>"
	html += "<h2>Foreground crossing</h2><p>A cyan 3D marker crosses an independently rendered foreground mask. These are diagnostic positions, with no physics or collision authority.</p><canvas id=\"crossing\"></canvas><small>Full PNG files preserve 1920 x 1080 readbacks. The cropped viewer uses nearest-neighbour display magnification only.</small>"
	html += "<script>const records=" + JSON.stringify(phases) + ";const cache=new Map();let frame=0,timer=null,direction=1;"
	html += "function imageFor(path){if(!cache.has(path)){const image=new Image();image.src=path;cache.set(path,image);}return cache.get(path);}"
	html += "function draw(kind,index){const row=records[kind][index];if(!row)return;const image=imageFor(row.file),canvas=document.getElementById(kind),ctx=canvas.getContext('2d');canvas.dataset.phase=String(index);const render=()=>{if(canvas.dataset.phase!==String(index))return;const detail=document.getElementById('detail').checked&&kind!=='crossing';canvas.width=detail?384:1920;canvas.height=detail?192:1080;ctx.imageSmoothingEnabled=false;if(detail)ctx.drawImage(image,256,256,384,192,0,0,384,192);else ctx.drawImage(image,0,0);};if(image.complete)render();else image.onload=render;}"
	html += "function update(){document.getElementById('phase').value=frame;document.getElementById('readout').textContent='Phase '+frame+' / 15; requested '+records.continuous[frame].requested_source_pixels.toFixed(1)+' source px; rounded '+records.quantized[frame].applied_source_pixels.toFixed(0)+' px.';draw('continuous',frame);draw('quantized',frame);draw('crossing',frame%records.crossing.length);}"
	html += "document.getElementById('phase').oninput=e=>{frame=Number(e.target.value);update();};document.getElementById('detail').onchange=update;document.getElementById('play').onclick=e=>{if(timer){clearInterval(timer);timer=null;e.target.textContent='Play phases';}else{timer=setInterval(()=>{if(frame===15)direction=-1;else if(frame===0)direction=1;frame+=direction;update();},140);e.target.textContent='Pause';}};document.getElementById('play').disabled=true;document.getElementById('phase').disabled=true;const paths=[...new Set(Object.values(records).flat().map(row=>row.file))];Promise.all(paths.map(path=>new Promise((resolve,reject)=>{const image=imageFor(path);if(image.complete&&image.naturalWidth>0)resolve();else{image.addEventListener('load',resolve,{once:true});image.addEventListener('error',()=>reject(path),{once:true});}}))).then(()=>{document.getElementById('play').disabled=false;document.getElementById('phase').disabled=false;update();}).catch(path=>{document.getElementById('readout').textContent='Could not load capture: '+path;});update();</script>"
	var file := FileAccess.open(output_dir.path_join("motion-viewer.html"), FileAccess.WRITE)
	_check(file != null, "write phase replay viewer")
	if file != null:
		file.store_string(html)
		artifacts.append("motion-viewer.html")

func _timeout() -> void:
	_check(false, "motion witness completed within 180 seconds", phase)
	_finish()

func _finish() -> void:
	if finished:
		return
	finished = true
	var report := {"suite": "compositor-motion-render", "checks": checks, "failures": failures,
		"engine": Engine.get_version_info(), "adapter": RenderingServer.get_video_adapter_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(), "display_driver": DisplayServer.get_name(),
		"measurement_kind": "Actual spatial-phase pixel evidence; no frame pacing or hardware throughput acceptance.",
		"source": source, "continuous": continuous, "quantized_reference": quantized, "actor_crossing": crossing,
		"observations": observations, "receipts": receipts, "artifacts": artifacts,
		"limitations": ["A finite sequence qualifies these camera positions and sampled artwork, not every possible layer or camera.",
			"Cutout edges retain threshold coverage; this test does not assert temporal antialiasing.",
			"Replay timing is an illustrative display rate, not recorded gameplay timing.",
			"Diagnostic marker is not an authoritative actor simulation."]}
	var file := FileAccess.open(output_dir.path_join("compositor-motion-render.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
	print(JSON.stringify(report))
	quit(0 if failures == 0 else 1)

func _run() -> void:
	output_dir = OS.get_environment("ES_VISUAL_EVIDENCE_DIR")
	if output_dir.is_empty():
		output_dir = ProjectSettings.globalize_path("user://compositor-motion-evidence")
	DirAccess.make_dir_recursive_absolute(output_dir)
	if DisplayServer.get_name() == "headless":
		print(JSON.stringify({"suite": "compositor-motion-render", "status": "SKIP", "reason": "A display renderer is required for actual pixels."}))
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	root.size = SIZE
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_DISABLED
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	root.use_taa = false
	world = Node3D.new()
	root.add_child(world)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.BLACK
	environment.ambient_light_energy = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = 1.0
	environment.glow_enabled = false
	var environment_node := WorldEnvironment.new()
	environment_node.environment = environment
	world.add_child(environment_node)
	compositor = LayeredRenderer.new()
	world.add_child(compositor)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	create_timer(180.0).timeout.connect(_timeout)
	var result: Dictionary = compositor.load_manifest(INPUT)
	_check(result.get("ok", false), "real full-HD environment loads", result.get("errors", []))
	if not result.get("ok", false):
		_finish()
		return
	var manifest: Dictionary = compositor.get_manifest()
	_check(manifest.projection == "side", "this source has authored orthographic side calibration")
	extent = Vector2(float(manifest.extent_m[0]), float(manifest.extent_m[1]))
	var foreground: Dictionary = {}
	for layer: Dictionary in manifest.layers:
		if layer.id == "foreground":
			foreground = layer
	_check(not foreground.is_empty(), "original environment supplies an independent foreground")
	if foreground.is_empty():
		_finish()
		return
	_check(foreground.dimensions_px[0] == SIZE.x and foreground.dimensions_px[1] == SIZE.y, "motion calibration uses full-HD original foreground pixels")
	_check(foreground.alpha_mode == "cutout", "foreground crossing uses explicit cutout coverage")
	source = _source_receipt(manifest)
	compositor.configure_camera(camera, float(SIZE.x) / float(SIZE.y))
	compositor.set_camera_zoom(1.0)
	compositor.set_depth_enabled(false)
	compositor.set_debug_view("albedo")
	compositor.set_camera_pan(Vector2.ZERO)
	var baseline_capture: Dictionary = await _capture("00-static-reference")
	var repeated: Dictionary = await _capture("00-static-repeat")
	_check(baseline_capture.decoded_rgba8_sha256 == repeated.decoded_rgba8_sha256, "same-state image is byte stable; time-dependent noise cannot fake movement")
	var baseline: Image = baseline_capture.pixels
	var continuous_sheet: Image = _sheet()
	var quantized_sheet: Image = _sheet()
	var difference_sheet: Image = _sheet()
	var crops: Array[Image] = []
	var continuous_hashes: Dictionary = {}
	var previous: Image
	var metres_per_source_pixel: float = extent.x / float(SIZE.x)
	for index in PHASES:
		var requested: float = float(index) * STEP_SOURCE_PIXELS
		var pan_m: float = requested * metres_per_source_pixel
		compositor.set_camera_pan(Vector2(pan_m, 0.0))
		var capture: Dictionary = await _capture("continuous-%02d" % index, true)
		var record: Dictionary = _metadata(capture, index, requested, requested)
		_check(absf(camera.position.x - pan_m) < 0.000001, "unrounded camera position reaches phase %d" % index, camera.position.x)
		var pixels: Image = capture.pixels
		if index > 0:
			var difference: Dictionary = _image_difference(previous, pixels)
			record["previous_frame_difference"] = difference
			_check(difference.changed_samples >= 32 and difference.mean_abs_rgb > 0.0, "subpixel phase changes interior artwork pixels %d" % index, difference)
		continuous_hashes[capture.decoded_rgba8_sha256] = true
		continuous_sheet.blit_rect(pixels, DETAIL, _tile_origin(index))
		crops.append(pixels.get_region(DETAIL))
		previous = pixels
		continuous.append(record)
	_check(continuous_hashes.size() == PHASES, "all sixteen fractional phases have distinct decoded images", continuous_hashes.size())
	previous = null
	var quantized_hashes: Dictionary = {}
	var held_intervals: int = 0
	var previous_applied: float = -1.0
	for index in PHASES:
		var requested: float = float(index) * STEP_SOURCE_PIXELS
		var applied: float = roundf(requested)
		compositor.set_camera_pan(Vector2(applied * metres_per_source_pixel, 0.0))
		var capture: Dictionary = await _capture("quantized-%02d" % int(applied))
		var record: Dictionary = _metadata(capture, index, requested, applied)
		var pixels: Image = capture.pixels
		if index > 0:
			var difference: Dictionary = _image_difference(previous, pixels)
			record["previous_frame_difference"] = difference
			if applied == previous_applied:
				held_intervals += 1
				_check(difference.changed_samples == 0 and capture.decoded_rgba8_sha256 == quantized[index - 1].decoded_rgba8_sha256, "rounded reference visibly holds identical pixels at phase %d" % index, difference)
		quantized_sheet.blit_rect(pixels, DETAIL, _tile_origin(index))
		var diagnostic: Image = _difference_tile(crops[index], pixels)
		difference_sheet.blit_rect(diagnostic, Rect2i(Vector2i.ZERO, DETAIL.size), _tile_origin(index))
		quantized_hashes[capture.decoded_rgba8_sha256] = true
		previous = pixels
		previous_applied = applied
		quantized.append(record)
	_check(held_intervals >= 12 and quantized_hashes.size() == 3, "rounded comparison exhibits integer-pixel holds and jumps", {"held_intervals": held_intervals, "unique_images": quantized_hashes.size()})
	_save_sheet(continuous_sheet, "contact-continuous.png")
	_save_sheet(quantized_sheet, "contact-quantized.png")
	_save_sheet(difference_sheet, "difference-times16.png")
	observations["phase_comparison"] = {"phase_count": PHASES, "step_source_pixels": STEP_SOURCE_PIXELS,
		"metres_per_source_pixel": metres_per_source_pixel, "continuous_unique_images": continuous_hashes.size(),
		"quantized_unique_images": quantized_hashes.size(), "quantized_held_intervals": held_intervals,
		"detail_crop_source_px": [DETAIL.position.x, DETAIL.position.y, DETAIL.size.x, DETAIL.size.y],
		"sheet_layout": "Four columns by four rows, phase0 at top left; difference is absolute RGB multiplied by16."}
	compositor.set_camera_pan(Vector2.ZERO)
	var mask: Image = Image.load_from_file(str(foreground.albedo))
	_check(mask != null and mask.get_size() == SIZE, "original foreground alpha decodes at native resolution")
	if mask == null or mask.get_size() != SIZE:
		_finish()
		return
	var route: Dictionary = _find_crossing(mask)
	_check(not route.is_empty(), "source foreground supplies eroded opaque-to-aperture crossing")
	if route.is_empty():
		_finish()
		return
	var opaque: Vector2i = route.opaque
	var clear: Vector2i = route.clear
	var plane_z: float = -float(foreground.depth_m)
	var marker: MeshInstance3D = _actor()
	var actor_phases: Array[float] = [0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 1.0, 2.0 / 3.0, 1.0 / 3.0, 0.0]
	for index in actor_phases.size():
		var fraction: float = actor_phases[index]
		var source_pixel: Vector2 = Vector2(opaque).lerp(Vector2(clear), fraction)
		marker.position = _point(source_pixel, plane_z - 0.75)
		var capture: Dictionary = await _capture("actor-crossing-%02d" % index)
		var colour: Color = _pixel(capture.pixels, marker.position)
		if fraction == 0.0:
			_check(_difference(colour, _pixel(baseline, marker.position)) < 0.015, "moving marker is hidden at the opaque endpoint %d" % index)
		elif fraction == 1.0:
			_check(_difference(colour, Color.CYAN) < 0.06, "moving marker is visible at the alpha aperture %d" % index)
		crossing.append({"index": index, "phase_fraction": fraction, "source_pixel": [source_pixel.x, source_pixel.y],
			"position_m": [marker.position.x, marker.position.y, marker.position.z],
			"file": capture.file, "decoded_rgba8_sha256": capture.decoded_rgba8_sha256,
			"sampled_rgb": [colour.r, colour.g, colour.b]})
	marker.position = _point(Vector2(opaque), plane_z + 0.75)
	var front: Dictionary = await _capture("actor-front-control")
	_check(_difference(_pixel(front.pixels, marker.position), Color.CYAN) < 0.06, "same marker in front remains visible across opaque architecture")
	observations["foreground_crossing"] = {"source_layer_id": foreground.id, "source_alpha_path": foreground.albedo,
		"opaque_source_pixel": [opaque.x, opaque.y], "aperture_source_pixel": [clear.x, clear.y],
		"erosion_radius_px": route.erosion_radius_px, "erosion_sample_step_px": route.erosion_sample_step_px,
		"search_margin_px": route.search_margin_px, "search_grid_px": route.search_grid_px,
		"candidate_centres_tested": route.candidate_centres_tested,
		"opaque_alpha_range": route.opaque_alpha_range, "aperture_alpha_range": route.aperture_alpha_range,
		"foreground_z_m": plane_z, "rear_marker_z_m": plane_z - 0.75,
		"front_marker_z_m": plane_z + 0.75, "front_control_file": front.file}
	_write_viewer()
	_finish()

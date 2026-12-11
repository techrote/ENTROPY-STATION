extends SceneTree
## Exact actual display comparison: exhibition inspection versus independent neutral environment.
const Scene = preload("res://scenes/laboratories/visual/exhibition.tscn")
const SIZE := Vector2i(960,540)
var checks: int = 0
var failures: Array[String] = []
var observations: Dictionary = {}
var captures: Array[Dictionary] = []
var output: String
var finished: bool = false
var phase: String = "initializing"

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, message: String, detail: Variant = null) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error("INSPECTION PIXELS: " + message + " " + str(detail))

func settle() -> void:
	for index in 5:
		await process_frame
		await RenderingServer.frame_post_draw

func capture(name: String, expected_size: Vector2i = SIZE) -> Dictionary:
	phase = name
	await settle()
	var pixels: Image = root.get_texture().get_image()
	check(pixels != null and not pixels.is_empty(), "actual display readback: " + name)
	if pixels == null or pixels.is_empty():
		pixels = Image.create(expected_size.x,expected_size.y,false,Image.FORMAT_RGBA8)
		pixels.fill(Color.BLACK)
	pixels.convert(Image.FORMAT_RGBA8)
	check(pixels.get_size() == expected_size, "unscaled native capture: " + name, pixels.get_size())
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(pixels.get_data())
	var hash: String = digest.finish().hex_encode()
	check(pixels.save_png(output.path_join(name+".png")) == OK, "save untouched pixel image: " + name)
	captures.append({"file":name+".png","decoded_rgba8_sha256":hash,"width":pixels.get_width(),"height":pixels.get_height()})
	return {"pixels":pixels,"sha256":hash}

func difference(first: Image, second: Image) -> Dictionary:
	var total: float = 0.0
	var changed: int = 0
	var count: int = 0
	for y in range(32,SIZE.y-32,4):
		for x in range(32,SIZE.x-32,4):
			var a: Color = first.get_pixel(x,y)
			var b: Color = second.get_pixel(x,y)
			var delta: float = (absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b))/3.0
			total += delta
			if delta > 0.0:
				changed += 1
			count += 1
	return {"samples":count,"changed":changed,"mean_abs_rgb":total/float(count),"stride_px":4,"excluded_border_px":32}

func exposure_control(exhibition: Node, value: float) -> bool:
	var children: Array[Node] = exhibition._lab_content.get_children()
	for index in range(children.size()-1):
		var row := children[index] as HBoxContainer
		var slider := children[index+1] as HSlider
		if row == null or slider == null or row.get_child_count() == 0:
			continue
		var title := row.get_child(0) as Label
		if title != null and title.text == "Presentation exposure":
			slider.value = value
			return true
	return false

func input_receipts(manifest: Dictionary) -> Array[Dictionary]:
	var paths: Dictionary = {"res://content/architecture/ossuary_conduit/environment.json":true,
		"res://scenes/laboratories/visual/exhibition.gd":true,
		"res://presentation/layered/inspection_environment.gd":true,
		"res://presentation/layered/shaders/layer_surface.gdshaderinc":true,
		"res://tests/visual/compositor-inspection-render.gd":true}
	for layer: Dictionary in manifest.layers:
		paths[str(layer.albedo)] = true
		for path: String in layer.get("maps",{}).values():
			paths[path] = true
	var names: Array = paths.keys()
	names.sort()
	var result: Array[Dictionary] = []
	for path: String in names:
		var file := FileAccess.open(path,FileAccess.READ)
		check(file != null, "authenticated input readable: " + path)
		if file == null:
			continue
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		while file.get_position() < file.get_length():
			digest.update(file.get_buffer(1024*1024))
		result.append({"path":path,"bytes":file.get_length(),"sha256":digest.finish().hex_encode()})
	return result

func _run() -> void:
	output = OS.get_environment("ES_VISUAL_EVIDENCE_DIR")
	if output.is_empty():
		output = ProjectSettings.globalize_path("user://inspection-evidence")
	DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() == "headless":
		print(JSON.stringify({"suite":"compositor-inspection-render","status":"SKIP","reason":"Actual display rendering is required."}))
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	root.size = SIZE
	root.scaling_3d_scale = 1.0
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	root.use_taa = false
	create_timer(180.0).timeout.connect(func(): check(false,"bounded witness completed",phase); finish())
	var exhibition = Scene.instantiate()
	root.add_child(exhibition)
	await settle()
	check(exhibition.ready_ok, "real exhibition source initialized")
	if not exhibition.ready_ok:
		finish()
		return
	exhibition.paused = true
	exhibition.set_presentation_visible(false)
	exhibition.set_quality("full")
	exhibition.compositor.set_camera_pan(Vector2.ZERO)
	exhibition.compositor.set_camera_zoom(1.0)
	exhibition.compositor.set_depth_enabled(false)
	exhibition.set_effects_enabled(false)
	exhibition.actor.visible = false
	observations["input_files"] = input_receipts(exhibition.current_manifest)

	# This reference is independent of the new inspection helper. A fresh neutral
	# Environment renders the same genuine source maps through the same carrier.
	var presentation: Environment = exhibition.world_environment.environment
	var reference := Environment.new()
	reference.background_mode = Environment.BG_COLOR
	reference.background_color = Color.BLACK
	reference.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	reference.ambient_light_color = Color.BLACK
	reference.ambient_light_energy = 0.0
	reference.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	reference.tonemap_exposure = 1.0
	reference.glow_enabled = false
	reference.fog_enabled = false
	reference.volumetric_fog_enabled = false
	reference.adjustment_enabled = false
	exhibition.world_environment.environment = reference
	exhibition.compositor.set_debug_view("normal")
	var normal_reference: Dictionary = await capture("01-normal-neutral-reference")
	exhibition.compositor.set_debug_view("depth")
	var depth_reference: Dictionary = await capture("02-depth-neutral-reference")

	# Preserve an actual adverse image of the original unsupervised map call.
	exhibition.world_environment.environment = presentation
	presentation.tonemap_mode = Environment.TONE_MAPPER_ACES
	presentation.tonemap_exposure = 1.7
	presentation.glow_enabled = true
	presentation.fog_enabled = true
	presentation.fog_density = 0.04
	presentation.volumetric_fog_enabled = true
	presentation.volumetric_fog_density = 0.015
	presentation.adjustment_enabled = true
	presentation.adjustment_brightness = 1.15
	exhibition.actor.visible = true
	exhibition.set_effects_enabled(true)
	exhibition.compositor.set_debug_view("normal")
	var contaminated: Dictionary = await capture("03-normal-presentation-contaminated")
	var adverse_difference: Dictionary = difference(normal_reference.pixels,contaminated.pixels)
	check(adverse_difference.mean_abs_rgb > 0.01, "adverse control actually changes encoded-map display",adverse_difference)
	observations["adverse_vs_neutral"] = adverse_difference

	check(exhibition.set_debug_view("normal"), "ordinary lab API enters normal inspection")
	check(exposure_control(exhibition,0.65), "actual exposure slider records a pending edit during inspection")
	exhibition.set_quality("performance")
	exhibition.set_quality("full")
	check(not exhibition.spatial_fx.fx_enabled and not exhibition.actor.visible, "local fog/refraction and actor are actually suppressed")
	var normal_actual: Dictionary = await capture("04-normal-neutral-inspection")
	var normal_difference: Dictionary = difference(normal_reference.pixels,normal_actual.pixels)
	check(normal_actual.sha256 == normal_reference.sha256, "normal inspection is byte-identical to the independent neutral reference",normal_difference)
	observations["normal_reference_vs_inspection"] = normal_difference
	check(exhibition.set_debug_view("depth"), "ordinary lab API switches to depth inspection")
	var depth_actual: Dictionary = await capture("05-depth-neutral-inspection")
	var depth_difference: Dictionary = difference(depth_reference.pixels,depth_actual.pixels)
	check(depth_actual.sha256 == depth_reference.sha256, "depth inspection is byte-identical to the independent neutral reference",depth_difference)
	observations["depth_reference_vs_inspection"] = depth_difference
	observations["inspection_state"] = exhibition.get_inspection_state()
	root.size = Vector2i(1920,1080)
	exhibition.set_presentation_visible(true)
	exhibition._lab.visible = true
	await capture("06-full-hd-laboratory",Vector2i(1920,1080))
	var note_rect: Rect2 = exhibition._inspection_note.get_global_rect()
	var panel_rect: Rect2 = exhibition._lab.get_global_rect()
	check(panel_rect.encloses(note_rect), "full-HD inspection note is visible inside the scroll panel", {"note":note_rect,"panel":panel_rect})
	check("Composited map data" in exhibition._inspection_note.text, "actual laboratory labels neutralized map display")
	observations["laboratory_layout"] = {"capture_px":[1920,1080],"note_rect":str(note_rect),"panel_rect":str(panel_rect),
		"note":exhibition._inspection_note.text,"surface_view":exhibition.telemetry.context.get("surface_view"),
		"inspection_active":exhibition.telemetry.context.get("inspection_active")}
	root.size = SIZE
	exhibition.set_presentation_visible(false)
	check(exhibition.set_debug_view("lit"), "return to Lit after calibrated inspections")
	check(presentation.tonemap_mode == Environment.TONE_MAPPER_ACES and is_equal_approx(presentation.tonemap_exposure,0.65), "pending presentation exposure and original tone mapping restored")
	check(presentation.glow_enabled and presentation.fog_enabled and presentation.volumetric_fog_enabled and presentation.adjustment_enabled, "requested presentation atmosphere and adjustment restored")
	check(exhibition.spatial_fx.fx_enabled and exhibition.actor.visible, "prior actor and requested effects visibility restored")
	await capture("07-lit-restored")
	observations["restored_state"] = exhibition.get_inspection_state()
	await exhibition.streamer.cancel_and_drain()
	exhibition.queue_free()
	finish()

func finish() -> void:
	if finished:
		return
	finished = true
	var report := {"suite":"compositor-inspection-render","checks":checks,"failures":failures,
		"source_commit_hint":OS.get_environment("GITHUB_SHA"),"engine":Engine.get_version_info(),
		"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),
		"display":DisplayServer.get_name(),"evidence_kind":"Actual unchanged Godot viewport PNG readbacks; no pixel postprocessing.",
		"observations":observations,"captures":captures,
		"limitations":["This is pixel correctness, not target GPU throughput.",
			"Authored coverage and texture filtering remain active; inspection is a composited map view.",
			"Emission inspection is a scaled response preview and clips above display white."]}
	var handle := FileAccess.open(output.path_join("compositor-inspection-render.json"),FileAccess.WRITE)
	if handle != null:
		handle.store_string(JSON.stringify(report,"\t"))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

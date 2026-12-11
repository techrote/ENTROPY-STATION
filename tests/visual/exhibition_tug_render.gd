extends SceneTree
## Actual integrated exterior, requested FX policy, data-view isolation and retirement.
const Scene = preload("res://scenes/laboratories/visual/exhibition.tscn")
const SIZE := Vector2i(1920,1080)
var checks: int = 0
var failures: Array[String] = []
var observations: Dictionary = {}
var captures: Array[Dictionary] = []
var output: String
var phase: String = "initializing"
var finished: bool = false

func _initialize() -> void:
	output = OS.get_environment("ES_VISUAL_EVIDENCE_DIR")
	if output.is_empty():
		output = ProjectSettings.globalize_path("user://tug-integration-evidence")
	call_deferred("_run")

func check(ok: bool,message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error("INTEGRATED TUG PIXELS: "+message)

func settle() -> void:
	for index in 5:
		await process_frame
		await RenderingServer.frame_post_draw

func capture(name: String,scene: Node) -> Dictionary:
	phase = name
	await settle()
	var pixels: Image = root.get_texture().get_image()
	check(pixels != null and not pixels.is_empty(),"actual native readback: "+name)
	if pixels == null or pixels.is_empty():
		pixels = Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGBA8)
		pixels.fill(Color.BLACK)
	pixels.convert(Image.FORMAT_RGBA8)
	check(pixels.get_size() == SIZE,"full-HD unscaled output: "+name)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(pixels.get_data())
	var hash: String = digest.finish().hex_encode()
	check(pixels.save_png(output.path_join(name+".png")) == OK,"save untouched actual pixels: "+name)
	captures.append({"file":name+".png","width":pixels.get_width(),"height":pixels.get_height(),
		"decoded_rgba8_sha256":hash,"environment_id":scene.current_manifest.environment_id,
		"surface_view":scene.get_inspection_state().view,"survey_tug":scene.get_survey_tug_statistics()})
	return {"pixels":pixels,"sha256":hash}

func difference(first: Image,second: Image,area: Rect2i) -> Dictionary:
	var region: Rect2i = area.intersection(Rect2i(Vector2i.ZERO,SIZE))
	var total: float = 0.0
	var changed: int = 0
	var count: int = 0
	for y in range(region.position.y,region.end.y,4):
		for x in range(region.position.x,region.end.x,4):
			var a: Color = first.get_pixel(x,y)
			var b: Color = second.get_pixel(x,y)
			var delta: float = (absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b))/3.0
			total += delta
			if delta > 0.0: changed += 1
			count += 1
	return {"sample_count":count,"changed_samples":changed,"mean_abs_rgb":total/float(maxi(count,1)),
		"region_px":[region.position.x,region.position.y,region.size.x,region.size.y],"stride_px":4}

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() == "headless":
		print(JSON.stringify({"suite":"exhibition-tug-render","status":"SKIP","reason":"Actual display is required."}))
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size = Vector2i.ZERO
	root.size = SIZE
	root.scaling_3d_scale = 1.0
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	root.use_taa = false
	create_timer(180.0).timeout.connect(func(): check(false,"bounded integration witness completed: "+phase); finish())
	var scene = Scene.instantiate()
	root.add_child(scene)
	await settle()
	check(scene.ready_ok,"real exhibition initialized")
	if not scene.ready_ok:
		finish()
		return
	scene.set_process(false)
	scene.paused = true
	var exterior: int = -1
	for index in scene.catalogue.size():
		if str(scene.catalogue[index].get("manifest","")).ends_with("/orbital_approach/environment.json"):
			exterior = index
	check(exterior >= 0,"selected exterior present")
	if exterior < 0:
		finish()
		return
	check(scene.load_environment_index(exterior),"real exterior user-flow loads tug")
	scene.set_quality("full")
	scene.set_survey_light(Vector3(-4,1,4),3.0)
	scene.mock.enabled = false
	scene.paused = false
	scene._process(0.25)
	scene.paused = true
	await capture("01-exterior-presentation",scene)
	check(scene.get_survey_tug_statistics().fixture_active,"ordinary presentation labels its authored fixture")

	scene.set_presentation_visible(false)
	scene.set_effects_enabled(false)
	var effects_off: Dictionary = await capture("02-exterior-effects-off",scene)
	var model: Node3D = scene.survey_tug.get("_model")
	check(model.visible,"Effects-off keeps hull visible in real scene")
	check(not model.get("_lamp").visible and not model.get("_main_core").visible and not scene.survey_tug.get("_fx").fx_enabled,"Effects-off suppresses all dedicated illumination/exhaust")
	check(model.get("_lamp_glass").material_override == model.get("_lamp_off_material"),"Effects-off uses nonluminous lamp glass")
	var screen: Vector2 = scene.camera.unproject_position(scene.survey_tug.get_presented_transform().origin)
	var viewport_rect: Rect2 = scene.camera.get_viewport().get_visible_rect()
	var pixel: Vector2 = (screen-viewport_rect.position)/viewport_rect.size*Vector2(SIZE)
	var region := Rect2i(Vector2i(pixel)-Vector2i(260,180),Vector2i(520,360))
	scene.survey_tug.set_render_enabled(false)
	var absent: Dictionary = await capture("03-exterior-without-tug-control",scene)
	var hull_difference: Dictionary = difference(effects_off.pixels,absent.pixels,region)
	check(hull_difference.changed_samples > 100 and hull_difference.mean_abs_rgb > 0.001,"actual Effects-off pixels retain the hull against an absent-craft control")
	observations["effects_off_hull_difference"] = hull_difference

	check(scene.set_debug_view("normal"),"actual map selector policy hides tug")
	scene.set_effects_enabled(true)
	scene.set_quality("performance")
	scene.set_quality("full")
	check(not scene.survey_tug.get("_model").visible and not scene.survey_tug.get("_fx").fx_enabled,"requested controls cannot expose craft during inspection")
	var diagnostic: Dictionary = await capture("04-exterior-normal-inspection",scene)
	scene.survey_tug.retire_environment()
	var no_craft: Dictionary = await capture("05-normal-with-retired-tug-reference",scene)
	check(diagnostic.sha256 == no_craft.sha256,"data-view pixels equal the actual fully retired craft reference")
	observations["inspection_vs_retired"] = difference(diagnostic.pixels,no_craft.pixels,Rect2i(32,32,1856,1016))
	check(scene.set_debug_view("lit") and scene.load_environment_index(exterior),"ordinary exterior restores after inspection")
	scene.paused = true
	check(scene.get_survey_tug_statistics().effects_enabled and scene.get_survey_tug_statistics().render_enabled,"pending FX/Lit visibility restores")
	await capture("06-exterior-lit-restored",scene)

	var aliases := {"main":"thruster:0","trim":"thruster:1"}
	check(scene.configure_survey_tug_source("test:render-exterior","physical:render-tug",aliases).accepted,"explicit external hull transport binds")
	var canonical_position: Vector3 = scene.compositor.art_to_sector(Vector3(2,-0.7,-0.4))
	var canonical_rotation: Quaternion = (scene._survey_tug_art_frame().basis*Basis(Quaternion(Vector3.UP,0.3))).get_rotation_quaternion()
	var completed := {"entity_id":"physical:render-tug","sector_id":"test:render-exterior","generation":1,
		"physics_domain":"3d","position_m":canonical_position,"orientation":canonical_rotation,
		"thrusters":{"actuations":[
			{"id":"thruster:0","fraction":0.55,"force_n":Vector3.RIGHT*100,"position_m":Vector3(-2.22,0.07,0)},
			{"id":"thruster:1","fraction":0.15,"force_n":Vector3.UP*10,"position_m":Vector3(0.65,-1.10,0.22)}]}}
	check(scene.submit_survey_tug_snapshot(completed,200,4).accepted,"completed hull fixture reaches real exhibition API")
	scene.mock.enabled = false
	scene.paused = false
	scene._process(1.0/30.0)
	scene.paused = true
	check(scene.survey_tug.get_presented_transform().origin.is_equal_approx(canonical_position),"completed hull canonical pose is displayed")
	check(scene.get_survey_tug_statistics().source_mode == "completed_snapshot_input","completed input is separately labelled")
	await capture("07-exterior-completed-hull-boundary",scene)
	observations["external_input_scope"] = "Constructed completed hull-basis record through the genuine API; no physics solver was run."
	check(scene.load_environment_index(0),"ordinary interior retires tug")
	check(not scene.get_survey_tug_statistics().active and scene.get_survey_tug_statistics().model.is_empty(),"interior has no retained hull")
	check(scene.get_survey_tug_statistics().exhaust.particle_capacity == 0,"interior has no retained nozzle particles")
	scene.set_presentation_visible(true)
	await capture("08-interior-after-retirement",scene)
	observations["retired"] = scene.get_survey_tug_statistics()
	await scene.streamer.cancel_and_drain()
	scene.queue_free()
	finish()

func finish() -> void:
	if finished: return
	finished = true
	var report := {"suite":"exhibition-tug-render","checks":checks,"failures":failures,
		"source_commit_hint":OS.get_environment("GITHUB_SHA"),"engine":Engine.get_version_info(),
		"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"captures":captures,"observations":observations,
		"evidence_kind":"Actual full-HD Godot viewport PNGs, unchanged after readback.",
		"limitations":["Software Vulkan correctness does not qualify target hardware throughput.",
			"Survey route is a visual fixture; external boundary sample is constructed test data, not a running solver."]}
	var handle := FileAccess.open(output.path_join("exhibition-tug-render.json"),FileAccess.WRITE)
	if handle != null: handle.store_string(JSON.stringify(report,"\t"))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

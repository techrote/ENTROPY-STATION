extends SceneTree
## Actual viewport capture; dummy/headless rendering never counts as a pixel witness.
const Scene = preload("res://scenes/laboratories/visual/exhibition.tscn")
const FrameTelemetry = preload("res://presentation/telemetry/frame_telemetry.gd")
var output: String = "user://visual_evidence"
var images: Array[Dictionary] = []
var failures: Array[String] = []
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	call_deferred("_run")
func settle(frames: int = 5) -> void:
	for index in frames:
		await process_frame
		await RenderingServer.frame_post_draw
func capture(name: String, purpose: String, exhibition: Node) -> void:
	await settle()
	var pixels: Image = root.get_texture().get_image()
	var path := output.path_join(name + ".png")
	if pixels == null or pixels.is_empty():
		failures.append("No viewport pixels: " + name)
		return
	var error := pixels.save_png(path)
	if error != OK:
		failures.append("Screenshot write failed %s: %s" % [name,error])
		return
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(pixels.get_data())
	var samples: Dictionary = {}
	for y in range(80,pixels.get_height()-80,17):
		for x in range(80,pixels.get_width()-80,17):
			samples[pixels.get_pixel(x,y).to_html(false)] = true
	images.append({"file":name+".png","purpose":purpose,
		"environment_id":exhibition.current_manifest.environment_id,
		"quality":exhibition.quality,"width":pixels.get_width(),"height":pixels.get_height(),
		"camera":{"projection":exhibition.camera.projection,"size":exhibition.camera.size,
			"fov":exhibition.camera.fov,"position_m":[exhibition.camera.position.x,exhibition.camera.position.y,exhibition.camera.position.z]},
		"decoded_pixel_sha256":digest.finish().hex_encode(),"sampled_colours":samples.size(),
		"compositor":exhibition.compositor.get_statistics()})
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("ES_EXHIBITION_RENDER=SKIP: headless dummy renderer has no pixel evidence")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var exhibition = Scene.instantiate()
	root.add_child(exhibition)
	await settle(3)
	if not exhibition.ready_ok:
		failures.append("Exhibition failed to initialize")
		_finish()
		return
	exhibition.paused = true
	exhibition.set_survey_light(Vector3(-4,1,4),3.0)
	for index in exhibition.catalogue.size():
		exhibition.load_environment_index(index)
		exhibition.paused = true
		exhibition.mock.position_m = Vector3(-6,-5.5,0)
		exhibition.actor.apply_snapshot(exhibition.mock.advance(0.0,Vector3.ZERO))
		exhibition.compositor.set_camera_pan(Vector2(.35,.06))
		await capture("%02d-%s" % [index+1,str(exhibition.current_manifest.environment_id).trim_prefix("es:")],"Integrated environment, live actor, spatial FX and normal/emissive response",exhibition)
	exhibition.load_environment_index(0)
	exhibition.paused = true
	exhibition.set_presentation_visible(false)
	exhibition.set_effects_enabled(false)
	exhibition.set_survey_light(Vector3(-8,2,4),7.0)
	await capture("relight-left","Directional local worklight from left; identical source artwork",exhibition)
	exhibition.set_survey_light(Vector3(8,2,4),7.0)
	await capture("relight-right","Directional local worklight from right; identical source artwork",exhibition)
	exhibition.compositor.set_debug_view("normal")
	await capture("normal-map","Authored source normal diagnostics; source geometry only",exhibition)
	exhibition.compositor.set_debug_view("emissive")
	await capture("emissive-map","Authored emission diagnostics",exhibition)
	exhibition.compositor.set_debug_view("depth")
	await capture("depth-map","Calibrated source depth offsets; reconstruction disabled",exhibition)
	exhibition.compositor.set_debug_view("lit")
	exhibition.compositor.set_layer_visible("foreground",false)
	await capture("foreground-hidden","Foreground inspection; transparency is independently authored",exhibition)
	exhibition.compositor.set_layer_visible("foreground",true)
	exhibition.set_effects_enabled(true)
	exhibition.set_presentation_visible(true)
	exhibition._lab.visible = true
	await capture("visual-laboratory","Accessible diagnostic controls alongside the ordinary presentation",exhibition)
	exhibition.set_presentation_visible(false)
	exhibition.set_effects_enabled(false)
	exhibition.compositor.set_debug_view("lit")
	exhibition.compositor.set_camera_pan(Vector2.ZERO)
	exhibition.mock.position_m = Vector3(-6,-5.5,0)
	exhibition.actor.apply_snapshot(exhibition.mock.advance(0.0,Vector3.ZERO))
	exhibition.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	exhibition.camera.size = 2.8
	exhibition.camera.position = Vector3(-6,-4.55,20)
	exhibition.camera.look_at(Vector3(-6,-4.55,0),Vector3.UP)
	exhibition.set_survey_light(Vector3(-4,-3,4),4.0)
	await capture("actor-closeup","Original live salvager model under a local survey light; diagnostic close view",exhibition)
	await exhibition.streamer.cancel_and_drain()
	exhibition.queue_free()
	_finish()
func _finish() -> void:
	var report := {"schema_version":1,"suite":"integrated_exhibition_render",
		"renderer":FrameTelemetry.get_renderer_identity(),"images":images,"failures":failures,
		"hardware_performance_acceptance":false,
		"limitations":["Rendered images establish visible output, not subjective art acceptance.",
			"Software timings do not qualify the target TITAN RTX platform.",
			"AI distant radiance has no invented auxiliary geometry."]}
	var handle := FileAccess.open(output.path_join("exhibition-render.json"),FileAccess.WRITE)
	if handle:
		handle.store_string(JSON.stringify(report,"  ")+"\n")
	print("ES_EXHIBITION_RENDER=" + JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)


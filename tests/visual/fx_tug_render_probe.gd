extends SceneTree
## Actual software/hardware viewport witness for one original live tug candidate.
## The external handoff below is an explicitly constructed contract fixture,
## not an imported physical solver or a claim of cumulative gameplay integration.

const SCENE=preload("res://scenes/laboratories/visual/exhibition.tscn")
const TUG=preload("res://presentation/exhibition/survey_tug.gd")
const TELEMETRY=preload("res://presentation/telemetry/frame_telemetry.gd")
const SIZE:=Vector2i(1920,1080)
const OCCLUDER: String="infrastructure"
var output: String=""
var stage: Node3D
var tug: Node3D
var checks: Array[Dictionary]=[]
var images: Array[Dictionary]=[]
var failures: Array[String]=[]
var occlusion: Dictionary={}

func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="): output=argument.trim_prefix("--output=")
	call_deferred("_run")

func _check(value: bool,label: String,observed: Variant=null) -> void:
	checks.append({"check":label,"passed":value,"observed":observed})
	if not value:
		failures.append(label)
		push_error("SURVEY TUG RENDER: "+label)

func _settle(frames: int=5) -> void:
	for index: int in frames:
		await process_frame
		await RenderingServer.frame_post_draw

func _capture(name: String,purpose: String) -> Image:
	await _settle()
	var pixels: Image=root.get_texture().get_image()
	_check(pixels!=null and not pixels.is_empty(),"actual viewport readback "+name)
	if pixels==null or pixels.is_empty():
		return Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGBA8)
	pixels.convert(Image.FORMAT_RGBA8)
	_check(pixels.get_size()==SIZE,"actual full-HD image "+name,[pixels.get_width(),pixels.get_height()])
	_check(pixels.save_png(output.path_join(name+".png"))==OK,"save "+name)
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(pixels.get_data())
	images.append({"file":name+".png","purpose":purpose,"dimensions_px":[pixels.get_width(),pixels.get_height()],
		"decoded_rgba8_sha256":hash.finish().hex_encode(),"captured_us":Time.get_ticks_usec(),
		"camera":{"projection":stage.camera.projection,"size_m":stage.camera.size,"fov_degrees":stage.camera.fov,
			"position_m":_array3(stage.camera.position)},
		"tug":tug.get_statistics()})
	return pixels

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		print("ES_SURVEY_TUG_RENDER=REFUSED_HEADLESS")
		quit(2)
		return
	root.size=SIZE
	root.content_scale_size=SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	stage=SCENE.instantiate()
	root.add_child(stage)
	await _settle(3)
	_check(stage.ready_ok,"integrated exhibition initializes")
	var exterior_index: int=-1
	for index: int in stage.catalogue.size():
		if str(stage.catalogue[index].get("id",""))=="es:orbital_approach" or str(stage.catalogue[index].get("manifest","")).contains("orbital_approach"):
			exterior_index=index
	_check(exterior_index>=0,"selected exterior exists")
	if not stage.ready_ok or exterior_index<0:
		_finish()
		return
	_check(stage.load_environment_index(exterior_index),"selected open-truss pack loads")
	stage.paused=true
	stage.mock.enabled=false
	stage.actor.visible=false
	stage.set_presentation_visible(false)
	stage.set_quality("balanced")
	stage.compositor.set_camera_pan(Vector2.ZERO)
	stage.set_survey_light(Vector3(-4,2,5),2.8)
	tug=TUG.new()
	tug.automatic_presentation=false
	root.add_child(tug)
	var origin: Vector3=stage.compositor.art_to_sector(Vector3.ZERO)
	var frame:=Transform3D(Basis(stage.compositor.art_to_sector(Vector3.RIGHT)-origin,
		stage.compositor.art_to_sector(Vector3.UP)-origin,
		stage.compositor.art_to_sector(Vector3.BACK)-origin),origin)
	_check(tug.configure_environment(stage.current_manifest,frame)["accepted"],"original tug fixture configures in exact art frame")
	tug.advance_presentation(1.5)
	await _capture("01-exterior-survey","Original live SILT-9 fixture in the selected full-HD orbital art; all environment and tug effects enabled.")
	var pose: Transform3D=tug.get_presented_transform()
	stage.camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	stage.camera.size=4.2
	stage.camera.position=pose.origin+Vector3(0,0.8,16)
	stage.camera.look_at(pose.origin+Vector3(0,0.15,0),Vector3.UP)
	stage.set_survey_light(pose.origin+Vector3(-2,3,4),3.4)
	await _capture("02-survey-tug-closeup","Diagnostic live-model close view: weathered hull, repair straps, exposed couplings, lamp and two distinct nozzle throats.")
	var fixture_record: Dictionary=_contract_record(pose,1)
	var original: Dictionary=fixture_record.duplicate(true)
	var result: Dictionary=tug.submit_completed_snapshot(fixture_record,1,1)
	_check(result.get("accepted",false) and result.get("fixture_retired",false),"rendered constructed hull input retires authored route")
	_check(fixture_record==original,"rendered handoff leaves input immutable")
	tug.advance_presentation(1.0)
	await _capture("03-completed-pose-zero-throttle","Same completed hull pose with absent actuations; both exhausts and nozzle illumination shut down. Input is a constructed contract fixture, not physical simulation.")
	var held: Transform3D=tug.get_presented_transform()
	tug.advance_presentation(5.0)
	_check(tug.get_presented_transform().is_equal_approx(held),"rendered completed pose holds without extrapolation")
	# Pixel qualification isolates the selected, real cutout coupling layer. The
	# entire tug remains live geometry behind it; no custom occlusion overlay exists.
	stage.compositor.configure_camera(stage.camera,16.0/9.0)
	stage.compositor.set_camera_pan(Vector2.ZERO)
	stage.set_effects_enabled(false)
	tug.set_effects_enabled(false)
	_check(tug.get("_model").get("_lamp_glass").material_override==tug.get("_model").get("_lamp_off_material"),"actual FX-off suppresses lamp glass emission without allocating a material")
	stage.world_environment.environment.glow_enabled=false
	stage.world_environment.environment.volumetric_fog_enabled=false
	stage.world_environment.environment.fog_enabled=false
	_disable_shadows(tug)
	var mask: Image=Image.load_from_file("res://content/architecture/orbital_approach/infrastructure.png")
	var source_pixel: Vector2i=_find_coupling(mask)
	_check(source_pixel.x>=0,"authored near coupling has an opaque interior",source_pixel)
	if source_pixel.x>=0:
		var behind: Vector3=_world_at_pixel(Vector2(source_pixel)+Vector2(0.5,0.5),-3.0)
		var rotation:=Quaternion(Vector3.UP,0.22)
		fixture_record=_contract_record(Transform3D(Basis(rotation),behind),2)
		_check(tug.submit_completed_snapshot(fixture_record,2,2)["accepted"],"completed fixture moves behind actual near machinery")
		tug.advance_presentation(0.5)
		stage.set_survey_light(behind+Vector3(1,2,4),3.0)
		var baseline_on: Image
		var baseline_off: Image
		var tug_on: Image
		var tug_off: Image
		tug.set_render_enabled(false)
		stage.compositor.set_layer_visible(OCCLUDER,true)
		baseline_on=await _capture("04-occlusion-background-layer-on","Exact baseline with real near coupling and hidden tug; effects and shadows suppressed only for differential qualification.")
		stage.compositor.set_layer_visible(OCCLUDER,false)
		baseline_off=await _capture("05-occlusion-background-layer-off","Matched baseline with the independently authored near coupling layer hidden.")
		tug.set_render_enabled(true)
		tug_off=await _capture("06-tug-near-layer-hidden","Live tug at z=-3m; coupling layer hidden to expose its full projected contribution.")
		stage.compositor.set_layer_visible(OCCLUDER,true)
		tug_on=await _capture("07-tug-behind-near-coupling","Same live hull pose behind the selected cutout coupling at z=-0.8m. Partial occlusion is expected; the entire vessel need not disappear.")
		occlusion=_measure_occlusion(baseline_on,baseline_off,tug_on,tug_off,behind)
		occlusion["source_mask_pixel"]=[source_pixel.x,source_pixel.y]
		occlusion["source_alpha"]=mask.get_pixelv(source_pixel).a
		occlusion["hull_origin_sector_m"]=_array3(behind)
		occlusion["occluding_layer"]=OCCLUDER
		occlusion["occluding_nominal_z_m"]=-0.8
		occlusion["hull_nominal_art_z_m"]=-3.0
		_check(int(occlusion["potential_hull_samples"])>200,"live hull is present in the matched unobstructed view",occlusion)
		_check(int(occlusion["occluded_samples"])>20,"real cutout machinery occludes part of the live hull",occlusion)
		_check(int(occlusion["surviving_samples"])>100,"open structure preserves visible hull around the occluder",occlusion)
		# Effective non-Lit suppression must remove the entire craft and preserve FX-off.
		tug.set_render_enabled(false)
		var hidden: Image=await _capture("08-effective-data-view-suppression","Presentation visibility suppression removes the hull without rewriting requested FX-off state.")
		var suppression: Dictionary=_measure_same(baseline_on,hidden)
		_check(int(suppression["changed_samples"])==0,"effective data-view suppression restores the exact background",suppression)
		tug.set_render_enabled(true)
		_check(not tug.get_statistics()["effects_enabled"] and not tug.get_statistics()["exhaust"]["enabled"],"visibility restoration retains requested FX-off state")
	var resources_before: Dictionary=tug.get_statistics()
	tug.retire_environment()
	await _settle(2)
	var resources_after: Dictionary=tug.get_statistics()
	_check(resources_after["exhaust"]["region_count"]==0 and resources_after["exhaust"]["particle_capacity"]==0 and resources_after["model"].is_empty(),"actual rendered retirement releases live tug and exhaust nodes")
	occlusion["resources_before_retirement"]=resources_before
	occlusion["resources_after_retirement"]=resources_after
	await stage.streamer.cancel_and_drain()
	stage.queue_free()
	tug.queue_free()
	await process_frame
	_finish()

func _contract_record(pose: Transform3D,generation: int) -> Dictionary:
	return {"entity_id":"render-contract-fixture:survey-tug","sector_id":str(tug.get_statistics()["sector_id"]),
		"generation":generation,"physics_domain":"3d","position_m":pose.origin,
		"orientation":pose.basis.get_rotation_quaternion(),"thrusters":{"actuations":[]},
		"authority":false,"fixture_label":"Constructed exact-shape physical snapshot boundary test; no sibling solver."}

func _find_coupling(mask: Image) -> Vector2i:
	var selected:=Vector2i(-1,-1)
	var best: float=1e20
	if mask==null or mask.is_empty(): return selected
	for y: int in range(640,830,3):
		for x: int in range(170,285,3):
			var opaque: bool=true
			for dy: int in range(-2,3):
				for dx: int in range(-2,3):
					if mask.get_pixel(x+dx,y+dy).a<0.98: opaque=false
			var score: float=Vector2(x-220,y-735).length_squared()
			if opaque and score<best:
				best=score
				selected=Vector2i(x,y)
	return selected

func _world_at_pixel(pixel: Vector2,art_z: float) -> Vector3:
	var rect: Rect2=stage.camera.get_viewport().get_visible_rect()
	var logical: Vector2=rect.position+pixel/Vector2(SIZE)*rect.size
	var origin: Vector3=stage.camera.project_ray_origin(logical)
	var direction: Vector3=stage.camera.project_ray_normal(logical)
	var plane_origin: Vector3=stage.compositor.art_to_sector(Vector3(0,0,art_z))
	var normal: Vector3=(stage.compositor.art_to_sector(Vector3.BACK)-stage.compositor.art_to_sector(Vector3.ZERO)).normalized()
	return origin+direction*(normal.dot(plane_origin-origin)/normal.dot(direction))

func _measure_occlusion(base_on: Image,base_off: Image,on: Image,off: Image,center: Vector3) -> Dictionary:
	var screen: Vector2=stage.camera.unproject_position(center)
	var rect: Rect2=stage.camera.get_viewport().get_visible_rect()
	var pixel: Vector2=(screen-rect.position)/rect.size*Vector2(on.get_size())
	var bounds:=Rect2i(Vector2i(pixel)-Vector2i(190,125),Vector2i(380,250)).intersection(Rect2i(Vector2i.ZERO,SIZE))
	var potential: int=0
	var occluded: int=0
	var surviving: int=0
	for y: int in range(bounds.position.y,bounds.end.y,2):
		for x: int in range(bounds.position.x,bounds.end.x,2):
			var no_layer: float=_difference(off.get_pixel(x,y),base_off.get_pixel(x,y))
			if no_layer<0.04: continue
			potential+=1
			var with_layer: float=_difference(on.get_pixel(x,y),base_on.get_pixel(x,y))
			if with_layer<0.008: occluded+=1
			if with_layer>0.03: surviving+=1
	return {"potential_hull_samples":potential,"occluded_samples":occluded,"surviving_samples":surviving,
		"sample_stride_px":2,"roi_xywh":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y],
		"method":"Four matched images subtract background with/without the same real cutout layer; no synthetic actor-colour assumptions.",
		"thresholds":{"potential_rgb_mean":0.04,"occluded_rgb_mean_max":0.008,"visible_rgb_mean_min":0.03},
		"claim":"Partial depth-tested occlusion of the live model, not complete vessel hiding."}

func _measure_same(first: Image,second: Image) -> Dictionary:
	var count: int=0
	var changed: int=0
	for y: int in range(0,SIZE.y,4):
		for x: int in range(0,SIZE.x,4):
			count+=1
			if _difference(first.get_pixel(x,y),second.get_pixel(x,y))>0.003: changed+=1
	return {"sample_count":count,"changed_samples":changed,"sample_stride_px":4,"mean_rgb_change_threshold":0.003}

func _difference(a: Color,b: Color) -> float:
	return (absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b))/3.0

func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children(): _disable_shadows(child)

func _finish() -> void:
	var sources: Array[Dictionary]=[]
	for path: String in ["res://presentation/exhibition/survey_tug.gd","res://presentation/exhibition/survey_tug_model.gd",
		"res://presentation/exhibition/survey_tug_weather.gdshader","res://presentation/fx/sibling_event_adapter.gd",
		"res://tests/visual/fx_tug_render_probe.gd","res://content/architecture/orbital_approach/environment.json",
		"res://content/architecture/orbital_approach/infrastructure.png"]:
		sources.append({"path":path,"sha256":FileAccess.get_sha256(path)})
	var receipt: Dictionary={"schema_version":1,"status":"PASS" if failures.is_empty() else "FAIL",
		"renderer":TELEMETRY.get_renderer_identity(),"checks":checks,"check_count":checks.size(),"failures":failures,
		"images":images,"occlusion":occlusion,"source_files":sources,"git_commit_hint":OS.get_environment("GITHUB_SHA"),
		"observed_physical_contract":TUG.ADAPTER.OBSERVED_PHYSICAL_COMMIT,
		"selected_art_commit":"b8248b26d8aedca0d6ef383037e4124ca4be5306",
		"selected_art_subtree":"eca045bd695c965b425ec247cbc74977ce17eafa",
		"physical_simulation_integration":false,"hardware_performance_acceptance":"NOT_CLAIMED",
		"limitations":["One original presentation candidate; subjective selection remains with owner.",
			"External records in this rendered test are constructed exact-contract fixtures.",
			"Occlusion comparison disables effects, work lamp and geometry shadows to isolate real layer depth.",
			"Software Vulkan pixels establish correctness; they do not qualify target GPU throughput."]}
	var file:=FileAccess.open(output.path_join("tug_render.json"),FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(receipt,"\t")+"\n")
	var html: String="<!doctype html><meta charset=utf-8><title>SILT-9 live tug evidence</title><style>body{background:#0d1114;color:#d7d5c9;font:16px system-ui;max-width:1400px;margin:2rem auto;padding:1rem}img{width:100%;height:auto}figure{margin:2rem 0}figcaption{padding:.5rem}a{color:#a2c4cd}</style><h1>SILT-9 — original live survey tug</h1><p>Actual selected-exterior viewport images. Fixture records are labelled; no physical solver is imported. Software rendering is never target hardware acceptance.</p><p><a href=tug_render.json>Exact source, pixels, checks and resource receipts</a></p>"
	for item: Dictionary in images:
		html+="<figure><img src=\""+item["file"]+"\"><figcaption>"+item["purpose"]+"</figcaption></figure>"
	var page:=FileAccess.open(output.path_join("index.html"),FileAccess.WRITE)
	if page: page.store_string(html)
	print("ES_SURVEY_TUG_RENDER="+JSON.stringify({"status":receipt["status"],"checks":checks.size(),"failures":failures,"occlusion":occlusion}))
	quit(0 if failures.is_empty() else 1)

static func _array3(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

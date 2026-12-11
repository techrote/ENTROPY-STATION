extends SceneTree
const Renderer = preload("res://presentation/layered/layered_environment.gd")
const Spatial = preload("res://presentation/spatial_006/spatial_stage.gd")
const IDS := ["low_bell_bunks","inversion_clinic","white_keel_yard","brine_conservatory","cartographers_wake"]
var checks: Array[Dictionary] = []
var captures: Array[String] = []
var _output := "res://out/spatial006/framing-render"
func _initialize() -> void:
	root.size=Vector2i(1920,1080)
	call_deferred("run")
func check(name: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"name":name,"ok":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+name)
func render_frames(count: int = 4) -> void:
	for index in count:
		await process_frame
		await RenderingServer.frame_post_draw
func capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var picture:=root.get_texture().get_image()
	var path:=_output.path_join(name+".png")
	if picture.save_png(path)==OK: captures.append(path)
func run() -> void:
	root.size=Vector2i(1920,1080)
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): _output=arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(_output)
	if DisplayServer.get_name()=="headless":
		push_error("Framing evidence requires actual rendering.")
		quit(2)
		return
	var world:=Node3D.new()
	root.add_child(world)
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("#131a20")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color(0.85,0.89,0.93)
	environment.environment.ambient_light_energy=.7
	world.add_child(environment)
	var camera:=Camera3D.new()
	camera.current=true
	world.add_child(camera)
	var renderer: Node3D=Renderer.new()
	world.add_child(renderer)
	var stage: Node3D=Spatial.new()
	world.add_child(stage)
	stage.call("set_enabled_input",false)
	for id in IDS:
		var render_load: Dictionary=renderer.call("load_manifest","res://content/environments_006/%s/environment.json"%id)
		check(id+":rendered_manifest_load",render_load.ok,render_load)
		if not render_load.ok: continue
		renderer.call("configure_camera",camera,16.0/9.0)
		var load: Dictionary=stage.call("load_layout","res://content/spatial_006/%s.json"%id,renderer)
		check(id+":spatial_load",load.ok,load)
		if not load.ok: continue
		var immediate: Dictionary=stage.call("get_actor_framing")
		check(id+":first_frame_full_actor_bounds",immediate.fully_inside,immediate)
		await render_frames()
		await capture(id+"-spawn")
		var layout: Dictionary=stage.call("get_layout")
		var route: Array=layout.surfaces[0].points_px
		var px_per_m: float=float(layout.image_size_px[0])/float(layout.extent_m[0])
		var radius_px: float=float(layout.actor.radius_m)*px_per_m
		for side in ["left","right"]:
			var first: Array=route[0] if side=="left" else route[-2]
			var last: Array=route[1] if side=="left" else route[-1]
			var x: float=float(route[0][0])+radius_px+px_per_m*0.08 if side=="left" else float(route[-1][0])-radius_px-px_per_m*0.08
			var y: float=lerpf(float(first[1]),float(last[1]),(x-float(first[0]))/(float(last[0])-float(first[0])))-8.0
			var position: Vector3=stage.call("pixel_to_art",Vector2(x,y),float(layout.actor.z_m))
			var pose: Dictionary=stage.call("get_actor_pose")
			pose.position_art_m=[position.x,position.y,position.z]
			pose.crouching=false
			var restored: Dictionary=stage.call("restore_actor_pose",pose)
			check(id+":"+side+"_edge_pose_valid",restored.ok,restored)
			stage.call("set_fixture_controls",Vector2.LEFT if side=="left" else Vector2.RIGHT)
			for tick in 24: await physics_frame
			stage.call("clear_fixture_controls")
			await render_frames()
			var framing: Dictionary=stage.call("get_actor_framing")
			check(id+":"+side+"_edge_full_actor_bounds",framing.fully_inside,framing)
			await capture(id+"-"+side)
		if id=="low_bell_bunks":
			var pose: Dictionary=stage.call("get_actor_pose")
			var upper: Vector3=stage.call("pixel_to_art",Vector2(1430,235),-1.1)
			pose.position_art_m=[upper.x,upper.y,upper.z]
			pose.crouching=true
			pose.lane="stairs"
			var restored: Dictionary=stage.call("restore_actor_pose",pose)
			check("low_bell:upper_bunk_pose_valid",restored.ok,restored)
			stage.call("set_fixture_controls",Vector2.ZERO,true)
			await render_frames()
			var framing: Dictionary=stage.call("get_actor_framing")
			check("low_bell:crouched_bunk_actor_fully_framed",framing.fully_inside,framing)
			await capture("low_bell_bunks-upper-bunk")
			stage.call("clear_fixture_controls")
		stage.call("clear_layout")
		await process_frame
	var failed:=0
	for item in checks:
		if not item.ok: failed+=1
	check("actual_framebuffer_1920x1080",root.get_texture().get_size()==Vector2(1920,1080),root.get_texture().get_size())
	failed=0
	for item in checks:
		if not item.ok: failed+=1
	var report: Dictionary={"suite":"ES006-rendered-actor-framing","engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"viewport_px":[root.size.x,root.size.y],"passed":checks.size()-failed,"failed":failed,"checks":checks,"captures":captures,"claim":"Rendered spatial framing and source-exposure correctness; software rendering is not owner GPU performance evidence."}
	var file:=FileAccess.open(_output.path_join("framing.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	print("ES006_FRAMING_RESULT ",checks.size()-failed,"/",checks.size()," passed")
	quit(1 if failed else 0)

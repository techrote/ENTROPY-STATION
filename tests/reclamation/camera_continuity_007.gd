extends SceneTree
## Isolated presentation probe: a synthetic nonphysical target tests fractional
## camera/parallax math. This is not a gameplay motion or hardware FPS claim.

const CameraScript := preload("res://presentation/reclamation/reclamation_camera.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage := Node2D.new()
	root.add_child(stage)
	var target := Node2D.new()
	target.position = Vector2(3000.0,1300.0)
	stage.add_child(target)
	var camera := CameraScript.new()
	stage.add_child(camera)
	camera.set_process(false)
	camera.zoom = Vector2.ONE
	camera.apply_profile({"zoom":1.0,"response":6.5,"lookahead_seconds":0.0,"lookahead_limit":0.0,"vertical_bias":0.0})
	camera.set_target(target)
	await process_frame
	var previous: Vector2 = camera.global_position
	var previous_parallax: Vector2 = (previous-Vector2(3072.0,1280.0))*0.09
	var nonzero := 0
	var parallax_nonzero := 0
	var maximum_step := 0.0
	var minimum_step := INF
	var monotonic := true
	var accumulated := 0.0
	var dt := 1.0/120.0
	for index in range(1800):
		target.position.x += 0.06*dt
		camera._process(dt)
		var current: Vector2 = camera.global_position
		var step := current.x-previous.x
		var parallax: Vector2 = (current-Vector2(3072.0,1280.0))*0.09
		if index>=300:
			if step>0.0:
				nonzero+=1
				minimum_step=minf(minimum_step,step)
			maximum_step=maxf(maximum_step,absf(step))
			accumulated+=step
			if step<0.0:monotonic=false
			if parallax.x>previous_parallax.x:parallax_nonzero+=1
		previous=current
		previous_parallax=parallax
	var snap_transforms := bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_transforms_to_pixel",false))
	var snap_vertices := bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_vertices_to_pixel",false))
	var handoff := _test_handoff(camera,stage)
	var passed := nonzero>=1450 and parallax_nonzero>=1450 and monotonic and maximum_step<0.01 and accumulated>0.5 and not snap_transforms and not snap_vertices and bool(handoff.pass)
	var report := {"schema":"es007.camera-continuity.v2","pass":passed,"scope":"isolated production Camera2D algorithm; synthetic nonphysical targets; no hardware FPS or gameplay motion claim","target_speed_px_s":0.06,"sample_rate_hz":120,"warmup_steps":300,"observed_steps":1500,"positive_camera_steps":nonzero,"positive_parallax_steps":parallax_nonzero,"minimum_positive_step_px":minimum_step,"maximum_step_px":maximum_step,"camera_travel_px":accumulated,"monotonic":monotonic,"parallax_factor":0.09,"snap_transforms":snap_transforms,"snap_vertices":snap_vertices,"handoff":handoff,"rapier_solver_num_threads":ProjectSettings.get_setting("physics/rapier/solver/num_threads",-1),"engine":Engine.get_version_info().string}
	print("ES007_CAMERA_CONTINUITY "+JSON.stringify(report))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var path := argument.trim_prefix("--report=")
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file!=null:file.store_string(JSON.stringify(report,"\t")+"\n")
	quit(0 if passed else 1)

func _test_handoff(camera: Camera2D, stage: Node2D) -> Dictionary:
	camera.world_bounds = Rect2(-50000,-50000,100000,100000)
	camera.apply_profile({"zoom":1.0,"response":3.8,"lookahead_seconds":0.0,"vertical_bias":0.0,"handoff_mode":"instant"})
	var first := Node2D.new()
	stage.add_child(first)
	var second := Node2D.new()
	second.position = Vector2(3000,0)
	stage.add_child(second)
	camera.set_target(first)
	camera.apply_profile({"handoff_mode":"calm"})
	camera.set_target(second)
	var maximum_handoff_step := 0.0
	var dt := 1.0/120.0
	for index in range(600):
		var previous: Vector2 = camera.global_position
		camera._process(dt)
		maximum_handoff_step = maxf(maximum_handoff_step,camera.global_position.distance_to(previous))
	var calm_error: float = camera.global_position.distance_to(second.global_position)
	camera.apply_profile({"handoff_mode":"instant"})
	camera.set_target(first)
	var instant_error: float = camera.global_position.distance_to(first.global_position)
	camera.apply_profile({"handoff_mode":"calm"})
	camera.set_target(second)
	# 15 m/s craft speed in the 64 px/m world. A calm handoff toward a
	# moving craft must converge rather than remain capped below its speed.
	var previous_error := INF
	var end_error := INF
	for index in range(1200):
		second.position.x += 960.0*dt
		camera._process(dt)
		if index==960:previous_error=camera.global_position.distance_to(second.global_position)
		end_error=camera.global_position.distance_to(second.global_position)
	var passed: bool = maximum_handoff_step<=7.501 and calm_error<10.0 and instant_error<0.001 and end_error<270.0 and end_error<=previous_error+1.0 and not camera._handoff_active
	return {"pass":passed,"calm_stationary_cap_px_s":900.0,"calm_maximum_step_px":maximum_handoff_step,"calm_settled_error_px":calm_error,"explicit_instant_error_px":instant_error,"moving_target_speed_px_s":960.0,"moving_handoff_duration_s":10.0,"moving_target_lag_at_8s_px":previous_error,"moving_target_lag_at_10s_px":end_error,"handoff_finished":not camera._handoff_active,"ordinary_tracking_cap":"none"}

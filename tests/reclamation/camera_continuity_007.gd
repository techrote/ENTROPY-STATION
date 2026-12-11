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
	var passed := nonzero>=1450 and parallax_nonzero>=1450 and monotonic and maximum_step<0.01 and accumulated>0.5 and not snap_transforms and not snap_vertices
	var report := {"schema":"es007.camera-continuity.v1","pass":passed,"scope":"isolated production Camera2D algorithm; synthetic nonphysical target; no hardware FPS or gameplay motion claim","target_speed_px_s":0.06,"sample_rate_hz":120,"warmup_steps":300,"observed_steps":1500,"positive_camera_steps":nonzero,"positive_parallax_steps":parallax_nonzero,"minimum_positive_step_px":minimum_step,"maximum_step_px":maximum_step,"camera_travel_px":accumulated,"monotonic":monotonic,"parallax_factor":0.09,"snap_transforms":snap_transforms,"snap_vertices":snap_vertices,"engine":Engine.get_version_info().string}
	print("ES007_CAMERA_CONTINUITY "+JSON.stringify(report))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var path := argument.trim_prefix("--report=")
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var file := FileAccess.open(path,FileAccess.WRITE)
			if file!=null:file.store_string(JSON.stringify(report,"\t")+"\n")
	quit(0 if passed else 1)

extends "res://tests/reclamation/route_qualification.gd"
## Render the actual admitted-control Milestone A route. This inherits the
## cumulative route instead of introducing a separate actor or scripted poses.

var image_directory := "user://es007/render-route"
var rendered_frames: Array = []
var pending_captures: Array = []

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			image_directory = argument.trim_prefix("--output=")
	output = image_directory.path_join("rendered-route.json")
	DirAccess.make_dir_recursive_absolute(image_directory)
	_run.call_deferred()

func _record(label: String, passed: bool, evidence: Dictionary={}) -> bool:
	var result := super._record(label,passed,evidence)
	if passed:
		var frames := {
			"ordinary game starts with real Rapier2D and four actors":["01-ordinary-approach","ship"],
			"real contact constrained spacecraft dock":["02-physical-berth","ship"],
			"power creates real gravity and light":["03-powered-interior","drone"],
			"distinct rolling actor traverses physical gallery":["04-rolling-gallery","gyro"],
			"mid-route restore preserves chosen actor and world authorities":["05-restored-world","drone"]
		}
		if frames.has(label):
			pending_captures.append({"name":frames[label][0],"actor":frames[label][1],"gate":label})
	return result

func _fly(id: String, point: Vector2, options: Dictionary={}) -> bool:
	# Pause only the test's next request, not simulation. Select the actual actor
	# through the owner-facing route and let its smooth camera settle before capture.
	for request in pending_captures:
		var previous_id: String = game.fleet.selected_id
		game.select_actor(String(request.actor))
		await pilot.hold(game.fleet,String(request.actor),{"move":Vector2.ZERO,"assistance":"vector"},60)
		await _capture(String(request.name),String(request.gate))
		game.select_actor(previous_id)
	pending_captures.clear()
	return await super._fly(id,point,options)

func _capture(name_value: String, gate: String) -> void:
	await RenderingServer.frame_post_draw
	var frame: Image = root.get_texture().get_image()
	var path := image_directory.path_join(name_value+".png")
	var error := frame.save_png(path)
	var entry := {"gate":gate,"path":path,"error":error,"size":[frame.get_width(),frame.get_height()],"selected_actor":game.fleet.selected_id,"physical_tick":game.tick,"scope":"actual cumulative game after admitted physical controls, no actor pose writes","renderer":RenderingServer.get_current_rendering_method(),"hardware_acceptance":false}
	rendered_frames.append(entry)
	var file := FileAccess.open(image_directory.path_join("rendered-frames.json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(rendered_frames,"\t")+"\n")
	print("ES007_RENDERED_FRAME "+JSON.stringify(entry))

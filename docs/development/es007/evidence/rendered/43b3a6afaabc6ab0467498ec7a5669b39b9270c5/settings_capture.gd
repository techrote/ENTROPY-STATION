extends SceneTree
## Read-only ordinary UI capture through a real F2 input event.
const Game := preload("res://scripts/reclamation/game.gd")
var output_directory := "/home/agent/es007-recovery/final-art-evidence/settings"

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):output_directory=argument.trim_prefix("--output=")
	_run.call_deferred()

func _run() -> void:
	var game := Game.new()
	game.save_slot="user://es007/tests/settings-capture-43b3a6af.json"
	game.auto_resume_enabled=false
	root.add_child(game)
	await create_timer(2.0).timeout
	var press := InputEventKey.new()
	press.physical_keycode=KEY_F2
	press.keycode=KEY_F2
	press.pressed=true
	Input.parse_input_event(press)
	await process_frame
	var release := InputEventKey.new()
	release.physical_keycode=KEY_F2
	release.keycode=KEY_F2
	release.pressed=false
	Input.parse_input_event(release)
	await create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(output_directory)
	var frame := root.get_texture().get_image()
	var result := frame.save_png(output_directory.path_join("07-flight-deck-settings.png"))
	var accepted: bool = game.ready_ok and game.hud.settings_panel.visible and paused and result==OK
	var report := {"source_commit":"43b3a6afaabc6ab0467498ec7a5669b39b9270c5","pass":accepted,"input":"actual KEY_F2 press/release routed by ordinary application","settings_visible":game.hud.settings_panel.visible,"world_paused":paused,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"hardware_acceptance":false,"image":"07-flight-deck-settings.png","image_sha256":FileAccess.get_sha256(output_directory.path_join("07-flight-deck-settings.png")),"dimensions":[frame.get_width(),frame.get_height()]}
	var file := FileAccess.open(output_directory.path_join("settings-capture.json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(report,"\t")+"\n")
	print("ES007_SETTINGS_CAPTURE "+JSON.stringify(report))
	quit(0 if accepted else 1)

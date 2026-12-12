extends SceneTree
## Ordinary keyboard, pause, restart and deliberate archive qualification.
const Game=preload("res://scripts/reclamation/game.gd")
var game:Node2D
var checks:Array=[]
var output_directory:String="user://es007/configuration-review"
var previous_settings:String=""
var had_settings:bool=false

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):output_directory=argument.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output_directory)
	_run.call_deferred()

func _key(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.keycode=code;event.pressed=pressed
	Input.parse_input_event(event)

func _tap(code:Key) -> void:
	_key(code,true);await process_frame;_key(code,false);await process_frame

func _frames(count:int) -> void:
	for _i in count:await process_frame

func _check(name:String,condition:bool,detail:Dictionary={}) -> void:
	checks.append({"case":name,"passed":condition,"detail":detail})
	print("ES007_UI_GATE "+JSON.stringify(checks.back()))

func _run() -> void:
	had_settings=FileAccess.file_exists(Game.SETTINGS_PATH)
	if had_settings:previous_settings=FileAccess.get_file_as_string(Game.SETTINGS_PATH)
	game=Game.new();game.auto_resume_enabled=false;game.save_slot="user://es007/tests/configuration-"+output_directory.sha256_text().substr(0,16)+".json";root.add_child(game);Engine.max_fps=0
	await _frames(10)
	_check("ordinary scene ready",game.ready_ok and game.backend_class=="RapierPhysicsServer2D")
	if not game.ready_ok:_finish();return
	var starting_generation:int=game.fleet.authority_generation
	_key(KEY_W,true);await _frames(8)
	await _tap(KEY_F2)
	_key(KEY_W,false);await _frames(3)
	var paused_tick:int=game.tick
	var paused_pose:Transform2D=game.fleet.actor("ship").global_transform
	var paused_world:Dictionary=game.snapshot()
	await _frames(8)
	_check("F2 opens ordinary settings and pauses physical authority",paused and game.hud.settings_panel.visible and game.tick==paused_tick and game.fleet.actor("ship").global_transform==paused_pose,{"tick":game.tick,"paused_tick":paused_tick})
	var after_pause:Dictionary=game.snapshot()
	var world_frozen:bool=true
	for key in ["simulation","machinery","inventory","habitat_metadata"]:
		if paused_world[key]!=after_pause[key]:world_frozen=false
	_check("paused world preserves habitat resources machinery and all actor state",world_frozen and paused_world.fleet.actors==after_pause.fleet.actors and paused_world.fleet.attachments==after_pause.fleet.attachments)
	var cleared:bool=true
	for actor in game.fleet.actors.values():
		if not actor._command.is_empty():cleared=false
	_check("opening menu expires input lease and clears queued controls",cleared and game.fleet.authority_generation>starting_generation,{"generation_before":starting_generation,"generation_after":game.fleet.authority_generation})
	_check("keyboard focus starts on flight assistance",root.gui_get_focus_owner()==game.hud.labels.assistance)
	var panel:Rect2=game.hud.settings_panel.get_global_rect()
	_check("settings panel fits 1920 by1080 canvas",panel.position.x>=0.0 and panel.position.y>=0.0 and panel.end.x<=1920.0 and panel.end.y<=1080.0,{"position":[panel.position.x,panel.position.y],"size":[panel.size.x,panel.size.y]})
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var screenshot:String=output_directory.path_join("settings-1920x1080.png")
		_check("actual settings viewport captured",root.get_texture().get_image().save_png(screenshot)==OK,{"path":screenshot})
	await _tap(KEY_ENTER);await _tap(KEY_DOWN);await _tap(KEY_ENTER)
	_check("keyboard dropdown changes assistance",game.settings.assistance=="damped",{"assistance":game.settings.assistance})
	await _tap(KEY_TAB);await _tap(KEY_TAB)
	_check("Tab reaches camera handoff without changing actor",root.gui_get_focus_owner()==game.hud.labels.camera_handoff and game.fleet.selected_id=="ship")
	await _tap(KEY_ENTER);await _tap(KEY_DOWN);await _tap(KEY_ENTER)
	_check("keyboard handoff choice reaches actual camera",game.settings.camera_handoff=="calm" and game.camera.handoff_mode=="calm")
	await _tap(KEY_TAB)
	var zoom_before:float=game.settings.camera_zoom
	await _tap(KEY_RIGHT)
	_check("keyboard slider updates actual zoom profile",game.settings.camera_zoom>zoom_before and is_equal_approx(float(game.camera.profile.zoom),float(game.settings.camera_zoom)),{"before":zoom_before,"after":game.settings.camera_zoom})
	await _tap(KEY_2)
	_check("paused menu does not relay control behind UI",game.fleet.selected_id=="ship")
	var expected_assistance:String=game.settings.assistance
	var expected_zoom:float=game.settings.camera_zoom
	var stored=JSON.parse_string(FileAccess.get_file_as_string(Game.SETTINGS_PATH))
	_check("ordinary settings write persisted selected values",stored is Dictionary and stored.assistance==expected_assistance and stored.camera_handoff=="calm" and is_equal_approx(float(stored.camera_zoom),expected_zoom))
	await _tap(KEY_F5)
	_check("paused save remains coherent",FileAccess.file_exists(game.save_slot),{"message":game._message})
	var test_slot:String=game.save_slot
	await _tap(KEY_F2);await _frames(10)
	_check("F2 resumes one physical fleet with released W",not paused and not game.hud.menu_visible() and game.tick>paused_tick and not bool(game.fleet.actor("ship")._command.get("primary",true)) and game.find_children("*","RigidBody2D",true,false).size()==6,{"selected_actor":game.fleet.selected_id,"rigid_bodies":game.find_children("*","RigidBody2D",true,false).size()})
	await _tap(KEY_F1);await _tap(KEY_ESCAPE)
	_check("Escape closes field notes and resumes",not paused and not game.hud.menu_visible())
	_key(KEY_W,true);await _frames(5)
	var focus_generation:int=game.fleet.authority_generation
	# Exercise the actual notification handler deterministically; not a claim of
	# manually driven OS Alt-Tab or owner control-feel acceptance.
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(4)
	_check("focus exit pauses and revokes control lease",paused and game.fleet.authority_generation>focus_generation and game._neutral_input_required)
	await _tap(KEY_F2);await _frames(5)
	_check("held W cannot rearm thrust after focus resume",not paused and game._neutral_input_required and not bool(game.fleet.actor("ship")._command.get("primary",false)) and game.fleet.actor("ship")._command.get("move",Vector2.ZERO)==Vector2.ZERO)
	_key(KEY_W,false);await _frames(4);_key(KEY_W,true);await _frames(4)
	_check("release then press rearms ordinary thrust",not game._neutral_input_required and bool(game.fleet.actor("ship")._command.get("primary",false)))
	_key(KEY_W,false)
	game.queue_free();await _frames(3)
	game=Game.new();game.save_slot=test_slot;root.add_child(game);Engine.max_fps=0;await _frames(10)
	_check("new ordinary application restores settings",game.settings.assistance==expected_assistance and game.settings.camera_handoff=="calm" and is_equal_approx(float(game.settings.camera_zoom),expected_zoom),{"assistance":game.settings.assistance,"handoff":game.settings.camera_handoff,"zoom":game.settings.camera_zoom})
	_check("ordinary startup automatically resumes valid completed expedition",bool(game.startup_resume_receipt.get("ok",false)) and game.revision>0 and game.fleet.selected_id=="ship",{"receipt":game.startup_resume_receipt,"revision":game.revision})
	var old_slot_hash:String=FileAccess.get_sha256(test_slot)
	await _tap(KEY_F2)
	var reached_new:bool=false
	for _i in 20:
		var focus:Control=root.gui_get_focus_owner()
		if focus is Button and focus.text.begins_with("New expedition"):
			reached_new=true;break
		await _tap(KEY_TAB)
	_check("New expedition action is keyboard reachable",reached_new)
	if reached_new:await _tap(KEY_ENTER)
	var reset:Dictionary=game.new_expedition_receipt
	var archived_original:bool=false
	for row in reset.get("archived_files",[]):
		if row.source==test_slot:archived_original=FileAccess.get_sha256(row.archive)==old_slot_hash and row.sha256==old_slot_hash
	_check("deliberate new expedition archives previous bytes and completed world",bool(reset.get("ok",false)) and archived_original and FileAccess.file_exists(str(reset.get("completed_world_path",""))),{"receipt":reset,"previous_slot_sha256":old_slot_hash})
	_check("new expedition installs fresh coherent ordinary state",bool(reset.get("ok",false)) and game.revision==1 and not game.habitat.progress.power_restored and game.fleet.selected_id=="ship" and game.fleet.attachments.size()==1 and game.fleet.actor("ship").global_position.distance_to(game._anchor("ship_spawn"))<0.1,{"revision":game.revision,"selected":game.fleet.selected_id,"attachments":game.fleet.attachments.size()})
	_finish()

func _finish() -> void:
	paused=false;_key(KEY_W,false)
	if had_settings:
		var restore:=FileAccess.open(Game.SETTINGS_PATH,FileAccess.WRITE)
		if restore!=null:restore.store_string(previous_settings);restore.close()
	elif FileAccess.file_exists(Game.SETTINGS_PATH):DirAccess.remove_absolute(Game.SETTINGS_PATH)
	var failed:int=0
	for row in checks:
		if not row.passed:failed+=1
	var report:Dictionary={"suite":"ES007 ordinary configuration keyboard review","passed":checks.size()-failed,"failed":failed,"checks":checks,"engine":Engine.get_version_info().string,"backend":PhysicsServer2D.get_class(),"scope":"Actual ordinary scene; InputEventKey GUI traversal and application focus notification; no duplicate controller or pose writes; settings restored after review","hardware_acceptance":false}
	var file:=FileAccess.open(output_directory.path_join("configuration-ui.json"),FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(report,"\t")+"\n");file.close()
	quit(0 if failed==0 else 1)

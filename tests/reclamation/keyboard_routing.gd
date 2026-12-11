extends SceneTree
const Game=preload("res://scripts/reclamation/game.gd")
var game: Node2D
var checks:Array=[]
func _initialize() -> void:
	_run.call_deferred()
func _key(code: Key, down: bool) -> void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.keycode=code;event.pressed=down;Input.parse_input_event(event)
func _wait(count: int) -> void:
	for _i in count:await physics_frame
func _check(name: String, pass_value: bool, evidence: Dictionary={}) -> void:
	checks.append({"check":name,"passed":pass_value,"evidence":evidence})
func _run() -> void:
	game=Game.new();game.auto_resume_enabled=false;root.add_child(game);Engine.max_fps=0
	await _wait(5)
	# Real keyboard events reach the ordinary app's normal heartbeat path.
	_key(KEY_E,true)
	await _wait(60)
	_key(KEY_E,false)
	var ship=game.fleet.actor("ship")
	_check("Q/E flight lateral key produces translation without a yaw command",ship.linear_velocity.x>64.0 and absf(ship.angular_velocity)<0.2,{"speed_x_m_s":ship.linear_velocity.x/64.0,"angular_velocity_rad_s":ship.angular_velocity,"admitted_trim":ship._command.get("trim"),"admitted_strafe":ship._command.get("strafe")})
	game.select_actor("buggy")
	await _wait(120)
	var buggy=game.fleet.actor("buggy");var before_y:float=buggy.global_position.y;var minimum_y:float=before_y
	_key(KEY_W,true)
	for _i in 18:
		await physics_frame
		minimum_y=minf(minimum_y,buggy.global_position.y)
	_key(KEY_W,false)
	_check("buggy W drives without triggering hop",not bool(buggy._command.get("primary",true)) and not bool(buggy._command.get("hop",true)) and before_y-minimum_y<16.0,{"rise_px":before_y-minimum_y,"admitted_primary":buggy._command.get("primary"),"admitted_hop":buggy._command.get("hop")})
	var failed:int=0
	for row in checks:
		if not row.passed:failed+=1
	var report:Dictionary={"suite":"ordinary keyboard routing","checks":checks,"passed":checks.size()-failed,"failed":failed,"physics_backend":game.backend_class}
	print("ES007_KEYBOARD "+JSON.stringify(report))
	var args:PackedStringArray=OS.get_cmdline_user_args()
	if not args.is_empty():
		var file:=FileAccess.open(args[0],FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	quit(0 if failed==0 else 1)

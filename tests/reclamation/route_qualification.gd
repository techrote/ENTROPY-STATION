extends SceneTree
const Game = preload("res://scripts/reclamation/game.gd")
const Pilot = preload("res://tests/reclamation/actuator_pilot_007.gd")
var game: Node2D
var pilot = Pilot.new()
var results: Array = []
var failures: Array = []
var output: String = "/home/agent/es007-workspaces/route-first.json"
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	_run.call_deferred()
func _record(label: String, passed: bool, evidence: Dictionary={}) -> bool:
	results.append({"gate":label,"passed":passed,"evidence":evidence})
	print("ROUTE_GATE "+JSON.stringify(results.back()))
	if not passed:failures.append(label)
	return passed
func _fly(id: String, point: Vector2, options: Dictionary={}) -> bool:
	var result: Dictionary=await pilot.drive_to_actor_goal(game.fleet,id,point,options)
	return _record("actuator travel "+id+" "+str(point),bool(result.get("accepted",false)),result)
func _wait(frames: int) -> void:
	for _i in frames:await physics_frame
func _ground(id: String, target_x: float, speed_limit: float = 2.0) -> bool:
	game.fleet.select_actor(id)
	var body=game.fleet.actor(id)
	var stable: int=0
	for i in 1800:
		var error: float=(target_x-body.global_position.x)/64.0
		var velocity: float=body.linear_velocity.x/64.0
		var desired: float=clampf(error*1.6-velocity*0.3,-speed_limit,speed_limit)
		var receipt: Dictionary=game.fleet.submit_control({"entity_id":id,"generation":game.fleet.authority_generation,"sequence":game.fleet.last_sequence+1,"move":Vector2(desired/float(body.profile.max_speed_m_s),0),"assistance":"assisted","brake":absf(error)<0.05})
		if not receipt.accepted:return _record("ground travel "+id+" to "+str(target_x),false,receipt)
		if absf(error)<0.15 and absf(velocity)<0.25:stable+=1
		else:stable=0
		if stable>=12:return _record("ground travel "+id+" to "+str(target_x),true,{"ticks":i,"error_m":error,"speed_m_s":velocity,"position_px":[body.global_position.x,body.global_position.y]})
		await physics_frame
	return _record("ground travel "+id+" to "+str(target_x),false,{"reason":"ground_drive_timeout","position_px":[body.global_position.x,body.global_position.y],"goal_x":target_x,"body":body.observation()})
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	game=Game.new();game.external_control=true;game.auto_resume_enabled=false;game.save_slot="user://es007/tests/route-"+output.get_base_dir().sha256_text().substr(0,16)+".json"
	# Safe isolated slot is selected before ordinary revision preflight.
	root.add_child(game);Engine.max_fps=0
	await _wait(2)
	if not _record("ordinary game starts with real Rapier2D and four actors",game.ready_ok and game.backend_class=="RapierPhysicsServer2D" and game.fleet.actors.size()==4):_finish();return
	# All initial placements are the ordinary game spawns. Subsequent motion only
	# uses the owner-facing admitted control path through real contacts.
	if not await _fly("ship",Vector2(2800,1410),{"speed_limit_m_s":6.0}):_finish();return
	if not await _fly("ship",Vector2(2880,1678),{"speed_limit_m_s":2.0,"tolerance_m":0.3}):_finish();return
	await pilot.hold(game.fleet,"ship",{"move":Vector2.ZERO,"assistance":"damped"},120)
	var dock: Dictionary=game.secure_or_release()
	if not _record("real contact constrained spacecraft dock",game._ok(dock),dock):_finish();return
	var deploy: Dictionary=game.deploy_or_recover()
	if not _record("physical drone cradle release",game._ok(deploy),deploy):_finish();return
	if not await _fly("drone",Vector2(3280,1320),{"speed_limit_m_s":2.0}):_finish();return
	if not await _fly("drone",Vector2(3380,1184),{"speed_limit_m_s":1.5}):_finish();return
	if not await _fly("drone",Vector2(3580,1184),{"speed_limit_m_s":1.5}):_finish();return
	var shutter: Dictionary=game.interact("service_control")
	if not _record("service shutter command from physical reach",game._ok(shutter),shutter):_finish();return
	await pilot.hold(game.fleet,"drone",{"move":Vector2.ZERO,"assistance":"vector"},100)
	_record("actual shutter clears compact aperture",float(game.machinery.observation("service_shutter").open_fraction)>0.99,game.machinery.observation("service_shutter"))
	if not await _fly("drone",Vector2(4310,1184),{"speed_limit_m_s":1.8}):_finish();return
	# The authored mezzanine is solid. Descend through the actual lift shaft;
	# the earlier shortcut hit its edge and is retained as an adverse result.
	if not await _fly("drone",Vector2(5376,1184),{"speed_limit_m_s":2.5}):_finish();return
	if not await _fly("drone",Vector2(5376,1708),{"speed_limit_m_s":2.0}):_finish();return
	if not await _fly("drone",Vector2(4352,1708),{"speed_limit_m_s":2.0}):_finish();return
	var power: Dictionary=game.interact("power")
	if not _record("generator repair paid once with actual infrastructure",game._ok(power),power):_finish();return
	await _wait(30)
	_record("power creates real gravity and light",game.habitat.power_fraction("gravity")>0.95 and game.habitat.power_fraction("lighting")>0.95)
	# Clear the ground lane physically before the vehicle excursion. The parked
	# buggy is a real obstacle to the roller and must be driven through first.
	if not await _fly("drone",Vector2(5376,1708),{"speed_limit_m_s":2.5}):_finish();return
	if not await _fly("drone",Vector2(5376,1184),{"speed_limit_m_s":2.0}):_finish();return
	if not await _fly("drone",Vector2(4800,1234),{"speed_limit_m_s":2.0}):_finish();return
	var salvage: Dictionary=game.interact("salvage")
	if not _record("salvage credits physical cargo exactly once",game._ok(salvage) and game.habitat.inventory.count("data_core")==1,salvage):_finish();return
	if not await _ground("buggy",3540,1.5):_finish();return
	var gate: Dictionary=game.interact("gate_control")
	if not _record("main gate opens only after actual power restoration",game._ok(gate),gate):_finish();return
	await pilot.hold(game.fleet,"buggy",{"move":Vector2.ZERO,"brake":true},120)
	if not await _ground("buggy",5740,2.5):_finish();return
	_record("sprung wheeled actor traverses physical gallery",game.fleet.actor("buggy").grounded)
	if not await _ground("gyro",4750,2.5):_finish();return
	_record("distinct rolling actor traverses physical gallery",game.habitat.progress.ground_vehicle_used)
	if not await _fly("drone",Vector2(5540,1228),{"speed_limit_m_s":2.0}):_finish();return
	var lift: Dictionary=game.interact("lift_upper")
	if not _record("powered lift command admitted within reach",game._ok(lift),lift):_finish();return
	await pilot.hold(game.fleet,"drone",{"move":Vector2.ZERO,"assistance":"vector"},120)
	var before_save: Dictionary=game.snapshot()
	var saved: Dictionary=game.request_save()
	if not _record("mid-route atomic save with dock, moving lift and recovered cargo",saved.ok,saved):_finish();return
	game.select_actor("gyro")
	await pilot.hold(game.fleet,"gyro",{"move":Vector2(0.3,0),"assistance":"assisted"},40)
	var loaded: Dictionary=game.request_load()
	if not _record("mid-route restore preserves chosen actor and world authorities",loaded.ok and game.fleet.selected_id==before_save.fleet.selected_id and game.habitat.inventory.count("data_core")==1,loaded):_finish();return
	var invalid: Dictionary=game.snapshot();invalid.fleet.actors[0].physics_domain="3d"
	var denied: Dictionary=game.restore_snapshot(invalid)
	_record("legacy3D state explicitly rejected without flattening",not denied.ok,denied)
	# Selected drone and its actual saved pose survive the load. Return through
	# the same authored service passage, recover with native pins, then depart.
	if not await _fly("drone",Vector2(5376,1184),{"speed_limit_m_s":2.0}):_finish();return
	if not await _fly("drone",Vector2(4310,1184),{"speed_limit_m_s":2.5}):_finish();return
	if not await _fly("drone",Vector2(3380,1184),{"speed_limit_m_s":1.8}):_finish();return
	if not await _fly("drone",Vector2(3280,1320),{"speed_limit_m_s":2.0}):_finish();return
	var cradle: Vector2=game.fleet.actor("ship").global_transform*Game.CRADLE
	if not await _fly("drone",cradle,{"speed_limit_m_s":1.5,"tolerance_m":0.12}):_finish();return
	var recovered: Dictionary=game.deploy_or_recover()
	if not _record("physical return and cradle recovery",game._ok(recovered),recovered):_finish();return
	var release: Dictionary=game.secure_or_release()
	if not _record("spacecraft releases real berth constraints",game._ok(release),release):_finish();return
	if not await _fly("ship",Vector2(2800,1410),{"speed_limit_m_s":2.5}):_finish();return
	if not await _fly("ship",Vector2(1100,1050),{"speed_limit_m_s":6.0}):_finish();return
	_record("complete physical expedition returns and departs",game.habitat.progress.departed)
	var final_save: Dictionary=game.request_save()
	_record("departed state persists",final_save.ok,final_save)
	_finish()
func _finish() -> void:
	var report: Dictionary={"schema_version":1,"suite":"ES007 cumulative physical route","status":"PASS" if failures.is_empty() else "FAIL","gates":results,"failures":failures,"trace":pilot.trace,"diagnostics":game.diagnostics() if is_instance_valid(game) and game.ready_ok else {},"scope":"Input-driven ordinary MilestoneA route; no transform/velocity writes except initial spawn and explicit save reload","hardware_acceptance":false}
	if failures.is_empty() and is_instance_valid(game) and FileAccess.file_exists(game.save_slot):
		var completed_path: String=output.get_base_dir().path_join("route-completed-save.json")
		var completed_file:=FileAccess.open(completed_path,FileAccess.WRITE)
		if completed_file!=null:
			completed_file.store_string(FileAccess.get_file_as_string(game.save_slot));completed_file.close()
			report.completed_save={"path":completed_path,"sha256":FileAccess.get_sha256(completed_path)}
	DirAccess.make_dir_recursive_absolute(output.get_base_dir());var file:=FileAccess.open(output,FileAccess.WRITE);if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	quit(0 if failures.is_empty() else 1)

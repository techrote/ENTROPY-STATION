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
func _run() -> void:
	game=Game.new();root.add_child(game);game.external_control=true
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
	# Mezzanine ends atx4224: descend beside the service passage then move under.
	if not await _fly("drone",Vector2(4120,1390),{"speed_limit_m_s":1.2}):_finish();return
	if not await _fly("drone",Vector2(4352,1708),{"speed_limit_m_s":2.0}):_finish();return
	var power: Dictionary=game.interact("power")
	if not _record("generator repair paid once with actual infrastructure",game._ok(power),power):_finish();return
	await _wait(30)
	_record("power creates real gravity and light",game.habitat.power_fraction("gravity")>0.95 and game.habitat.power_fraction("lighting")>0.95)
	# Continue in later checkpoints only after the actual authored route is sound.
	_finish()
func _finish() -> void:
	var report: Dictionary={"schema_version":1,"suite":"ES007 cumulative physical route","status":"PASS" if failures.is_empty() else "FAIL","gates":results,"failures":failures,"trace":pilot.trace,"diagnostics":game.diagnostics() if is_instance_valid(game) and game.ready_ok else {},"scope":"Input-driven initial MilestoneA sequence, continuing refinement; no transform/velocity writes in route","hardware_acceptance":false}
	DirAccess.make_dir_recursive_absolute(output.get_base_dir());var file:=FileAccess.open(output,FileAccess.WRITE);if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	quit(0 if failures.is_empty() else 1)

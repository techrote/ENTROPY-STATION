extends SceneTree
const Stage = preload("res://presentation/spatial_006/spatial_stage.gd")
var checks: Array[Dictionary] = []
var samples: Array[Dictionary] = []
func _initialize() -> void: call_deferred("run")
func check(name: String, ok: bool, detail: Variant = null) -> void:
	checks.append({"name":name,"ok":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+name+(" "+str(detail) if not ok else ""))
func wait_frames(count: int) -> void:
	for index in count: await physics_frame
func run() -> void:
	var stage: Node3D = Stage.new()
	root.add_child(stage)
	stage.call("set_enabled_input",false)
	var loaded: Dictionary = stage.call("load_layout","res://content/spatial_006/low_bell_bunks.json")
	check("low_bell_vertical_layout_valid",loaded.ok,loaded)
	await wait_frames(30)
	stage.call("set_fixture_controls",Vector2.RIGHT)
	await wait_frames(30)
	stage.call("clear_fixture_controls")
	var entry: Dictionary = stage.call("request_anchor","stairs_entry")
	check("reachable_explicit_lane_handoff",entry.ok and stage.call("get_actor_pose").lane=="stairs",entry)
	stage.call("set_fixture_controls",Vector2.RIGHT)
	await wait_frames(240)
	var blocked_px: Vector2 = stage.call("art_to_pixel",stage.call("get_actor_position_art"))
	check("authored_stair_ramp_climbs_and_low_ceiling_blocks_standing",blocked_px.x>900 and blocked_px.x<1130 and blocked_px.y<450,{"foot_px":blocked_px,"pose":stage.call("get_actor_pose")})
	samples.append({"phase":"standing_blocked","pose":stage.call("get_actor_pose")})
	stage.call("set_fixture_controls",Vector2.RIGHT,true)
	await wait_frames(300)
	var crouched_px: Vector2 = stage.call("art_to_pixel",stage.call("get_actor_position_art"))
	var pose: Dictionary = stage.call("get_actor_pose")
	check("crouched_actor_reaches_upper_bunk",crouched_px.x>1350 and absf(crouched_px.y-243)<8 and pose.crouching and pose.on_floor,{"foot_px":crouched_px,"pose":pose})
	samples.append({"phase":"upper_bunk","pose":pose})
	stage.call("set_fixture_controls",Vector2.ZERO,false)
	await wait_frames(30)
	check("cannot_stand_through_bunk_ceiling",stage.call("get_actor_pose").crouching)
	check("crouched_lane_pose_restores",stage.call("restore_actor_pose",pose).ok)
	stage.call("set_fixture_controls",Vector2.LEFT,true)
	var reached_bottom: bool = false
	for tick in 700:
		await physics_frame
		var current: Vector2 = stage.call("art_to_pixel",stage.call("get_actor_position_art"))
		if current.x<285:
			reached_bottom=true
			break
	stage.call("clear_fixture_controls")
	check("crouched_return_descends_without_route_escape",reached_bottom and stage.call("get_actor_pose").lane=="stairs",stage.call("get_actor_pose"))
	var returned: Dictionary = stage.call("request_anchor","stairs_return")
	check("return_handoff_preserves_facing_and_main_floor",returned.ok and stage.call("get_actor_pose").lane=="floor" and stage.call("get_actor_pose").facing<0,returned)
	await wait_frames(15)
	check("returned_actor_resolves_mainfloor_contact",stage.call("get_actor_pose").on_floor)
	var failed:=0
	for item in checks:
		if not item.ok: failed+=1
	var report: Dictionary={"suite":"ES006-LowBell-vertical-route","engine":Engine.get_version_info().string,"passed":checks.size()-failed,"failed":failed,"checks":checks,"samples":samples,"claim":"Actual builtin collision ramp and low ceiling in an explicitly authored fixture depth lane. No recovered metric geometry or Rapier claim."}
	DirAccess.make_dir_recursive_absolute("res://out/spatial006")
	var file:=FileAccess.open("res://out/spatial006/low_bell_vertical.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	print("ES006_VERTICAL_RESULT ",checks.size()-failed,"/",checks.size()," passed")
	quit(1 if failed else 0)

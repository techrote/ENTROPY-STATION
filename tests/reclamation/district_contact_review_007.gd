extends SceneTree
## Independent focused review of cumulative machinery and registered clearances.
## Reuses an actual sealed completed-route save; no fabricated gameplay state.
const Game=preload("res://scripts/reclamation/game.gd")
const Save=preload("res://core/persistence/planar_save_store.gd")
const Pilot=preload("res://tests/reclamation/actuator_pilot_007.gd")
var game:Node2D
var pilot=Pilot.new()
var checks:Array=[]
var trace:Array=[]
var source_path:String=""
var output:String=""
var source_hashes:Dictionary={}
const SOURCES=["scripts/reclamation/game.gd","scripts/reclamation/machinery_authority.gd","scripts/reclamation/habitat_bridge.gd","scripts/reclamation/actors/planar_actor.gd","scripts/reclamation/actors/planar_wheel.gd","scripts/reclamation/actors/actor_fleet.gd","scripts/reclamation/actors/actor_profiles.gd","world/districts/mooring_loom/geometry.json"]

func _initialize():
 var args=OS.get_cmdline_user_args()
 if args.size()<2:push_error("source sealed route save and output required");quit(2);return
 source_path=str(args[0]);output=str(args[1])
 call_deferred("_run")

func _record(name:String,condition:bool,detail:Variant={}):
 checks.append({"case":name,"pass":condition,"detail":detail})
 print(("PASS " if condition else "FAIL ")+name+" "+JSON.stringify(detail))

func _wait(ticks:int):
 for i in ticks:
  if i%15==0 and game!=null and game.ready_ok:
   var a=game.fleet.selected_actor()
   var p=game.machinery.machines.salvage_lift
   trace.append({"tick":game.tick,"actor":a.entity_id,"position_px":[a.global_position.x,a.global_position.y],"velocity_m_s":[a.linear_velocity.x/64,a.linear_velocity.y/64],"grounded":a.grounded,"lift_y":p.position.y})
  await physics_frame

func _drive(id:String,goal:Vector2,options:Dictionary={})->Dictionary:
 return await pilot.drive_to_actor_goal(game.fleet,id,goal,options)

func _run():
 for path in SOURCES:source_hashes[path]=FileAccess.get_sha256("res://"+path)
 game=Game.new();game.auto_resume_enabled=false;root.add_child(game);game.external_control=true;Engine.max_fps=0
 await _wait(2)
 _record("ordinary_runtime",game.ready_ok and game.backend_class=="RapierPhysicsServer2D",{"backend":game.backend_class})
 var decoded:Dictionary=Save.decode(FileAccess.get_file_as_string(source_path))
 _record("qualified_route_save_checksum",decoded.ok,{"file_sha256":FileAccess.get_sha256(source_path),"checksum":decoded.get("checksum_sha256","")})
 if not decoded.ok:_finish();return
 var loaded:Dictionary=game.restore_snapshot(decoded.payload)
 _record("restore_completed_ordinary_route",loaded.ok,loaded)
 if not loaded.ok:_finish();return
 await _wait(10)
 _authority_inventory()
 _record("drone_shape_fits_registered_service_duct",_shape_hits("drone",Vector2(3600,1184)).is_empty(),_shape_hits("drone",Vector2(3600,1184)))
 _record("gyro_shape_physically_excluded_service_duct",not _shape_hits("gyro",Vector2(3600,1184)).is_empty(),_shape_hits("gyro",Vector2(3600,1184)))
 _record("ship_shape_physically_excluded_main_aperture",not _shape_hits("ship",Vector2(3712,1712)).is_empty(),_shape_hits("ship",Vector2(3712,1712)))
 var reach:Dictionary=await _ground("buggy",5160,1.8)
 _record("buggy_drives_to_lift_control",reach.accepted,reach)
 if not reach.accepted:_finish();return
 var command:Dictionary=game.interact("lift_lower")
 _record("lift_lower_control_reached_physically",game._ok(command),command)
 if not game._ok(command):_finish();return
 await pilot.hold(game.fleet,"buggy",{"move":Vector2.ZERO,"brake":true},360)
 var platform=game.machinery.machines.salvage_lift
 _record("platform_lower_stop",absf(platform.position.y-1804.0)<.1,{"y":platform.position.y})
 var boarded:Dictionary=await _ground("buggy",5328,.8)
 _record("buggy_boards_actual_lift",boarded.accepted and game.fleet.actor("buggy").grounded,boarded)
 if not boarded.accepted:_finish();return
 command=game.interact()
 _record("rider_operates_reachable_lower_control",game._ok(command),command)
 if not game._ok(command):_finish();return
 var rider=game.fleet.actor("buggy")
 var starting_y:float=rider.global_position.y
 var resting_offset:float=starting_y-platform.position.y
 await pilot.hold(game.fleet,"buggy",{"move":Vector2.ZERO,"brake":true},120)
 var relative_before:float=rider.global_position.y-platform.position.y
 var saved:Dictionary=game.snapshot()
 _record("native_contacts_carry_rider_upward",starting_y-rider.global_position.y>150.0 and relative_before<-.2*64 and relative_before>-1.0*64,{"rise_m":(starting_y-rider.global_position.y)/64,"relative_y_px":relative_before,"grounded":rider.grounded})
 await pilot.hold(game.fleet,"buggy",{"move":Vector2.ZERO,"brake":true},60)
 var restore:Dictionary=game.restore_snapshot(saved)
 _record("moving_lift_selected_rider_restore",restore.ok and game.fleet.selected_id=="buggy",restore)
 rider=game.fleet.actor("buggy")
 var resumed:Dictionary=await pilot.hold(game.fleet,"buggy",{"move":Vector2.ZERO,"brake":true},360)
 var relative_after:float=rider.global_position.y-platform.position.y
 _record("restored_rider_finishes_physical_lift_trip",absf(platform.position.y-1292)<.1 and absf(relative_after-resting_offset)<2.0 and absf((starting_y-rider.global_position.y)-512.0)<2.0 and resumed.maximum_speed_m_s<4.0,{"lift_y":platform.position.y,"rider_y":rider.global_position.y,"travel_px":starting_y-rider.global_position.y,"relative_y_px":relative_after,"relative_offset_change_px":relative_after-resting_offset,"speed_m_s":rider.linear_velocity.length()/64,"grounded":rider.grounded,"resume_maximum_speed_m_s":resumed.maximum_speed_m_s})
 var exit:Dictionary=await _ground("buggy",5610,1.2)
 _record("buggy_drives_off_lift_to_upper_gallery",exit.accepted and rider.grounded,exit)
 var reboard:Dictionary=await _ground("buggy",5376,1.2)
 _record("buggy_physically_reboards_upper_car",reboard.accepted,reboard)
 var lower_again:Dictionary=game.interact()
 _record("car_button_requests_loaded_descent",game._ok(lower_again),lower_again)
 await pilot.hold(game.fleet,"buggy",{"brake":true},420)
 _record("interlock_allows_supported_rider_descent",absf(platform.position.y-1804)<.1 and rider.grounded and not bool(game.machinery.blocked.salvage_lift),{"lift_y":platform.position.y,"rider_y":rider.global_position.y,"blocked":game.machinery.blocked.salvage_lift})
 var stand_clear:Dictionary=await _ground("buggy",5160,1.2)
 var call_up:Dictionary=game.interact("lift_lower")
 await pilot.hold(game.fleet,"buggy",{"brake":true},360)
 var under_car:Dictionary=await _ground("buggy",5210,.8)
 _record("obstruction_fixture_reached_by_drive",stand_clear.accepted and game._ok(call_up) and under_car.accepted,{"stand_clear":stand_clear,"drive_under":under_car})
 var before_blocked:Vector2=rider.global_position
 var blocked_call:Dictionary=game.interact("lift_lower")
 var block_wait:Dictionary=await pilot.hold(game.fleet,"buggy",{"brake":true},360)
 _record("descending_lift_interlock_stops_before_rider",game._ok(blocked_call) and bool(game.machinery.blocked.salvage_lift) and rider.global_position.distance_to(before_blocked)<12.0 and block_wait.maximum_speed_m_s<.6,{"lift_y":platform.position.y,"blocked":game.machinery.blocked.salvage_lift,"vehicle_delta_m":rider.global_position.distance_to(before_blocked)/64.0,"maximum_speed_m_s":block_wait.maximum_speed_m_s})
 var reverse:Dictionary=game.interact("lift_lower")
 await pilot.hold(game.fleet,"buggy",{"brake":true},360)
 _record("blocked_lift_can_reverse_safely",game._ok(reverse) and absf(platform.position.y-1292)<.1,{"receipt":reverse,"lift_y":platform.position.y})
 _finish()

func _authority_inventory():
 var bodies:Array=game.find_children("*","PhysicsBody2D",true,false)
 var rigids:Array=game.find_children("*","RigidBody2D",true,false)
 var joints:Array=game.find_children("*","Joint2D",true,false)
 var three_d:Array=game.find_children("*","PhysicsBody3D",true,false)
 var characters:Array=game.find_children("*","CharacterBody2D",true,false)
 var in_fleet:bool=true
 var shared_world:bool=true
 var constraints_in_fleet:bool=true
 var body_inventory:Array=[]
 var joint_inventory:Array=[]
 for body in rigids:
  if not game.fleet.is_ancestor_of(body):in_fleet=false
 for body in bodies:
  if body.get_world_2d()!=game.get_world_2d():shared_world=false
  body_inventory.append({"path":str(game.get_path_to(body)),"class":body.get_class()})
 for joint in joints:
  if not game.fleet.is_ancestor_of(joint):constraints_in_fleet=false
  joint_inventory.append({"path":str(game.get_path_to(joint)),"class":joint.get_class(),"node_a":str(joint.node_a),"node_b":str(joint.node_b)})
 var inventory:Dictionary={"actor_ids":game.fleet.actors.keys(),"rigid_2d_bodies":rigids.size(),"joint_2d_count":joints.size(),"all_physical_2d_bodies":bodies.size(),"machinery_ids":game.machinery.machines.keys(),"physics_3d_bodies":three_d.size(),"character_bodies_2d":characters.size(),"all_controllable_rigids_under_fleet":in_fleet,"single_world_2d":shared_world,"all_constraints_under_fleet":constraints_in_fleet,"bodies":body_inventory,"joints":joint_inventory,"backend":PhysicsServer2D.get_class()}
 _record("single_planar_gameplay_authority_no_legacy_avatar",in_fleet and constraints_in_fleet and shared_world and three_d.is_empty() and characters.is_empty() and rigids.size()==6,inventory)

func _ground(id:String,target_x:float,speed_limit:float)->Dictionary:
 game.fleet.select_actor(id)
 var body=game.fleet.actor(id)
 var stable:int=0
 for i in 1500:
  var error:float=(target_x-body.global_position.x)/64.0
  var velocity:float=body.linear_velocity.x/64.0
  var desired:float=clampf(error*1.6-velocity*.3,-speed_limit,speed_limit)
  var move:=Vector2(desired/float(body.profile.max_speed_m_s),0)
  var receipt:Dictionary=game.fleet.submit_control({"entity_id":id,"generation":game.fleet.authority_generation,"sequence":game.fleet.last_sequence+1,"move":move,"assistance":"assisted","brake":absf(error)<.05})
  if not receipt.accepted:return receipt
  if absf(error)<.15 and absf(velocity)<.25:stable+=1
  else:stable=0
  if stable>=12:return {"accepted":true,"ticks":i,"error_m":error,"speed_m_s":velocity,"position_px":[body.global_position.x,body.global_position.y]}
  await physics_frame
 return {"accepted":false,"reason":"ground_drive_timeout","position_px":[body.global_position.x,body.global_position.y],"goal_x":target_x,"body":body.observation()}

func _shape_hits(id:String,position_px:Vector2)->Array:
 var body=game.fleet.actor(id)
 var hits:Array=[]
 for node in body.get_children():
  if not node is CollisionShape2D:continue
  var query=PhysicsShapeQueryParameters2D.new()
  query.shape=node.shape
  query.transform=Transform2D(0,position_px)*node.transform
  query.collision_mask=1
  query.margin=0.0
  var result:Array=game.get_world_2d().direct_space_state.intersect_shape(query,8)
  for hit in result:
   var collider=hit.collider
   hits.append(str(collider.name) if collider is Node else str(collider))
 return hits

func _finish():
 var end_hashes:Dictionary={}
 for path in SOURCES:end_hashes[path]=FileAccess.get_sha256("res://"+path)
 _record("source_custody_stable_during_execution",source_hashes==end_hashes and not source_hashes.values().has(""),{"sha256":source_hashes})
 var failures:int=0
 for item in checks:
  if not item.pass:failures+=1
 var report={"suite":"ES007 cumulative contact and lift review","status":"PASS" if failures==0 else "FAIL","checks":checks,"passed":checks.size()-failures,"failed":failures,"trace":trace,"scope":"Actual ordinary scene restored from sealed input-driven route save; movements are admitted actor controls and reachable machinery interaction; no traversal pose or velocity writes","source_route_save_sha256":FileAccess.get_sha256(source_path),"engine":Engine.get_version_info().string,"backend":PhysicsServer2D.get_class(),"hardware":"native headless","source_sha256":source_hashes,"review_script_sha256":FileAccess.get_sha256(get_script().resource_path)}
 var file=FileAccess.open(output,FileAccess.WRITE)
 if file:file.store_string(JSON.stringify(report,"  ")+"\n")
 print("CONTACT_REVIEW ",checks.size()-failures,"/",checks.size()," output=",output)
 quit(0 if failures==0 else 1)

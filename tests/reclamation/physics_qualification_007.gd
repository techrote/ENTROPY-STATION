extends SceneTree
const Fleet=preload("res://scripts/reclamation/actors/actor_fleet.gd")
const Pilot=preload("res://tests/reclamation/actuator_pilot_007.gd")
const Profiles=preload("res://scripts/reclamation/actors/actor_profiles.gd")
var fleet: Node2D
var stage: Node2D
var pilot=Pilot.new()
var checks: Array=[]
var metrics: Dictionary={}
var started: int

func _initialize():
 started=Time.get_ticks_msec()
 call_deferred("_run")

func _fresh():
 if is_instance_valid(stage):
  root.remove_child(stage)
  stage.queue_free()
  await process_frame
 stage=Node2D.new()
 root.add_child(stage)
 fleet=Fleet.new()
 stage.add_child(fleet)

func _floor(y: float=1200.0,x: float=2000.0,width: float=6000.0):
 var floor=StaticBody2D.new()
 floor.collision_layer=1
 floor.collision_mask=2|4
 var shape=CollisionShape2D.new()
 var rect=RectangleShape2D.new()
 rect.size=Vector2(width,80)
 shape.shape=rect
 floor.add_child(shape)
 stage.add_child(floor)
 floor.position=Vector2(x,y+40)
 return floor

func _spawn(id: String,family: String,pos: Vector2,gravity: Vector2=Vector2.ZERO):
 var body=fleet.spawn_actor(id,family,Transform2D(0,pos))
 fleet.set_gravity(id,gravity)
 return body

func _idle(ticks: int):
 for _i in ticks:await physics_frame

func _check(name: String,condition: bool,detail: Variant={}):
 checks.append({"case":name,"pass":condition,"detail":detail})
 print(("PASS " if condition else "FAIL ")+name+" "+JSON.stringify(detail))

func _run():
 _check("actual_rapier_runtime",str(PhysicsServer2D.get_class()).contains("Rapier"),{"server_class":PhysicsServer2D.get_class(),"engine":Engine.get_version_info().string})
 await _fresh()
 var craft=_spawn("craft","spacecraft",Vector2(600,700))
 await pilot.hold(fleet,"craft",{"move":Vector2(0,-1)},60)
 var thrust_speed: float = -craft.linear_velocity.y/64.0
 metrics.craft_speed_after_1s=thrust_speed
 _check("body_axis_craft_acceleration",thrust_speed>7.0 and thrust_speed<18.0,thrust_speed)
 await pilot.hold(fleet,"craft",{"move":Vector2.ZERO,"brake":true},45)
 _check("airbrake_stops_craft",craft.linear_velocity.length()/64.0<.2,craft.linear_velocity.length()/64.0)
 await pilot.hold(fleet,"craft",{"move":Vector2(1,0)},30)
 _check("responsive_torque_turn",absf(craft.rotation)>.9 and absf(craft.angular_velocity)>3.0,{"angle":craft.rotation,"omega":craft.angular_velocity})
 await pilot.hold(fleet,"craft",{"move":Vector2.ZERO},20)
 _check("angular_damping_releases_turn",absf(craft.angular_velocity)<.2,craft.angular_velocity)
 var invalid=fleet.submit_control({"entity_id":"craft","generation":fleet.authority_generation-1,"sequence":500,"move":Vector2.ONE})
 _check("stale_control_generation_rejected",not invalid.accepted,invalid.reason)
 await _fresh()
 var drone=_spawn("drone","drone",Vector2(500,600))
 await pilot.hold(fleet,"drone",{"move":Vector2(1,0)},30)
 _check("drone_turn_distinct",drone.angular_velocity>4.5,drone.angular_velocity)
 drone.energy_j=0.0
 fleet.set_gravity("drone",Vector2(0,-4.0))
 var y0: float=drone.global_position.y
 await pilot.hold(fleet,"drone",{"move":Vector2(0,-1),"assistance":"assisted"},60)
 _check("depleted_propulsion_falls",drone.global_position.y>y0+100 and not drone.actuator.powered,{"fall_m":(drone.global_position.y-y0)/64.0,"powered":drone.actuator.powered})
 _check("robotic_oxygen_zero",drone.observation().oxygen_demand_mol_s==0.0)
 await _fresh()
 _floor()
 var gyro=_spawn("gyro","gyrocrate",Vector2(600,1120),Vector2(0,-4))
 await _idle(150)
 _check("gyro_real_support",gyro.grounded,{"contacts":gyro.contact_count,"y":gyro.global_position.y})
 var gyro_x0: float=gyro.global_position.x
 await pilot.hold(fleet,"gyro",{"move":Vector2(1,0)},120)
 _check("gyro_contact_torque_rolls",gyro.global_position.x>gyro_x0+80,{"travel_m":(gyro.global_position.x-gyro_x0)/64,"omega":gyro.angular_velocity})
 await pilot.hold(fleet,"gyro",{"move":Vector2.ZERO,"brake":true},60)
 var before_hop: float=gyro.global_position.y
 await pilot.hold(fleet,"gyro",{"move":Vector2.ZERO,"hop":true},5)
 _check("gyro_empty_flywheel_cannot_hop",absf(gyro.global_position.y-before_hop)<5.0,{"delta_px":gyro.global_position.y-before_hop,"spin_j":gyro.spin_j})
 await pilot.hold(fleet,"gyro",{"move":Vector2.ZERO,"charge":true,"brake":true},150)
 var charged_j: float=gyro.spin_j
 before_hop=gyro.global_position.y
 await pilot.hold(fleet,"gyro",{"move":Vector2.ZERO,"hop":true},25)
 _check("gyro_supported_stored_energy_hop",charged_j>200 and gyro.global_position.y<before_hop-35 and gyro.spin_j<charged_j*.3,{"charged_j":charged_j,"remaining_j":gyro.spin_j,"rise_m":(before_hop-gyro.global_position.y)/64})
 await _fresh()
 _floor()
 var buggy=_spawn("buggy","buggy",Vector2(700,1100),Vector2(0,-4))
 await _idle(180)
 _check("buggy_sprung_wheels_support",buggy.grounded and buggy.wheels.size()==2,{"grounded":buggy.grounded,"contacts":buggy.contact_count,"y":buggy.global_position.y})
 var wheel_offsets: Array=[]
 for wheel in buggy.wheels:wheel_offsets.append(_v(buggy.to_local(wheel.global_position)/64.0))
 metrics.suspension_rest_offsets_m=wheel_offsets
 var bx: float=buggy.global_position.x
 var drive_receipt: Dictionary=await pilot.hold(fleet,"buggy",{"move":Vector2(1,0)},180)
 _check("buggy_stays_upright_under_acceleration",drive_receipt.maximum_abs_angle_rad<0.45,drive_receipt)
 _check("real_axle_traction_drives",buggy.global_position.x>bx+250,{"travel_m":(buggy.global_position.x-bx)/64.0,"speed_m_s":buggy.linear_velocity.length()/64.0,"wheel_offsets_m":wheel_offsets})
 var braking_receipt: Dictionary=await pilot.hold(fleet,"buggy",{"move":Vector2.ZERO,"brake":true},180)
 _check("buggy_stays_upright_under_braking",braking_receipt.maximum_abs_angle_rad<.5,braking_receipt)
 _check("wheel_brake_stops",buggy.linear_velocity.length()/64<.25,buggy.linear_velocity.length()/64.0)
 var wheel_save: Dictionary=fleet.snapshot()
 var saved_motion: Dictionary=wheel_save.actors[0].motion
 var restored: Dictionary=fleet.restore(wheel_save)
 var restored_save: Dictionary=fleet.snapshot()
 _check("wheel_pose_velocity_restore",restored.accepted and _motion_near(saved_motion,restored_save.actors[0].motion,0.001),{"accepted":restored.accepted,"motion":restored_save.actors[0].motion})
 var bad_save: Dictionary=wheel_save.duplicate(true)
 bad_save.physics_domain="3d"
 var before_bad: Dictionary=fleet.snapshot()
 var bad: Dictionary=fleet.restore(bad_save)
 _check("legacy_3d_save_rejected_without_mutation",not bad.accepted and JSON.stringify(fleet.snapshot())==JSON.stringify(before_bad),bad.reason)
 await _fresh()
 _floor(1792)
 craft=_spawn("craft","spacecraft",Vector2(768,1050),Vector2(0,-4.0))
 drone=_spawn("drone","drone",craft.global_position+Vector2(166.4,-41.6),Vector2(0,-4.0))
 var attach: Dictionary=fleet.attach_actor("drone","craft",{"parent_anchor_px":Vector2(166.4,-41.6)})
 _check("physical_drone_cradle_installed",attach.accepted,attach)
 var premature: Dictionary=fleet.dock_actor("craft","berth",Vector2(768,1050))
 _check("airborne_dock_rejected",not premature.accepted,premature.reason)
 var travel: Dictionary=await pilot.drive_to_actor_goal(fleet,"craft",Vector2(2880,1450),{"speed_limit_m_s":8.0,"max_ticks":1300})
 _check("exterior_flight_with_attached_drone",travel.accepted,travel)
 var land: Dictionary=await pilot.drive_to_actor_goal(fleet,"craft",Vector2(2880,1695),{"speed_limit_m_s":2.5,"max_ticks":1000,"tolerance_m":.3})
 _check("physical_landing",land.accepted and craft.grounded,{"pilot":land,"grounded":craft.grounded,"contacts":craft.contact_count,"y":craft.global_position.y})
 var dock: Dictionary=fleet.dock_actor("craft","berth",Vector2(2880,1680))
 _check("supported_dock_captures",dock.accepted,dock)
 var dock_pos: Vector2=craft.global_position
 await _idle(600)
 _check("dock_cradle_settling_stable",craft.global_position.distance_to(dock_pos)<3.0 and drone.linear_velocity.length()/64<.1,{"dock_drift_m":craft.global_position.distance_to(dock_pos)/64.0,"drone_speed_m_s":drone.linear_velocity.length()/64.0})
 var before_select: Dictionary=fleet.snapshot()
 fleet.select_actor("drone")
 var after_select: Dictionary=fleet.snapshot()
 _check("selection_does_not_teleport",JSON.stringify(before_select.actors)==JSON.stringify(after_select.actors))
 var released: Dictionary=fleet.detach_actor("drone")
 await _idle(1)
 _check("cradle_release_has_no_explosive_energy",released.accepted and drone.linear_velocity.length()/64<1.0,{"released":released.accepted,"speed_m_s":drone.linear_velocity.length()/64.0})
 var route: Dictionary=await pilot.drive_to_actor_goal(fleet,"drone",Vector2(3328,1450),{"speed_limit_m_s":3.0})
 _check("indoor_drone_actuator_travel",route.accepted,route)
 var return_route: Dictionary=await pilot.drive_to_actor_goal(fleet,"drone",craft.to_global(Vector2(166.4,-41.6)),{"speed_limit_m_s":2.0})
 _check("return_to_craft_by_flight",return_route.accepted,return_route)
 var recovery: Dictionary=fleet.attach_actor("drone","craft",{"parent_anchor_px":Vector2(166.4,-41.6)})
 _check("physical_drone_recovery",recovery.accepted,recovery)
 var save: Dictionary=fleet.snapshot()
 var valid: String=Fleet.validate_snapshot(save)
 var save_receipt: Dictionary=fleet.restore(save)
 await _idle(120)
 _check("docked_fleet_restore_stability",valid.is_empty() and save_receipt.accepted and fleet.attachments.size()==2 and fleet.actor("craft").linear_velocity.length()/64<.2,{"validation":valid,"receipt":save_receipt,"constraints":fleet.attachments.size()})
 await _fresh()
 _floor()
 gyro=_spawn("gyro","gyrocrate",Vector2(700,1120),Vector2(0,-4))
 await _idle(180)
 gyro.energy_j=.5
 before_hop=gyro.global_position.y
 await pilot.hold(fleet,"gyro",{"charge":true,"hop":true},20)
 _check("near_empty_flywheel_cannot_create_work",gyro.spin_j<=.5*.82 and gyro.global_position.y>before_hop-2.0,{"spin_j":gyro.spin_j,"energy_j":gyro.energy_j,"rise_m":(before_hop-gyro.global_position.y)/64.0})
 await _fresh()
 _floor()
 buggy=_spawn("buggy","buggy",Vector2(700,1120),Vector2(0,-4))
 await _idle(240)
 buggy.energy_j=.01
 var by: float=buggy.global_position.y
 await pilot.hold(fleet,"buggy",{"hop":true},20)
 _check("near_empty_buggy_cannot_full_hop",buggy.global_position.y>by-2.0 and buggy.energy_j>=0.0,{"rise_m":(by-buggy.global_position.y)/64.0,"energy_j":buggy.energy_j})
 await _fresh()
 drone=_spawn("a","drone",Vector2(700,800))
 var other=_spawn("b","drone",Vector2(800,800))
 var nan_bound: Dictionary=fleet.attach_actor("a","b",{"max_distance_m":NAN})
 var nan_speed: Dictionary=fleet.dock_actor("a","dock",Vector2(700,800),{"max_speed_m_s":NAN})
 _check("nonfinite_capture_bounds_rejected",not nan_bound.accepted and not nan_speed.accepted,{"attach":nan_bound.reason,"dock":nan_speed.reason})
 await pilot.hold(fleet,"a",{"move":Vector2(0,-1)},60)
 var empty_speed: float=-drone.linear_velocity.y/64.0
 await _fresh()
 drone=_spawn("a","drone",Vector2(700,800))
 var cargo: Dictionary=fleet.set_cargo_mass("a",16.0,"salvage:one")
 var duplicate: Dictionary=fleet.set_cargo_mass("a",16.0,"salvage:one")
 await pilot.hold(fleet,"a",{"move":Vector2(0,-1)},60)
 var loaded_speed: float=-drone.linear_velocity.y/64.0
 _check("cargo_mass_changes_real_acceleration",cargo.accepted and not duplicate.accepted and loaded_speed<empty_speed*.8,{"unloaded_1s_m_s":empty_speed,"loaded_1s_m_s":loaded_speed,"mass_kg":drone.mass,"duplicate":duplicate.reason})
 await _fresh()
 _floor()
 # Authored 12 cm threshold followed by an equal descent, no terrain helper.
 var threshold=StaticBody2D.new()
 threshold.collision_layer=1
 threshold.collision_mask=2
 var step_shape=CollisionShape2D.new()
 var step_rect=RectangleShape2D.new()
 step_rect.size=Vector2(480,7.68)
 step_shape.shape=step_rect
 threshold.add_child(step_shape)
 stage.add_child(threshold)
 threshold.position=Vector2(1440,1196.16)
 buggy=_spawn("buggy","buggy",Vector2(700,1120),Vector2(0,-4))
 await _idle(240)
 var step_receipt: Dictionary=await pilot.hold(fleet,"buggy",{"move":Vector2(1,0)},360)
 _check("buggy_threshold_and_descent_contacts",buggy.global_position.x>1900 and step_receipt.maximum_abs_angle_rad<.55,{"final_x_px":buggy.global_position.x,"max_angle_rad":step_receipt.maximum_abs_angle_rad,"step_height_m":.12})
 await pilot.hold(fleet,"buggy",{"brake":true},240)
 var suspension_good: bool=true
 var extents: Array=[]
 for wheel in buggy.wheels:
  var relative: Vector2=buggy.to_local(wheel.global_position)/64.0
  extents.append(_v(relative))
  if relative.y<-.03 or relative.y>.45 or absf(absf(relative.x)-.85)>.03:suspension_good=false
 _check("native_guides_preserve_suspension_travel",suspension_good,{"wheel_centres_local_m":extents,"chassis_speed_m_s":buggy.linear_velocity.length()/64.0})
 await _fresh()
 _floor()
 gyro=_spawn("gyro","gyrocrate",Vector2(700,1120),Vector2(0,-4))
 drone=_spawn("remote","drone",Vector2(1400,600))
 await _idle(180)
 await pilot.hold(fleet,"gyro",{"move":Vector2(1,0),"assistance":"assisted"},90)
 var switching_motion:Dictionary=Profiles.body_state(gyro)
 fleet.select_actor("remote")
 _check("parking_does_not_instantly_change_momentum",_motion_near(switching_motion,Profiles.body_state(gyro),.000001))
 await _idle(180)
 _check("unselected_supported_gyro_parks_by_torque",gyro.linear_velocity.length()/64<.25 and bool(gyro.actuator.parking_brake),{"speed_m_s":gyro.linear_velocity.length()/64.0,"parking":gyro.actuator.parking_brake})
 await pilot.hold(fleet,"gyro",{"move":Vector2(1,0),"assistance":"drift"},90)
 var coasting_speed:float=gyro.linear_velocity.length()/64.0
 fleet.select_actor("remote")
 await _idle(90)
 _check("unselected_drift_preserves_coast",gyro.linear_velocity.length()/64>coasting_speed*.75 and not bool(gyro.actuator.parking_brake),{"before_m_s":coasting_speed,"after_m_s":gyro.linear_velocity.length()/64.0})
 await _fresh()
 drone=_spawn("a","drone",Vector2(700,800),Vector2(3,0))
 drone.assistance="drift"
 var gx: float=drone.global_position.x
 await _idle(60)
 _check("arbitrary_planar_gravity_moves_real_body",drone.global_position.x>gx+80,{"delta_x_m":(drone.global_position.x-gx)/64.0})
 _finish()

func _finish():
 var failed: int=0
 for c in checks:
  if not c.pass:failed+=1
 var report: Dictionary={"schema":"es007-native-physics-qualification-v1","status":"PASS" if failed==0 else "FAIL","engine":Engine.get_version_info(),"backend_class":PhysicsServer2D.get_class(),"checks":checks,"passed":checks.size()-failed,"failed":failed,"metrics":metrics,"wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"rendering":"headless","owner_hardware_or_control_feel":"NOT_RUN"}
 var args=OS.get_cmdline_user_args()
 var output: String = args[0] if not args.is_empty() else "user://physics-qualification-007.json"
 report["source_revision"]=str(args[1]) if args.size()>1 else "UNSPECIFIED"
 var hashes: Dictionary={}
 for path in ["res://scripts/reclamation/actors/actor_profiles.gd","res://scripts/reclamation/actors/planar_actor.gd","res://scripts/reclamation/actors/planar_wheel.gd","res://scripts/reclamation/actors/actor_fleet.gd","res://tests/reclamation/actuator_pilot_007.gd","res://tests/reclamation/physics_qualification_007.gd"]:
  hashes[path]=FileAccess.get_sha256(path)
 report["source_sha256"]=hashes
 var file=FileAccess.open(output,FileAccess.WRITE)
 if file:file.store_string(JSON.stringify(report,"  ")+"\n")
 print("ES007 PHYSICS ",checks.size()-failed,"/",checks.size()," output=",output)
 quit(0 if failed==0 else 1)

func _motion_near(a: Dictionary,b: Dictionary,tol: float)->bool:
 return Vector2(a.position_m[0],a.position_m[1]).distance_to(Vector2(b.position_m[0],b.position_m[1]))<tol and Vector2(a.velocity_m_s[0],a.velocity_m_s[1]).distance_to(Vector2(b.velocity_m_s[0],b.velocity_m_s[1]))<tol and absf(a.angle_rad-b.angle_rad)<tol
func _v(v:Vector2)->Array:return [v.x,v.y]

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
 var braking_receipt: Dictionary=await pilot.hold(fleet,"buggy",{"move":Vector2.ZERO,"brake":true},120)
 _check("buggy_stays_upright_under_braking",braking_receipt.maximum_abs_angle_rad<.5,braking_receipt)
 _check("wheel_brake_stops",buggy.linear_velocity.length()/64<.8,buggy.linear_velocity.length()/64.0)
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
 _finish()

func _finish():
 var failed: int=0
 for c in checks:
  if not c.pass:failed+=1
 var report: Dictionary={"schema":"es007-native-physics-qualification-v1","status":"PASS" if failed==0 else "FAIL","engine":Engine.get_version_info(),"backend_class":PhysicsServer2D.get_class(),"checks":checks,"passed":checks.size()-failed,"failed":failed,"metrics":metrics,"wall_seconds":(Time.get_ticks_msec()-started)/1000.0,"rendering":"headless","owner_hardware_or_control_feel":"NOT_RUN"}
 var args=OS.get_cmdline_user_args()
 var output: String = args[0] if not args.is_empty() else "user://physics-qualification-007.json"
 var file=FileAccess.open(output,FileAccess.WRITE)
 if file:file.store_string(JSON.stringify(report,"  ")+"\n")
 print("ES007 PHYSICS ",checks.size()-failed,"/",checks.size()," output=",output)
 quit(0 if failed==0 else 1)

func _motion_near(a: Dictionary,b: Dictionary,tol: float)->bool:
 return Vector2(a.position_m[0],a.position_m[1]).distance_to(Vector2(b.position_m[0],b.position_m[1]))<tol and Vector2(a.velocity_m_s[0],a.velocity_m_s[1]).distance_to(Vector2(b.velocity_m_s[0],b.velocity_m_s[1]))<tol and absf(a.angle_rad-b.angle_rad)<tol
func _v(v:Vector2)->Array:return [v.x,v.y]

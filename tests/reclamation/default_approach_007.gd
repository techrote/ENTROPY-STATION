extends SceneTree
## Test-only pilot for the ordinary Assisted body-axis flight model.
## Every movement is an admitted turn/throttle/lateral/brake command. This file
## has no actor transform/velocity writes and never selects Vector assistance.
const Game=preload("res://scripts/reclamation/game.gd")
const SOURCES=["scripts/reclamation/game.gd","scripts/reclamation/habitat_bridge.gd","scripts/reclamation/actors/actor_fleet.gd","scripts/reclamation/actors/planar_actor.gd","scripts/reclamation/actors/actor_profiles.gd","world/districts/mooring_loom/geometry.json"]
var game:Node2D
var checks:Array=[]
var trace:Array=[]
var hashes:Dictionary={}
var output:String=""
var phase:String="initial"
var total_ticks:int=0
var admitted:int=0
var peak_speed:float=0.0
var peak_angle:float=0.0
var default_only:bool=true
var start_energy:float=0.0

func _initialize():
 var args=OS.get_cmdline_user_args()
 if args.is_empty():push_error("output receipt path required");quit(2);return
 output=str(args[0]);_run.call_deferred()

func _check(label:String,good:bool,detail:Dictionary={}):
 checks.append({"case":label,"pass":good,"detail":detail})
 print(("PASS " if good else "FAIL ")+label+" "+JSON.stringify(detail))

func _step(controls:Dictionary)->bool:
 var cmd=controls.duplicate(true)
 cmd.merge({"entity_id":"ship","generation":game.fleet.authority_generation,"sequence":game.fleet.last_sequence+1,"assistance":"assisted"},true)
 var result:Dictionary=game.fleet.submit_control(cmd)
 if not result.accepted:return false
 admitted+=1
 await physics_frame
 total_ticks+=1
 var ship=game.fleet.actor("ship")
 peak_speed=maxf(peak_speed,ship.linear_velocity.length()/64.0)
 peak_angle=maxf(peak_angle,absf(wrapf(ship.rotation,-PI,PI)))
 default_only=default_only and ship.assistance=="assisted"
 if total_ticks%20==0:
  trace.append({"phase":phase,"tick":game.tick,"position_px":[ship.global_position.x,ship.global_position.y],"velocity_m_s":[ship.linear_velocity.x/64.0,ship.linear_velocity.y/64.0],"angle_rad":ship.rotation,"grounded":ship.grounded,"throttle":ship.actuator.get("throttle",0),"move":[cmd.get("move",Vector2.ZERO).x,cmd.get("move",Vector2.ZERO).y],"strafe":cmd.get("strafe",0),"brake":cmd.get("brake",false),"recover":cmd.get("recover",false)})
 return true

func _hold(controls:Dictionary,ticks:int)->bool:
 for i in ticks:
  if not await _step(controls):return false
 return true

func _approach(goal:Vector2)->Dictionary:
 # Project requested acceleration into the currently rotated body axes. The
 # game's real default controller remains authoritative; this verification
 # pilot does not change its assistance mode or supply velocity targets to it.
 var body=game.fleet.actor("ship")
 var stable:int=0
 for i in 1800:
  var error:Vector2=(goal-body.global_position)/64.0
  var velocity:Vector2=body.linear_velocity/64.0
  var desired:Vector2=(error*1.2).limit_length(4.0)
  var acceleration:Vector2=(desired-velocity)*2.2+velocity*float(body.profile.damped_drag_s)
  var up:Vector2=Vector2.UP.rotated(body.rotation)
  var right:Vector2=Vector2.RIGHT.rotated(body.rotation)
  var throttle:float=acceleration.dot(up)/float(body.profile.drive_accel_m_s2)
  if throttle<0.0:throttle/=0.45
  var strafe:float=acceleration.dot(right)/(float(body.profile.drive_accel_m_s2)*0.65)
  if not await _step({"move":Vector2(0,-clampf(throttle,-1,1)),"strafe":clampf(strafe,-1,1),"recover":true}):return {"accepted":false,"reason":"command_rejected"}
  if error.length()<.18 and velocity.length()<.25:stable+=1
  else:stable=0
  if stable>=12:return {"accepted":true,"ticks":i+1,"position_px":[body.global_position.x,body.global_position.y],"error_m":error.length(),"speed_m_s":velocity.length()}
 return {"accepted":false,"reason":"body_axis_approach_timeout","position_px":[body.global_position.x,body.global_position.y],"goal_px":[goal.x,goal.y]}

func _run():
 for p in SOURCES:hashes[p]=FileAccess.get_sha256("res://"+p)
 game=Game.new();game.auto_resume_enabled=false;root.add_child(game);game.external_control=true;Engine.max_fps=0
 await physics_frame
 await physics_frame
 var ship=game.fleet.actor("ship")
 var start:Vector2=ship.global_position
 start_energy=ship.energy_j
 _check("ordinary_scene_starts_with_assisted_ship_and_physical_drone",game.ready_ok and game.backend_class=="RapierPhysicsServer2D" and ship.assistance=="assisted" and game.fleet.actor("drone").attached,{"position_px":[start.x,start.y],"backend":game.backend_class,"assistance":ship.assistance})
 phase="body_axis_yaw"
 if not await _hold({"move":Vector2(.4,0)},24):_check("yaw_control_admission",false);_finish();return
 var yaw:float=ship.rotation
 _check("default_turn_command_rotates_real_craft",yaw>.15 and yaw<1.0,{"angle_rad":yaw,"angular_velocity_rad_s":ship.angular_velocity})
 phase="tilted_main_thrust"
 var thrust_start:Vector2=ship.global_position
 if not await _hold({"move":Vector2(0,-1)},36):_check("thrust_control_admission",false);_finish();return
 var thrust_delta:Vector2=(ship.global_position-thrust_start)/64.0
 _check("tilted_body_thrust_moves_in_actual_heading",thrust_delta.x>.3 and thrust_delta.y<-.3 and ship.linear_velocity.length()/64.0>2.0,{"displacement_m":[thrust_delta.x,thrust_delta.y],"speed_m_s":ship.linear_velocity.length()/64.0,"angle_rad":ship.rotation})
 phase="strong_brake_and_upright_recovery"
 await _hold({"brake":true,"recover":true},120)
 _check("ordinary_brake_and_recovery_settle_motion",ship.linear_velocity.length()/64.0<.15 and absf(ship.rotation)<.03,{"speed_m_s":ship.linear_velocity.length()/64.0,"angle_rad":ship.rotation})
 phase="lateral_and_reverse_body_axes_approach"
 var approach:Dictionary=await _approach(Vector2(2880,1500))
 _check("assisted_body_axes_reach_actual_berth_approach",approach.accepted,approach)
 if not approach.accepted:_finish();return
 phase="brake_above_berth"
 await _hold({"brake":true,"recover":true},60)
 var airborne:Dictionary=game.secure_or_release()
 _check("approach_does_not_bypass_physical_landing",not game._ok(airborne),airborne)
 phase="reverse_thrust_descent_to_actual_skid_contact"
 var supported:bool=false
 var landing_speed:float=0.0
 for i in 1000:
  if not await _step({"move":Vector2(0,.12),"recover":true}):break
  if ship.grounded:
   supported=true;landing_speed=ship.linear_velocity.length()/64.0;break
 _check("gentle_descent_reaches_native_skid_support",supported and landing_speed<1.5,{"position_px":[ship.global_position.x,ship.global_position.y],"contact_count":ship.contact_count,"speed_m_s":landing_speed,"grounded":ship.grounded})
 phase="settle_and_secure"
 await _hold({"brake":true,"recover":true},90)
 var clamp:Dictionary=game.secure_or_release()
 _check("ordinary_contact_capture_accepted_after_default_flight",game._ok(clamp) and ship.attached,clamp)
 _check("all_flight_used_default_assistance_and_admitted_controls",default_only and admitted==total_ticks,{"assistance":"assisted","commands_admitted":admitted,"simulated_seconds":float(total_ticks)/60.0,"maximum_speed_m_s":peak_speed,"maximum_angle_rad":peak_angle,"energy_used_j":start_energy-ship.energy_j})
 _finish()

func _finish():
 var after:Dictionary={}
 for p in SOURCES:after[p]=FileAccess.get_sha256("res://"+p)
 _check("runtime_source_custody_stable",after==hashes and not hashes.values().has(""),{"sha256":hashes})
 var failures:int=0
 for item in checks:
  if not item.pass:failures+=1
 var report={"suite":"ES007 ordinary Assisted body-axis approach","status":"PASS" if failures==0 else "FAIL","passed":checks.size()-failures,"failed":failures,"checks":checks,"trace":trace,"source_sha256":hashes,"review_script_sha256":FileAccess.get_sha256(get_script().resource_path),"engine":Engine.get_version_info().string,"backend":PhysicsServer2D.get_class(),"scope":"Native headless actual-scene force-control route; default body-axis assistance only; test pilot is not an in-game objective autopilot or manual owner-feel qualification"}
 var file=FileAccess.open(output,FileAccess.WRITE)
 if file:file.store_string(JSON.stringify(report,"  ")+"\n")
 print("DEFAULT_APPROACH ",checks.size()-failures,"/",checks.size()," output=",output)
 quit(0 if failures==0 else 1)

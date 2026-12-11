extends RefCounted
## Test-only feedback pilot. It submits the same admitted stick/assist commands
## as an owner. It never writes transforms, velocities, contacts or gate state.
var frames: int = 0
var trace: Array = []

func hold(fleet: Node2D, id: String, controls: Dictionary, ticks: int) -> Dictionary:
 var select: Dictionary = fleet.select_actor(id)
 if not bool(select.accepted):return select
 var peak_angle: float = 0.0
 var peak_speed: float = 0.0
 for i in ticks:
  var current=fleet.actor(id)
  peak_angle=maxf(peak_angle,absf(wrapf(current.rotation,-PI,PI)))
  peak_speed=maxf(peak_speed,current.linear_velocity.length()/64.0)
  var cmd:=controls.duplicate(true)
  cmd.merge({"entity_id":id,"generation":fleet.authority_generation,"sequence":fleet.last_sequence+1},true)
  var receipt: Dictionary = fleet.submit_control(cmd)
  if not bool(receipt.accepted):return receipt
  await fleet.get_tree().physics_frame
  frames+=1
 return {"accepted":true,"ticks":ticks,"maximum_abs_angle_rad":peak_angle,"maximum_speed_m_s":peak_speed}

func drive_to_actor_goal(fleet: Node2D, id: String, goal_px: Vector2, options: Dictionary={}) -> Dictionary:
 var selected: Dictionary = fleet.select_actor(id)
 if not selected.accepted:return selected
 var body=fleet.actor(id)
 var max_ticks:=int(options.get("max_ticks",1200))
 var tolerance_px:=float(options.get("tolerance_m",0.18))*64.0
 var speed_tolerance:=float(options.get("speed_tolerance_m_s",0.35))
 var speed_limit:=float(options.get("speed_limit_m_s",4.5))
 var dwell:=int(options.get("dwell_ticks",12))
 var stable: int = 0
 var starting: Vector2 = body.global_position
 var maximum_speed: float = 0.0
 for i in max_ticks:
  var error_m: Vector2 = (goal_px-body.global_position)/64.0
  var velocity_m: Vector2 = body.linear_velocity/64.0
  maximum_speed=maxf(maximum_speed,velocity_m.length())
  var desired: Vector2 = (error_m*1.7).limit_length(speed_limit)
  var input: Vector2 = desired/float(body.profile.max_speed_m_s)
  var cmd := {"entity_id":id,"generation":fleet.authority_generation,"sequence":fleet.last_sequence+1,
   "move":input.limit_length(1.0),"assistance":"vector"}
  var receipt: Dictionary = fleet.submit_control(cmd)
  if not receipt.accepted:return receipt
  if body.global_position.distance_to(goal_px)<tolerance_px and velocity_m.length()<speed_tolerance:stable+=1
  else:stable=0
  if i%30==0:trace.append({"id":id,"tick":fleet.tick,"position_px":[body.global_position.x,body.global_position.y],"velocity_m_s":[velocity_m.x,velocity_m.y]})
  if stable>=dwell:
   return {"accepted":true,"reason":"goal_reached_by_actuators","ticks":i+1,
    "distance_m":starting.distance_to(body.global_position)/64.0,"error_m":error_m.length(),"maximum_speed_m_s":maximum_speed}
  await fleet.get_tree().physics_frame
  frames+=1
 return {"accepted":false,"reason":"actuator_pilot_timeout","ticks":max_ticks,
  "goal_px":[goal_px.x,goal_px.y],"position_px":[body.global_position.x,body.global_position.y],
  "error_m":body.global_position.distance_to(goal_px)/64.0,"maximum_speed_m_s":maximum_speed}

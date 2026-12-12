extends RefCounted
## Original ES-007 profiles. Canonical quantities are SI; Canvas conversions
## happen only at the RigidBody2D boundary. No donor implementation is copied.
const PIXELS_PER_METRE: float = 64.0
const ASSISTANCE: Array[String] = ["assisted", "damped", "drift", "vector"]
const FAMILIES: Array[String] = ["spacecraft", "drone", "gyrocrate", "buggy"]

static func profile(family: String) -> Dictionary:
 var p := {"family": family, "name": "", "size_m": Vector2.ONE, "mass_kg": 1.0,
  "inertia_kg_m2": 1.0, "max_speed_m_s": 8.0, "drive_accel_m_s2": 12.0,
  "brake_accel_m_s2": 24.0, "turn_rate_rad_s": 4.2, "turn_accel_rad_s2": 32.0,
  "response_s": 0.065, "damped_drag_s": 1.4, "capacity_j": 1800000.0,
  "idle_w": 12.0, "actuator_w": 1800.0, "max_cargo_kg": 20.0,
  "radius_m": 0.0, "wheel_radius_m": 0.0, "wheel_mass_kg": 0.0,
  "color": Color("7bd9e9"), "robotic": true}
 match family:
  "spacecraft":
   p.merge({"name": "Kestrel / orbital lander", "size_m": Vector2(5.2,3.2),
    "mass_kg": 680.0, "inertia_kg_m2": 2135.0, "max_speed_m_s": 15.0,
    "drive_accel_m_s2": 20.0, "brake_accel_m_s2": 30.0,
    "turn_rate_rad_s": 3.8, "turn_accel_rad_s2": 26.0,
    "capacity_j": 24000000.0, "idle_w": 80.0, "actuator_w": 18000.0,
    "max_cargo_kg": 250.0, "color": Color("dfb778")},true)
  "drone":
   p.merge({"name": "Mote / survey drone", "size_m": Vector2(0.88,0.64),
    "mass_kg": 18.0, "inertia_kg_m2": 1.78, "max_speed_m_s": 7.5,
    "drive_accel_m_s2": 17.0, "brake_accel_m_s2": 28.0,
    "turn_rate_rad_s": 5.2, "turn_accel_rad_s2": 40.0,
    "damped_drag_s": 2.2, "capacity_j": 1800000.0, "actuator_w": 1600.0,
    "max_cargo_kg": 16.0, "color": Color("87e6db")},true)
  "gyrocrate":
   p.merge({"name": "Tumbler / flywheel scout", "size_m": Vector2(1.06,1.06),
    "radius_m": 0.53, "mass_kg": 54.0, "inertia_kg_m2": 7.58,
    "max_speed_m_s": 5.2, "turn_rate_rad_s": 10.0, "turn_accel_rad_s2": 32.0,
    "drive_accel_m_s2": 9.0, "actuator_w": 950.0, "capacity_j": 2600000.0,
    "max_cargo_kg": 35.0, "color": Color("f2b665")},true)
  "buggy":
   p.merge({"name": "Rook / sprung crawler", "size_m": Vector2(2.3,1.2),
    "mass_kg": 142.0, "inertia_kg_m2": 58.0, "max_speed_m_s": 8.0,
    "wheel_radius_m": 0.31, "wheel_mass_kg": 12.0,
    "drive_accel_m_s2": 8.0, "brake_accel_m_s2": 18.0,
    "turn_rate_rad_s": 3.5, "turn_accel_rad_s2": 19.0,
    "actuator_w": 2400.0, "capacity_j": 5600000.0,
    "max_cargo_kg": 80.0, "color": Color("b8c77b")},true)
  _:
   return {}
 return p

static func to_canvas(vector_m: Vector2) -> Vector2:
 return Vector2(vector_m.x,-vector_m.y)*PIXELS_PER_METRE

static func to_metres(vector_px: Vector2) -> Vector2:
 return Vector2(vector_px.x,-vector_px.y)/PIXELS_PER_METRE

static func body_state(body: RigidBody2D) -> Dictionary:
 var pose: Transform2D = PhysicsServer2D.body_get_state(body.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM)
 var velocity: Vector2 = PhysicsServer2D.body_get_state(body.get_rid(),PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY)
 var omega: float = PhysicsServer2D.body_get_state(body.get_rid(),PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY)
 var pos := to_metres(pose.origin)
 var vel := to_metres(velocity)
 return {"position_m":[pos.x,pos.y],"angle_rad":-pose.get_rotation(),
  "velocity_m_s":[vel.x,vel.y],"angular_velocity_rad_s":-omega}

static func valid_number(v: Variant, bound: float = 1000000.0) -> bool:
 return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) <= bound

static func valid_pair(v: Variant, bound: float = 1000000.0) -> bool:
 return v is Array and v.size()==2 and valid_number(v[0],bound) and valid_number(v[1],bound)

static func validate_body_state(v: Variant) -> String:
 if not v is Dictionary:return "body_state_not_dictionary"
 for key in ["position_m","angle_rad","velocity_m_s","angular_velocity_rad_s"]:
  if not v.has(key):return "missing_body_"+key
 if not valid_pair(v.position_m,100000.0) or not valid_pair(v.velocity_m_s,2000.0):return "invalid_planar_vector"
 if not valid_number(v.angle_rad,1000000.0) or not valid_number(v.angular_velocity_rad_s,1000.0):return "invalid_planar_rotation"
 for forbidden in ["z","position_xyz","quaternion_xyzw","physics_domain_3d"]:
  if v.has(forbidden):return "legacy_or_nonplanar_body_state"
 return ""

static func restore_body(body: RigidBody2D, v: Dictionary) -> void:
 var pos := to_canvas(Vector2(v.position_m[0],v.position_m[1]))
 var pose := Transform2D(-float(v.angle_rad),pos)
 body.global_transform=pose
 body.linear_velocity=to_canvas(Vector2(v.velocity_m_s[0],v.velocity_m_s[1]))
 body.angular_velocity=-float(v.angular_velocity_rad_s)
 PhysicsServer2D.body_set_state(body.get_rid(),PhysicsServer2D.BODY_STATE_TRANSFORM,pose)
 PhysicsServer2D.body_set_state(body.get_rid(),PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY,body.linear_velocity)
 PhysicsServer2D.body_set_state(body.get_rid(),PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY,body.angular_velocity)

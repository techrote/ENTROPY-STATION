extends RigidBody2D
## One authoritative physical chassis. All movement is force, torque or an
## explicitly paid supported hop. Presentation only reads the resulting pose.
const Profiles = preload("res://scripts/reclamation/actors/actor_profiles.gd")
const Wheel = preload("res://scripts/reclamation/actors/planar_wheel.gd")
const PPM: float = Profiles.PIXELS_PER_METRE

var entity_id: String = ""
var family: String = ""
var profile: Dictionary = {}
var assistance: String = "assisted"
var energy_j: float = 0.0
var integrity: float = 1.0
var temperature_k: float = 293.15
var cargo_kg: float = 0.0
var gravity_m_s2 := Vector2(0,-4.0)
var environment_temperature_k: float = 293.15
var radiation_w_kg: float = 0.0
var attached: bool = false
var controlled: bool = false
var procedural_skin_enabled: bool = true
var grounded: bool = false
var support_normal := Vector2.UP
var contact_count: int = 0
var tick: int = 0
var spin_j: float = 0.0
var flywheel_omega: float = 0.0
var wheels: Array[RigidBody2D] = []
var assembly_nodes: Array[Node] = []
var actuator: Dictionary = {}
var _command: Dictionary = {}
var _command_age: float = 10.0
var _throttle: float = 0.0
var _cooldown: float = 0.0
var _previous_hop: bool = false
var _previous_contacts: int = 0
var _last_velocity := Vector2.ZERO
var _last_torque_nm: float = 0.0
var _selected_glow: float = 0.0
var _support_body: Object
var _support_point := Vector2.ZERO
var _wheel_torques: Array[float] = [0.0,0.0]

func configure(id: String, actor_family: String) -> bool:
 profile=Profiles.profile(actor_family)
 if id.is_empty() or profile.is_empty():return false
 entity_id=id
 family=actor_family
 name=id.validate_node_name()
 mass=float(profile.mass_kg)
 inertia=float(profile.inertia_kg_m2)*PPM*PPM
 energy_j=float(profile.capacity_j)
 gravity_scale=0.0
 linear_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
 angular_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
 linear_damp=0.0
 angular_damp=0.0
 can_sleep=false
 contact_monitor=true
 max_contacts_reported=12
 continuous_cd=RigidBody2D.CCD_MODE_CAST_SHAPE
 collision_layer=2
 collision_mask=1|2|4
 physics_material_override=PhysicsMaterial.new()
 physics_material_override.friction=0.82 if family=="gyrocrate" else 0.75
 physics_material_override.bounce=0.03
 _build_shape()
 return true

func _build_shape() -> void:
 if family=="gyrocrate":
  var circle := CircleShape2D.new()
  circle.radius=float(profile.radius_m)*PPM
  _add_shape(circle,Vector2.ZERO)
 elif family=="buggy":
  var box := RectangleShape2D.new()
  box.size=Vector2(1.9,0.48)*PPM
  _add_shape(box,Vector2(0,-0.15)*PPM)
  var cab := RectangleShape2D.new()
  cab.size=Vector2(0.86,0.30)*PPM
  _add_shape(cab,Vector2(-0.12,-0.51)*PPM)
 elif family=="spacecraft":
  var hull := ConvexPolygonShape2D.new()
  hull.points=_poly([Vector2(-2.0,0.8),Vector2(-2.0,-0.4),Vector2(-0.8,-1.55),Vector2(0.7,-1.55),Vector2(2.0,-0.4),Vector2(2.0,0.8)], PPM)
  _add_shape(hull,Vector2.ZERO)
  for side in [-1.0,1.0]:
   var skid := RectangleShape2D.new()
   skid.size=Vector2(1.15,0.18)*PPM
   _add_shape(skid,Vector2(side*2.02,1.51)*PPM)
   var strut := CapsuleShape2D.new()
   strut.radius=0.09*PPM
   strut.height=0.9*PPM
   _add_shape(strut,Vector2(side*1.85,1.0)*PPM,side*-0.22)
 else:
  var hull := ConvexPolygonShape2D.new()
  hull.points=_poly([Vector2(-.44,.18),Vector2(-.44,-.10),Vector2(-.25,-.32),Vector2(.25,-.32),Vector2(.44,-.10),Vector2(.44,.18),Vector2(.28,.32),Vector2(-.28,.32)], PPM)
  _add_shape(hull,Vector2.ZERO)

func _add_shape(shape: Shape2D, offset: Vector2, angle: float=0.0) -> void:
 var node := CollisionShape2D.new()
 node.shape=shape
 node.position=offset
 node.rotation=angle
 add_child(node)

func build_assembly(root: Node2D) -> void:
 if family!="buggy":return
 for side in [-1.0,1.0]:
  var wheel=Wheel.new()
  wheel.name=entity_id+"_wheel_"+("left" if side<0 else "right")
  wheel.mass=float(profile.wheel_mass_kg)
  wheel.radius_m=float(profile.wheel_radius_m)
  wheel.inertia=0.5*wheel.mass*wheel.radius_m*wheel.radius_m*PPM*PPM
  wheel.gravity_scale=0.0
  wheel.linear_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
  wheel.angular_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
  wheel.linear_damp=0.0
  wheel.angular_damp=0.01
  wheel.can_sleep=false
  wheel.contact_monitor=true
  wheel.max_contacts_reported=8
  wheel.continuous_cd=RigidBody2D.CCD_MODE_CAST_SHAPE
  wheel.collision_layer=2
  wheel.collision_mask=1|2|4
  wheel.physics_material_override=PhysicsMaterial.new()
  wheel.physics_material_override.friction=1.12
  wheel.physics_material_override.bounce=0.0
  var shape := CollisionShape2D.new()
  var circle := CircleShape2D.new()
  circle.radius=wheel.radius_m*PPM
  shape.shape=circle
  wheel.add_child(shape)
  root.add_child(wheel)
  wheel.global_transform=global_transform*Transform2D(0,Vector2(side*0.85,0.24)*PPM)
  wheel.add_collision_exception_with(self)
  add_collision_exception_with(wheel)
  wheels.append(wheel)
  assembly_nodes.append(wheel)
  # Groove permits genuine wheel suspension travel and unconstrained axle spin.
  # Spring supplies load support; equal/opposite chassis reactions are native.
  var groove := GrooveJoint2D.new()
  groove.name=wheel.name+"_guide"
  groove.length=0.42*PPM
  groove.initial_offset=0.24*PPM
  groove.disable_collision=true
  root.add_child(groove)
  groove.global_transform=global_transform*Transform2D(0,Vector2(side*0.85,0.0)*PPM)
  groove.node_a=groove.get_path_to(self)
  groove.node_b=groove.get_path_to(wheel)
  assembly_nodes.append(groove)
 for wheel in wheels:
  for other in wheels:
   if wheel!=other:wheel.add_collision_exception_with(other)

func accept_control(value: Dictionary) -> void:
 _command=value.duplicate(true)
 _command_age=0.0
 if value.has("assistance"):assistance=str(value.assistance)
 sleeping=false

func cancel_control() -> void:
 _command={}
 _command_age=10.0
 _throttle=0.0
 _previous_hop=false
 for wheel in wheels:wheel.motor_torque_nm=0.0

func set_environment(gravity: Vector2, ambient_k: float=293.15, radiation: float=0.0) -> bool:
 if not gravity.is_finite() or gravity.length()>50.0 or not is_finite(ambient_k) or ambient_k<1.0 or ambient_k>2000.0 or not is_finite(radiation) or radiation<0.0:return false
 gravity_m_s2=gravity
 environment_temperature_k=ambient_k
 radiation_w_kg=radiation
 for wheel in wheels:wheel.gravity_m_s2=gravity
 return true

func set_cargo_mass(value_kg: float) -> Dictionary:
 if not is_finite(value_kg) or value_kg<0 or value_kg>float(profile.max_cargo_kg):return {"accepted":false,"reason":"cargo_mass_out_of_range"}
 var before := mass
 cargo_kg=value_kg
 mass=float(profile.mass_kg)+cargo_kg
 # Cargo is secured close to chassis centre; finite declared gyration radius.
 inertia=(float(profile.inertia_kg_m2)+cargo_kg*0.16)*PPM*PPM
 return {"accepted":true,"entity_id":entity_id,"before_mass_kg":before,"after_mass_kg":mass,"cargo_kg":cargo_kg,"cargo_radius_m":0.4}

func receive_energy(joules: float) -> Dictionary:
 if not is_finite(joules) or joules<0.0:return {"accepted":false,"reason":"invalid_charge"}
 var accepted := minf(joules,float(profile.capacity_j)-energy_j)
 energy_j+=accepted
 return {"accepted":true,"entity_id":entity_id,"accepted_j":accepted,"unused_j":joules-accepted}

func repair(amount: float) -> Dictionary:
 if not is_finite(amount) or amount<0.0:return {"accepted":false,"reason":"invalid_repair"}
 var accepted := minf(amount,1.0-integrity)
 integrity+=accepted
 return {"accepted":true,"entity_id":entity_id,"integrity_restored":accepted}

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
 var dt := state.step
 tick+=1
 _command_age+=dt
 _cooldown=maxf(0.0,_cooldown-dt)
 var command: Dictionary = _command if _command_age<0.25 and controlled else {}
 var move: Vector2 = command.get("move",Vector2.ZERO)
 var brake := bool(command.get("brake",false))
 var recover := bool(command.get("recover",false))
 var g := Vector2(gravity_m_s2.x,-gravity_m_s2.y)
 var velocity_m := state.linear_velocity/PPM
 var omega := state.angular_velocity
 var angle := state.transform.get_rotation()
 _read_support(state,g)
 var parked := not controlled and grounded and family in ["gyrocrate","buggy"] and assistance!="drift"
 if parked:brake=true
 # Pairwise suspension force is expressed in SI and applied to the two
 # actual bodies. The native groove constrains axle travel, not tyre traction.
 for i in wheels.size():
  var wheel=wheels[i]
  var side: float = -1.0 if i==0 else 1.0
  var lever_px := state.transform.basis_xform(Vector2(side*.85,-.20)*PPM)
  var anchor_px := state.transform.origin+lever_px
  var down := Vector2.DOWN.rotated(angle)
  var length_m: float = (wheel.global_position-anchor_px).dot(down)/PPM
  var point_velocity := state.linear_velocity+Vector2(-lever_px.y,lever_px.x)*omega
  var separating_m_s: float = (wheel.linear_velocity-point_velocity).dot(down)/PPM
  var spring_n := clampf((0.44-length_m)*3200.0-separating_m_s*360.0,-1600.0,2400.0)
  var pair_force := down*spring_n
  wheel.spring_force_n=pair_force
  state.apply_force(-pair_force*PPM,lever_px)
 var force_n := Vector2.ZERO
 var torque_nm: float = 0.0
 var requested_w: float = float(profile.idle_w)
 var event_spent_j: float = 0.0
 var powered := integrity>0.05 and energy_j>0.0 and temperature_k<620.0 and not attached
 var thrust_fraction: float = 0.0
 if powered:
  if family in ["spacecraft","drone"]:
   var throttle := clampf(-move.y,-1.0,1.0)
   if bool(command.get("primary",false)):throttle=1.0
   if throttle<0:throttle*=0.45
   _throttle=lerpf(_throttle,throttle,1.0-exp(-dt/float(profile.response_s)))
   var strafe := clampf(float(command.get("strafe",0.0)),-1.0,1.0)
   thrust_fraction=absf(_throttle)+absf(strafe)*0.65
   var thrust_axis := Vector2.UP.rotated(angle)
   force_n=(thrust_axis*_throttle+Vector2.RIGHT.rotated(angle)*strafe*0.65)*float(profile.drive_accel_m_s2)*float(profile.mass_kg)
   var turn := clampf(move.x+float(command.get("trim",0.0)),-1.0,1.0)
   if absf(turn)>0.001 or assistance!="drift" or brake:
    var turn_accel := clampf((turn*float(profile.turn_rate_rad_s)-omega)/0.11,-float(profile.turn_accel_rad_s2),float(profile.turn_accel_rad_s2))
    torque_nm=turn_accel*inertia/(PPM*PPM)
   if recover:
    torque_nm=clampf(-wrapf(angle,-PI,PI)*18.0-omega*7.0,-float(profile.turn_accel_rad_s2),float(profile.turn_accel_rad_s2))*inertia/(PPM*PPM)
   if assistance=="vector":
    # Optional direct flight aid, still a bounded actuator rather than motion authority.
    var desired: Vector2 = move.limit_length(1.0)*float(profile.max_speed_m_s)
    var accel := ((desired-velocity_m)/0.28-g).limit_length(float(profile.drive_accel_m_s2)+g.length())
    force_n=accel*mass
    torque_nm=clampf(-wrapf(angle,-PI,PI)*20.0-omega*8.0,-float(profile.turn_accel_rad_s2),float(profile.turn_accel_rad_s2))*inertia/(PPM*PPM)
    thrust_fraction=accel.length()/float(profile.drive_accel_m_s2)
   else:
    if assistance=="assisted" and not grounded:force_n-=g*mass
    var damping := 0.0 if assistance=="drift" else float(profile.damped_drag_s)
    if brake:damping=9.5
    var braking := (-velocity_m*damping*mass).limit_length(float(profile.brake_accel_m_s2)*float(profile.mass_kg))
    force_n+=braking
    # Overspeed uses counter-thrust, never a hidden velocity clamp.
    var overspeed := velocity_m.length()-float(profile.max_speed_m_s)
    if overspeed>0.0:force_n-=velocity_m.normalized()*minf(overspeed*5.0,float(profile.brake_accel_m_s2))*float(profile.mass_kg)
   var max_force := float(profile.mass_kg)*(float(profile.drive_accel_m_s2)+8.0)
   force_n=force_n.limit_length(max_force)
   requested_w+=float(profile.actuator_w)*(force_n.length()/maxf(1.0,mass*float(profile.drive_accel_m_s2))+absf(turn)*0.12)
  elif family=="gyrocrate":
   var drive := clampf(move.x,-1.0,1.0)
   var charge := bool(command.get("charge",false)) or bool(command.get("primary",false))
   var desired_spin := drive*float(profile.turn_rate_rad_s)
   torque_nm=clampf((desired_spin-omega)*7.5,-float(profile.turn_accel_rad_s2),float(profile.turn_accel_rad_s2))*inertia/(PPM*PPM)
   if absf(drive)<.001 and not brake and not recover:torque_nm=0.0
   if charge:
    # Electrical work is reserved before storing any mechanical energy.
    var reserve_j := minf(maxf(0.0,energy_j-float(profile.idle_w)*dt),1000.0*dt)
    var old_spin_j := 0.5*0.42*flywheel_omega*flywheel_omega
    var new_spin_j := minf(887.25,old_spin_j+reserve_j*0.82)
    var paid_j := (new_spin_j-old_spin_j)/0.82
    energy_j-=paid_j
    event_spent_j+=paid_j
    flywheel_omega=sqrt(2.0*new_spin_j/0.42)
   else:flywheel_omega=move_toward(flywheel_omega,0.0,0.7*dt)
   spin_j=0.5*0.42*flywheel_omega*flywheel_omega
   var hop := bool(command.get("hop",false))
   if hop and not _previous_hop and grounded and _cooldown<=0.0 and spin_j>25.0:
    var hop_speed := minf(5.0,sqrt(2.0*spin_j*0.72/mass))
    var up := -g.normalized() if g.length_squared()>.001 else -support_normal
    if g.length_squared()<.001:up=support_normal
    _supported_impulse(state,up*hop_speed*mass*PPM)
    var spent_spin_j := 0.5*mass*hop_speed*hop_speed/0.72
    spin_j=maxf(0.0,spin_j-spent_spin_j)
    flywheel_omega=sqrt(2.0*spin_j/0.42)
    _cooldown=0.45
   _previous_hop=hop
   if brake:torque_nm=clampf(-omega*18.0,-45.0,45.0)*inertia/(PPM*PPM)
   if recover:torque_nm=clampf(-wrapf(angle,-PI,PI)*18.0-omega*6.0,-35.0,35.0)*inertia/(PPM*PPM)
   requested_w+=float(profile.actuator_w)*(absf(drive)*0.65+(0.2 if recover else 0.0))
  elif family=="buggy":
   var drive := clampf(move.x-move.y,-1.0,1.0)
   var wheel_limit := float(profile.mass_kg)*(5.5 if brake else minf(3.2,float(profile.drive_accel_m_s2)))*float(profile.wheel_radius_m)*0.5
   for i in wheels.size():
    var wheel=wheels[i]
    var target := drive*float(profile.max_speed_m_s)/float(profile.wheel_radius_m)
    if brake:target=0.0
    var axle := clampf((target-wheel.angular_velocity)*(30.0 if brake else 18.0),-wheel_limit,wheel_limit)
    if absf(drive)<.001 and not brake:axle=0.0
    if brake:
     # A dissipative brake may not reverse an unloaded wheel in one step.
     var stop_torque: float = absf(wheel.angular_velocity)*wheel.inertia/(PPM*PPM*dt)
     axle=clampf(axle,-stop_torque,stop_torque)
    _wheel_torques[i]=axle
    torque_nm-=axle
   var lean := float(command.get("trim",0.0))
   if absf(lean)>.001:torque_nm+=clampf((lean*3.0-omega)*8.0,-19.0,19.0)*inertia/(PPM*PPM)
   if grounded and assistance!="drift":
    var supported_angle := support_normal.angle()+PI*0.5
    torque_nm+=clampf(wrapf(supported_angle-angle,-PI,PI)*15.0-omega*5.0,-18.0,18.0)*inertia/(PPM*PPM)
   if recover:torque_nm+=clampf(-wrapf(angle,-PI,PI)*16.0-omega*6.0,-25.0,25.0)*inertia/(PPM*PPM)
   var hop := bool(command.get("hop",false)) or bool(command.get("primary",false))
   if hop and not _previous_hop and grounded and _cooldown<=0.0:
    var up := -g.normalized() if g.length_squared()>.001 else support_normal
    var assembly_mass := mass+float(profile.wheel_mass_kg)*2.0
    var available_j := maxf(0.0,energy_j-float(profile.idle_w)*dt)
    var hop_speed := minf(2.8,sqrt(2.0*available_j*0.70/assembly_mass))
    var paid_j := 0.5*assembly_mass*hop_speed*hop_speed/0.70
    energy_j-=paid_j
    event_spent_j+=paid_j
    if hop_speed>0.03:_supported_impulse(state,up*assembly_mass*hop_speed*PPM)
    _cooldown=0.65
   _previous_hop=hop
   requested_w+=float(profile.actuator_w)*(absf(drive)+(0.15 if recover else 0.0))
 else:
  _throttle=0.0
  _wheel_torques=[0.0,0.0]
 # Positive mechanical work is included in the electrical budget; hover and
 # actuator overhead remain nonzero even at zero mechanical velocity.
 var mechanical_w := maxf(0.0,force_n.dot(velocity_m)+torque_nm*omega)
 for i in wheels.size():mechanical_w+=maxf(0.0,_wheel_torques[i]*wheels[i].angular_velocity)
 requested_w+=mechanical_w/0.72
 var energy_scale := minf(1.0,energy_j/maxf(0.00001,requested_w*dt))
 if not powered:energy_scale=0.0
 force_n*=energy_scale
 torque_nm*=energy_scale
 for i in wheels.size():
  wheels[i].motor_torque_nm=_wheel_torques[i]*energy_scale
  wheels[i].gravity_m_s2=gravity_m_s2
 state.apply_central_force((g*mass+force_n)*PPM)
 state.apply_torque(torque_nm*PPM*PPM)
 _last_torque_nm=torque_nm
 var spent := minf(energy_j,requested_w*dt if powered else float(profile.idle_w)*dt)
 energy_j=maxf(0.0,energy_j-spent)
 # Robotics exchange heat and take radiation/overheat exposure; no O2 demand.
 temperature_k+=(environment_temperature_k-temperature_k)*dt*0.015+(spent+event_spent_j)*0.0000012+radiation_w_kg*dt*0.001
 if temperature_k>480.0:integrity=maxf(0.0,integrity-(temperature_k-480.0)*dt*0.00004)
 if contact_count>0 and _previous_contacts==0 and _last_velocity.length()>9.0:
  var impact_loss := maxf(0.0,_last_velocity.length()-velocity_m.length())
  integrity=maxf(0.0,integrity-minf(0.65,pow(maxf(0.0,impact_loss-7.0),2)*0.006))
 _previous_contacts=contact_count
 _last_velocity=velocity_m
 actuator={"force_n":[force_n.x,-force_n.y],"torque_nm":-torque_nm,
  "throttle":_throttle,"power_w":(spent+event_spent_j)/dt,"energy_scale":energy_scale,
  "assistance":assistance,"powered":powered,"parking_brake":parked,"wheel_torques_nm":_wheel_torques.duplicate(),
  "flywheel_j":spin_j,"cooldown_s":_cooldown,"tick":tick}
 queue_redraw()

func _read_support(state: PhysicsDirectBodyState2D, g: Vector2) -> void:
 grounded=false
 _support_body=null
 contact_count=state.get_contact_count()
 var up := -g.normalized() if g.length_squared()>0.001 else Vector2.UP
 for i in contact_count:
  # Rapier contact normals already use the world basis (local means this body).
  var normal := state.get_contact_local_normal(i).normalized()
  if normal.dot(up)>0.3:
   grounded=true
   support_normal=normal
   _support_body=state.get_contact_collider_object(i)
   _support_point=state.get_contact_local_position(i)
 for wheel in wheels:
  if wheel.supported:
   grounded=true
   support_normal=wheel.support_normal
   _support_body=wheel.support_body
   _support_point=wheel.support_point
  contact_count+=wheel.contact_count

func _supported_impulse(state: PhysicsDirectBodyState2D, impulse_px: Vector2) -> void:
 state.apply_central_impulse(impulse_px)
 if is_instance_valid(_support_body) and _support_body is RigidBody2D:
  _support_body.apply_impulse(-impulse_px,_support_point-_support_body.global_position)

func observation() -> Dictionary:
 var motion := Profiles.body_state(self)
 motion.merge({"entity_id":entity_id,"family":family,"name":profile.name,
  "physics_domain":"2d","tick":tick,"world_px":global_position,
  "mass_kg":mass,"inertia_kg_m2":inertia/(PPM*PPM),"cargo_kg":cargo_kg,
  "size_m":profile.size_m,"grounded":grounded,"contacts":contact_count,
  "energy_j":energy_j,"energy_fraction":energy_j/float(profile.capacity_j),
  "integrity":integrity,"temperature_k":temperature_k,"robotic":true,
  "oxygen_demand_mol_s":0.0,"attached":attached,"controlled":controlled,
  "assistance":assistance,"actuator":actuator.duplicate(true)},true)
 return motion

func snapshot() -> Dictionary:
 var parts: Array = []
 for wheel in wheels:parts.append(Profiles.body_state(wheel))
 return {"schema_version":1,"entity_id":entity_id,"family":family,"physics_domain":"2d",
  "motion":Profiles.body_state(self),"wheels":parts,"cargo_kg":cargo_kg,
  "energy_j":energy_j,"integrity":integrity,"temperature_k":temperature_k,
  "gravity_m_s2":[gravity_m_s2.x,gravity_m_s2.y],"assistance":assistance,
  "flywheel_omega":flywheel_omega,"cooldown_s":_cooldown,"throttle":_throttle}

static func validate_snapshot(s: Variant) -> String:
 if not s is Dictionary:return "actor_not_dictionary"
 if s.get("schema_version")!=1 or s.get("physics_domain")!="2d":return "actor_schema_or_nonplanar_legacy"
 if not s.get("entity_id") is String or s.entity_id.is_empty():return "actor_identity"
 var p := Profiles.profile(str(s.get("family","")))
 if p.is_empty():return "actor_family"
 var bad := Profiles.validate_body_state(s.get("motion"))
 if not bad.is_empty():return bad
 if not s.get("wheels") is Array or s.wheels.size()!=(2 if s.family=="buggy" else 0):return "actor_wheel_assembly"
 for wheel in s.wheels:
  bad=Profiles.validate_body_state(wheel)
  if not bad.is_empty():return bad
 for key in ["cargo_kg","energy_j","integrity","temperature_k","flywheel_omega","cooldown_s","throttle"]:
  if not Profiles.valid_number(s.get(key),100000000.0):return "actor_scalar_"+key
 if s.cargo_kg<0 or s.cargo_kg>p.max_cargo_kg or s.energy_j<0 or s.energy_j>p.capacity_j or s.integrity<0 or s.integrity>1 or s.temperature_k<1 or s.temperature_k>2000:return "actor_resource_range"
 if s.flywheel_omega<0 or s.flywheel_omega>65.01 or s.cooldown_s<0 or s.cooldown_s>1 or absf(s.throttle)>1.0:return "actor_actuator_range"
 if not Profiles.valid_pair(s.get("gravity_m_s2"),50) or not s.get("assistance") in Profiles.ASSISTANCE:return "actor_environment_or_assistance"
 return ""

func restore_state(s: Dictionary) -> void:
 # Fleet validates the complete graph before any body is changed. This is the
 # sole supported load-time transform write; ordinary play never calls it.
 set_cargo_mass(float(s.cargo_kg))
 energy_j=float(s.energy_j)
 integrity=float(s.integrity)
 temperature_k=float(s.temperature_k)
 gravity_m_s2=Vector2(s.gravity_m_s2[0],s.gravity_m_s2[1])
 assistance=str(s.assistance)
 flywheel_omega=float(s.flywheel_omega)
 spin_j=.5*.42*flywheel_omega*flywheel_omega
 _cooldown=float(s.cooldown_s)
 cancel_control()
 _throttle=float(s.throttle)
 Profiles.restore_body(self,s.motion)
 for i in wheels.size():Profiles.restore_body(wheels[i],s.wheels[i])

func _process(_delta: float) -> void:
 # Visual interpolation is engine-owned; this loop only refreshes decoration.
 queue_redraw()

func _draw() -> void:
 if profile.is_empty() or not procedural_skin_enabled:return
 var color: Color = profile.color
 if family=="gyrocrate":
  var r := float(profile.radius_m)*PPM
  draw_circle(Vector2.ZERO,r,Color("242d32"))
  draw_arc(Vector2.ZERO,r-2,0,TAU,64,color,4,true)
  draw_rect(Rect2(Vector2(-.34,-.34)*PPM,Vector2(.68,.68)*PPM),Color("73644e"))
  draw_arc(Vector2.ZERO,r*.72,0,TAU,48,Color("b5a48b"),3,true)
  for i in 8:
   var v := Vector2.RIGHT.rotated(TAU*float(i)/8.0)
   draw_line(v*r*.73,v*r*.94,Color("c8a46d"),2,true)
  draw_circle(Vector2.ZERO,r*.22,Color("182a2e"))
  draw_arc(Vector2.ZERO,r*.33,-PI*.5,-PI*.5+TAU*clampf(spin_j/887.25,0,1),32,Color("8be9df"),3,true)
 elif family=="buggy":
  var body := _poly([Vector2(-1.05,.05),Vector2(-.8,-.42),Vector2(-.55,-.68),Vector2(.32,-.68),Vector2(.78,-.35),Vector2(1.05,-.24),Vector2(1.05,.14),Vector2(-1.05,.14)], PPM)
  draw_colored_polygon(body,Color("3a4740"))
  draw_polyline(body+PackedVector2Array([body[0]]),color,2,true)
  draw_rect(Rect2(Vector2(-.5,-.58)*PPM,Vector2(.65,.22)*PPM),Color("4f9b9a"))
  draw_line(Vector2(-.85,0)*PPM,Vector2(-.85,.25)*PPM,Color("c9b681"),4,true)
  draw_line(Vector2(.85,0)*PPM,Vector2(.85,.25)*PPM,Color("c9b681"),4,true)
  for i in 5:draw_line(Vector2(-.8+float(i)*.17,-.2)*PPM,Vector2(-.74+float(i)*.17,-.03)*PPM,Color("708275"),3,true)
  draw_circle(Vector2(.97,-.22)*PPM,4,Color("c8f6d8"))
 else:
  var s: float = 1.0 if family=="spacecraft" else 0.17
  var hull := _poly([Vector2(-2.0,.8),Vector2(-2.0,-.4),Vector2(-.8,-1.55),Vector2(.7,-1.55),Vector2(2.0,-.4),Vector2(2.0,.8)], PPM*s)
  draw_colored_polygon(hull,Color("303e46"))
  draw_polyline(hull+PackedVector2Array([hull[0]]),color,2,true)
  var inset := _poly([Vector2(-1.72,.35),Vector2(-1.6,-.4),Vector2(-.65,-1.28),Vector2(.58,-1.28),Vector2(1.6,-.4),Vector2(1.72,.35)], PPM*s)
  draw_colored_polygon(inset,Color("6b776f") if family=="spacecraft" else Color("5e9996"))
  draw_colored_polygon(_poly([Vector2(-.62,-1.21),Vector2(.54,-1.21),Vector2(.98,-.66),Vector2(-1.03,-.66)], PPM*s),Color("274c5b"))
  draw_line(Vector2(-.56,-1.10)*PPM*s,Vector2(.42,-1.10)*PPM*s,Color("8fd5df"),2,true)
  draw_rect(Rect2(Vector2(-.45,-.36)*PPM*s,Vector2(.9,.64)*PPM*s),Color("34434b"))
  for side in [-1.0,1.0]:
   draw_line(Vector2(side*1.65,.6)*PPM*s,Vector2(side*2.0,1.5)*PPM*s,color,4 if s==1.0 else 2,true)
   draw_line(Vector2(side*2.0-.56,1.5)*PPM*s,Vector2(side*2.0+.56,1.5)*PPM*s,Color("a2a799"),5 if s==1.0 else 2,true)
   draw_rect(Rect2(Vector2(side*1.25-.2,.45)*PPM*s,Vector2(.4,.45)*PPM*s),Color("17252d"))
   var power := absf(float(actuator.get("throttle",0.0)))
   if not attached and bool(actuator.get("powered",false)):
    power=maxf(power,0.12 if assistance in ["assisted","vector"] else 0.0)
   if power>.02:
    var flicker := 0.94+sin(float(tick)*2.1+side)*.06
    var flame := _poly([Vector2(side*1.25-.15,.91),Vector2(side*1.25+.15,.91),Vector2(side*1.25,(.95+power*1.8)*flicker)], PPM*s)
    draw_colored_polygon(flame,Color(0.25,0.8,1.0,.75))
    draw_line(Vector2(side*1.25,.94)*PPM*s,Vector2(side*1.25,1.0+power*1.1)*PPM*s,Color("d9ffff"),3 if s==1 else 1.2,true)
  draw_circle(Vector2(0,-.1)*PPM*s,4 if s==1 else 2,color)
 if controlled:
  var size: Vector2 = profile.size_m*PPM*.52
  var c := Color(0.5,1.0,.88,.65)
  for sx in [-1.0,1.0]:
   for sy in [-1.0,1.0]:
    var p:=Vector2(size.x*sx,size.y*sy)
    draw_line(p,p-Vector2(10*sx,0),c,1.3,true)
    draw_line(p,p-Vector2(0,10*sy),c,1.3,true)

static func _poly(points: Array, scale_value: float) -> PackedVector2Array:
 var result := PackedVector2Array()
 for point: Vector2 in points:result.append(point*scale_value)
 return result

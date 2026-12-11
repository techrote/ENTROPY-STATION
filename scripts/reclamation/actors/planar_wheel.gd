extends RigidBody2D
## A real circular Rapier2D body; the chassis supplies motor torque. Suspension
## constraints and equal/opposite axle reaction remain in the same body world.
const PPM: float = 64.0
var gravity_m_s2 := Vector2(0,-4.0)
var motor_torque_nm: float = 0.0
var spring_force_n := Vector2.ZERO
var radius_m: float = 0.31
var supported: bool = false
var contact_count: int = 0
var support_normal := Vector2.UP
var support_body: Object
var support_point := Vector2.ZERO
var procedural_skin_enabled: bool = true
var wheel_color := Color("718087")

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
 var g := Vector2(gravity_m_s2.x,-gravity_m_s2.y)*PPM
 state.apply_central_force(g*mass+spring_force_n*PPM)
 state.apply_torque(motor_torque_nm*PPM*PPM)
 contact_count=state.get_contact_count()
 supported=false
 support_body=null
 var up: Vector2 = -g.normalized() if g.length_squared()>0.001 else Vector2.UP
 for i in contact_count:
  # Rapier contact normals already use the world basis (local means this body).
  var normal := state.get_contact_local_normal(i).normalized()
  if normal.dot(up)>0.3:
   supported=true
   support_normal=normal
   support_body=state.get_contact_collider_object(i)
   support_point=state.get_contact_local_position(i)

func _draw() -> void:
 if not procedural_skin_enabled:return
 var r := radius_m*PPM
 draw_circle(Vector2.ZERO,r,Color("202a2d"))
 draw_arc(Vector2.ZERO,r-2,0,TAU,40,wheel_color,3,true)
 draw_circle(Vector2.ZERO,r*0.45,Color("485759"))
 for i in 6:
  var v := Vector2.RIGHT.rotated(TAU*float(i)/6.0)
  draw_line(v*r*0.25,v*r*0.76,Color("9baca5"),2,true)
 draw_circle(Vector2.ZERO,r*0.12,Color("e9cd91"))

extends Node2D
## Single stable-ID registry for every controllable body. Selection transfers
## only the input lease. Physical attachments use native two-point pin joints.
const Actor = preload("res://scripts/reclamation/actors/planar_actor.gd")
const Profiles = preload("res://scripts/reclamation/actors/actor_profiles.gd")
const PPM: float = Profiles.PIXELS_PER_METRE
const SAVE_VERSION: int = 1

signal control_changed(entity_id: String, generation: int)
signal attachment_changed(receipt: Dictionary)

var actors: Dictionary = {}
var selected_id: String = ""
var authority_generation: int = 1
var last_sequence: int = -1
var tick: int = 0
var attachments: Dictionary = {}
var dock_bodies: Dictionary = {}
var _joint_nodes: Dictionary = {}
var _cargo_transactions: Dictionary = {}
var last_error: String = ""

func _physics_process(_dt: float) -> void:
 tick+=1

func spawn_actor(entity_id: String, family: String, pose: Transform2D) -> RigidBody2D:
 if entity_id.is_empty() or actors.has(entity_id) or not pose.origin.is_finite() or not is_finite(pose.get_rotation()):
  last_error="invalid_or_duplicate_actor"
  return null
 var body=Actor.new()
 if not body.configure(entity_id,family):
  body.free()
  last_error="unknown_actor_family"
  return null
 add_child(body)
 body.global_transform=pose
 actors[entity_id]=body
 body.build_assembly(self)
 if selected_id.is_empty():select_actor(entity_id)
 return body

func actor(entity_id: String) -> RigidBody2D:
 return actors.get(entity_id)

func selected_actor() -> RigidBody2D:
 return actors.get(selected_id)

func select_actor(entity_id: String) -> Dictionary:
 if not actors.has(entity_id):return _reject("unknown_actor")
 if selected_id==entity_id:return _receipt("already_selected",{"entity_id":entity_id})
 for body in actors.values():
  body.controlled=false
  body.cancel_control()
 selected_id=entity_id
 authority_generation+=1
 last_sequence=-1
 actors[entity_id].controlled=true
 control_changed.emit(entity_id,authority_generation)
 return _receipt("control_acquired",{"entity_id":entity_id,"moves_body":false})

func submit_control(command: Dictionary) -> Dictionary:
 if str(command.get("entity_id",""))!=selected_id or not actors.has(selected_id):return _reject("control_identity_mismatch")
 if not Profiles.valid_number(command.get("generation"),2147483647.0) or float(command.generation)!=float(int(command.generation)) or int(command.generation)!=authority_generation:return _reject("stale_authority_generation")
 if not Profiles.valid_number(command.get("sequence"),9007199254740991.0) or float(command.sequence)!=float(int(command.sequence)) or int(command.sequence)<=last_sequence:return _reject("stale_or_invalid_sequence")
 var move: Variant = command.get("move",Vector2.ZERO)
 if not move is Vector2 or not move.is_finite() or absf(move.x)>1.001 or absf(move.y)>1.001:return _reject("invalid_move")
 for key in ["strafe","trim"]:
  if command.has(key) and (not Profiles.valid_number(command[key],1.0)):return _reject("invalid_"+key)
 for key in ["primary","brake","recover","charge","hop"]:
  if command.has(key) and not command[key] is bool:return _reject("invalid_"+key)
 if command.has("assistance") and command.assistance not in Profiles.ASSISTANCE:return _reject("invalid_assistance")
 last_sequence=int(command.sequence)
 actors[selected_id].accept_control(command)
 return _receipt("control_accepted",{"entity_id":selected_id,"sequence":last_sequence})

func cancel_controls() -> void:
 for body in actors.values():body.cancel_control()
 authority_generation+=1
 last_sequence=-1

func set_gravity(entity_id: String, gravity_m_s2: Vector2) -> Dictionary:
 return set_environment(entity_id,gravity_m_s2)

func set_environment(entity_id: String, gravity_m_s2: Vector2, temperature_k: float=293.15, radiation_w_kg: float=0.0) -> Dictionary:
 if not actors.has(entity_id):return _reject("unknown_actor")
 if not actors[entity_id].set_environment(gravity_m_s2,temperature_k,radiation_w_kg):return _reject("invalid_environment")
 return _receipt("environment_applied",{"entity_id":entity_id,"gravity_m_s2":[gravity_m_s2.x,gravity_m_s2.y]})

func set_cargo_mass(entity_id: String, cargo_kg: float, transaction_id: String) -> Dictionary:
 if not actors.has(entity_id) or transaction_id.is_empty():return _reject("cargo_identity")
 if _cargo_transactions.has(transaction_id):return _reject("duplicate_cargo_transaction")
 var result: Dictionary = actors[entity_id].set_cargo_mass(cargo_kg)
 if result.accepted:_cargo_transactions[transaction_id]={"entity_id":entity_id,"cargo_kg":cargo_kg}
 result["transaction_id"]=transaction_id
 return result

func attach_actor(child_id: String, parent_id: String, options: Dictionary={}) -> Dictionary:
 if not actors.has(child_id) or not actors.has(parent_id) or child_id==parent_id:return _reject("attachment_actor_identity")
 if _child_attachment(child_id)!="":return _reject("actor_already_attached")
 # Acyclic custody. The same body cannot be both an ancestor and child.
 var walk := parent_id
 for _i in actors.size()+1:
  if walk==child_id:return _reject("attachment_cycle")
  var link := _child_attachment(walk)
  if link.is_empty():break
  walk=str(attachments[link].get("parent_id",""))
 var child=actors[child_id]
 var parent=actors[parent_id]
 if not options.get("parent_anchor_px",Vector2.ZERO) is Vector2 or not options.get("child_anchor_px",Vector2.ZERO) is Vector2:return _reject("invalid_attachment_anchor")
 for key in ["max_distance_m","max_relative_speed_m_s"]:
  if options.has(key) and (not Profiles.valid_number(options[key],3.0) or float(options[key])<=0):return _reject("invalid_attachment_bound")
 var anchor: Vector2 = options.get("parent_anchor_px",Vector2.ZERO)
 var child_anchor: Vector2 = options.get("child_anchor_px",Vector2.ZERO)
 if not anchor.is_finite() or not child_anchor.is_finite():return _reject("invalid_attachment_anchor")
 var a: Vector2 = parent.global_transform*anchor
 var b: Vector2 = child.global_transform*child_anchor
 var reach := clampf(float(options.get("max_distance_m",0.35)),0.02,3.0)
 var speed := clampf(float(options.get("max_relative_speed_m_s",1.25)),0.01,3.0)
 var delta_m := a.distance_to(b)/PPM
 var relative_m_s: float = (child.linear_velocity-parent.linear_velocity).length()/PPM
 if delta_m>reach:return _reject("attachment_out_of_reach",{"distance_m":delta_m,"limit_m":reach})
 if relative_m_s>speed:return _reject("attachment_relative_speed",{"relative_speed_m_s":relative_m_s,"limit_m_s":speed})
 if absf(child.angular_velocity-parent.angular_velocity)>1.2:return _reject("attachment_rotation_too_fast")
 var id := str(options.get("constraint_id","attach:"+child_id+":"+parent_id))
 if attachments.has(id):return _reject("duplicate_constraint")
 var point := (a+b)*0.5
 var spec := {"constraint_id":id,"kind":"actor","child_id":child_id,"parent_id":parent_id,
  "anchor_a_local_m":_pair(Profiles.to_metres(parent.to_local(point))),
  "anchor_b_local_m":_pair(Profiles.to_metres(child.to_local(point))),
  "span_m":0.34,"capture_impulse_n_s":[0.0,0.0],"capture_policy":"retain_current_relative_pose",
  "distance_m":delta_m,"relative_speed_m_s":relative_m_s}
 _install_constraint(spec,parent,child,point)
 return _receipt("actor_physically_attached",spec)

func detach_actor(child_id: String) -> Dictionary:
 var id := _child_attachment(child_id)
 if id.is_empty():return _reject("actor_not_attached")
 return detach_constraint(id)

func detach_constraint(constraint_id: String) -> Dictionary:
 if not attachments.has(constraint_id):return _reject("unknown_constraint")
 var spec: Dictionary = attachments[constraint_id].duplicate(true)
 var child=actors.get(str(spec.child_id))
 var parent: RigidBody2D = actors.get(str(spec.get("parent_id","")))
 for node in _joint_nodes.get(constraint_id,[]):
  remove_child(node)
  node.queue_free()
 _joint_nodes.erase(constraint_id)
 attachments.erase(constraint_id)
 if child!=null:
  child.attached=false
  child.cancel_control()
  if parent!=null:
   child.remove_collision_exception_with(parent)
   parent.remove_collision_exception_with(child)
 if str(spec.kind)=="dock":
  var dock_id := str(spec.parent_id)
  if dock_bodies.has(dock_id):
   var dock=dock_bodies[dock_id]
   remove_child(dock)
   dock.queue_free()
   dock_bodies.erase(dock_id)
 var result:=_receipt("constraint_released",spec)
 attachment_changed.emit(result)
 return result

func dock_actor(entity_id: String, dock_id: String, anchor_px: Vector2, options: Dictionary={}) -> Dictionary:
 if not actors.has(entity_id) or dock_id.is_empty() or not anchor_px.is_finite():return _reject("dock_identity")
 if not _child_attachment(entity_id).is_empty():return _reject("actor_already_attached")
 for key in ["max_distance_m","max_speed_m_s"]:
  if options.has(key) and (not Profiles.valid_number(options[key],4.0) or float(options[key])<=0):return _reject("invalid_dock_bound")
 var body=actors[entity_id]
 var distance: float = body.global_position.distance_to(anchor_px)/PPM
 var reach := clampf(float(options.get("max_distance_m",2.5)),0.1,4.0)
 if distance>reach:return _reject("dock_out_of_reach",{"distance_m":distance})
 var speed: float = body.linear_velocity.length()/PPM
 if speed>float(options.get("max_speed_m_s",0.85)):return _reject("dock_speed_too_high",{"speed_m_s":speed})
 if absf(body.angular_velocity)>.45:return _reject("dock_rotation_too_fast")
 if bool(options.get("require_contact",true)) and not body.grounded:return _reject("dock_requires_actual_support")
 if absf(wrapf(body.rotation,-PI,PI))>0.4:return _reject("dock_attitude_outside_capture")
 var anchor := StaticBody2D.new()
 anchor.name=("dock_"+dock_id).validate_node_name()
 anchor.collision_layer=0
 anchor.collision_mask=0
 add_child(anchor)
 anchor.global_position=anchor_px
 dock_bodies[dock_id]=anchor
 var point: Vector2 = body.global_position
 var spec := {"constraint_id":"dock:"+entity_id+":"+dock_id,"kind":"dock",
  "child_id":entity_id,"parent_id":dock_id,"dock_position_m":_pair(Profiles.to_metres(anchor_px)),
  "anchor_a_local_m":_pair(Profiles.to_metres(anchor.to_local(point))),"anchor_b_local_m":[0.0,0.0],
  "span_m":0.8,"capture_impulse_n_s":[0.0,0.0],"capture_policy":"retain_contact_pose_native_constraints",
  "distance_m":distance,"relative_speed_m_s":speed}
 _install_constraint(spec,anchor,body,point)
 return _receipt("dock_captured",spec)

func _install_constraint(spec: Dictionary, parent: PhysicsBody2D, child: RigidBody2D, point: Vector2) -> void:
 var joint_list: Array[Node] = []
 for side in [-1.0,1.0]:
  var joint := PinJoint2D.new()
  joint.disable_collision=true
  joint.softness=0.0
  add_child(joint)
  joint.global_position=point+Vector2(side*float(spec.span_m)*0.5*PPM,0)
  joint.node_a=joint.get_path_to(parent)
  joint.node_b=joint.get_path_to(child)
  joint_list.append(joint)
 child.add_collision_exception_with(parent)
 parent.add_collision_exception_with(child)
 child.attached=true
 child.cancel_control()
 attachments[str(spec.constraint_id)]=spec.duplicate(true)
 _joint_nodes[str(spec.constraint_id)]=joint_list
 attachment_changed.emit(_receipt("constraint_installed",spec))

func _child_attachment(entity_id: String) -> String:
 for id in attachments:
  if str(attachments[id].child_id)==entity_id:return str(id)
 return ""

func snapshot() -> Dictionary:
 var states: Array = []
 var ids := actors.keys()
 ids.sort()
 for id in ids:states.append(actors[id].snapshot())
 var links: Array = []
 for id in attachments:links.append(attachments[id].duplicate(true))
 return {"schema_version":SAVE_VERSION,"physics_domain":"2d","units":"SI_xy_up",
  "selected_id":selected_id,"authority_generation":authority_generation,"tick":tick,
  "actors":states,"attachments":links,"cargo_transactions":_cargo_transactions.duplicate(true)}

static func validate_snapshot(s: Variant) -> String:
 if not s is Dictionary or s.get("schema_version")!=SAVE_VERSION or s.get("physics_domain")!="2d" or s.get("units")!="SI_xy_up":return "unsupported_or_legacy_nonplanar_save"
 if not s.get("actors") is Array or s.actors.is_empty() or s.actors.size()>32:return "actor_population"
 if not Profiles.valid_number(s.get("authority_generation"),2147483647) or int(s.authority_generation)<1 or not Profiles.valid_number(s.get("tick"),9007199254740991.0):return "authority_generation_or_tick"
 var ids: Dictionary = {}
 for a in s.actors:
  var error: String = Actor.validate_snapshot(a)
  if not error.is_empty():return error
  if ids.has(a.entity_id):return "duplicate_actor_identity"
  ids[a.entity_id]=a
 if not s.get("selected_id") is String or not ids.has(s.selected_id):return "selected_actor_missing"
 if not s.get("attachments") is Array or s.attachments.size()>32:return "attachment_population"
 var constraints: Dictionary = {}
 var children: Dictionary = {}
 for link in s.attachments:
  if not link is Dictionary or not link.get("constraint_id") is String or link.constraint_id.is_empty() or constraints.has(link.constraint_id):return "constraint_identity"
  if link.get("kind") not in ["actor","dock"] or not ids.has(link.get("child_id")) or children.has(link.child_id):return "constraint_child"
  if link.kind=="actor" and (not ids.has(link.get("parent_id")) or link.child_id==link.parent_id):return "constraint_parent"
  if link.kind=="dock" and (not link.get("parent_id") is String or not Profiles.valid_pair(link.get("dock_position_m"))):return "dock_state"
  if not Profiles.valid_pair(link.get("anchor_a_local_m")) or not Profiles.valid_pair(link.get("anchor_b_local_m")) or not Profiles.valid_number(link.get("span_m"),2.0) or link.span_m<=0:return "constraint_anchor"
  constraints[link.constraint_id]=link
  children[link.child_id]=link
 for child in children:
  var seen: Dictionary = {}
  var current: String = str(child)
  while children.has(current):
   if seen.has(current):return "constraint_cycle"
   seen[current]=true
   var link: Dictionary = children[current]
   if link.kind=="dock":break
   current=str(link.parent_id)
 if not s.get("cargo_transactions") is Dictionary:return "cargo_transactions"
 return ""

func restore(s: Dictionary) -> Dictionary:
 var invalid := validate_snapshot(s)
 if not invalid.is_empty():return _reject(invalid)
 # Validate every entity, wheel and attachment before removing any old state.
 for id in attachments.keys():detach_constraint(str(id))
 for body in actors.values():
  for node in body.assembly_nodes:
   if is_instance_valid(node):
    remove_child(node)
    node.queue_free()
  remove_child(body)
  body.queue_free()
 actors.clear()
 selected_id=""
 for a in s.actors:
  var pose := Transform2D(-float(a.motion.angle_rad),Profiles.to_canvas(Vector2(a.motion.position_m[0],a.motion.position_m[1])))
  var body=spawn_actor(str(a.entity_id),str(a.family),pose)
  body.restore_state(a)
 for spec in s.attachments:
  var child=actors[spec.child_id]
  var parent: PhysicsBody2D
  if spec.kind=="actor":parent=actors[spec.parent_id]
  else:
   parent=StaticBody2D.new()
   parent.collision_layer=0
   parent.collision_mask=0
   add_child(parent)
   parent.global_position=Profiles.to_canvas(Vector2(spec.dock_position_m[0],spec.dock_position_m[1]))
   dock_bodies[spec.parent_id]=parent
  var local: Array = spec.anchor_a_local_m
  var point: Vector2 = parent.to_global(Profiles.to_canvas(Vector2(local[0],local[1])))
  _install_constraint(spec,parent,child,point)
 select_actor(str(s.selected_id))
 authority_generation=int(s.authority_generation)+1
 last_sequence=-1
 tick=int(s.tick)
 _cargo_transactions=s.cargo_transactions.duplicate(true)
 return _receipt("fleet_restored",{"actor_count":actors.size(),"attachment_count":attachments.size(),"old_commands_invalidated":true})

func _receipt(reason: String, detail: Dictionary={}) -> Dictionary:
 var result := {"accepted":true,"reason":reason,"generation":authority_generation,"tick":tick}
 result.merge(detail,true)
 return result

func _reject(reason: String, detail: Dictionary={}) -> Dictionary:
 var result := {"accepted":false,"reason":reason,"generation":authority_generation,"tick":tick}
 result.merge(detail,true)
 last_error=reason
 return result

static func _pair(v: Vector2) -> Array:
 return [v.x,v.y]

func _process(_dt: float) -> void:
 queue_redraw()

func _draw() -> void:
 # Visible physical capture strut spans retained relative poses; body skins
 # cover its interior portions. No invisible long-range attachment.
 for link in attachments.values():
  if link.kind!="actor":continue
  var parent=actors.get(link.parent_id)
  var child=actors.get(link.child_id)
  if parent==null or child==null:continue
  var a:=to_local(parent.global_position)
  var b:=to_local(child.global_position)
  draw_line(a,b,Color("202b31"),7.0,true)
  draw_line(a,b,Color("b4a88b"),3.0,true)

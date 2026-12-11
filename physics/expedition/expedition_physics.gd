extends "res://scenes/laboratories/physical/expedition.gd"
## Cumulative physical authority. The original laboratory remains independently runnable.
## Habitat membership is observed from real bodies; no renderer drives these poses.
const ANCHORAGE = preload("res://physics/expedition/anchorage_geometry.gd")
const GENERATOR = preload("res://core/world/orbital_generator.gd")
const BODY_ADAPTER = preload("res://core/physics_domains/body_adapter.gd")
const UNITS = preload("res://core/physics_domains/physical_units.gd")
const CODEC = preload("res://gameplay/spacecraft/spacecraft_state_codec.gd")
const ACCOUNT = preload("res://gameplay/construction/resource_account.gd")
const ENTRY_ORIGIN := Vector3(4,-1.1,-30)
const EXTERIOR_HATCH := Vector3(6,0,-30)
var world: Dictionary = {}
var start_aboard: bool = true
var current_compartment: String = "anchorage:dock"
var compartment_receipts: Array = []
var inventory_mass_kg: float = 0.0
var base_mass_kg: float = 100.0
var physical_receipts: Array = []
var physical_transactions: Dictionary = {}
var physical_sources: Dictionary = {}
var placed_bodies: Dictionary = {}
var placed_records: Dictionary = {}
var station_momentum_ns := Vector3.ZERO
var registered_world: Dictionary = {}
var _initial_inventory_mass: float = 0.0
var _starting_vessel: String = "utility_shuttle"
var _physics_sequence: int = 0
var _previous_location: Dictionary = {}
var _loaded_state: Dictionary = {}
var _sentinel: StaticBody2D
var _doors: Dictionary = {}
var _return_guidance: bool = false
var source_bodies: Dictionary = {}
var source_contents: Dictionary = {}
var source_claims: Dictionary = {}
var station_material_kg: float = 0.0
var placement_joints: Dictionary = {}
var _habitat_impacts: Array=[]

func configure(source_world: Dictionary, options: Dictionary = {}) -> Dictionary:
	if is_inside_tree(): return {"ok":false,"reason":"configure_before_tree"}
	var validation: Dictionary=GENERATOR.validate(source_world,false)
	if not bool(validation.get("ok",false)): return validation
	world=source_world.duplicate(true)
	start_aboard=bool(options.get("start_aboard",true))
	_initial_inventory_mass=float(options.get("inventory_mass_kg",0.0))
	_starting_vessel=str(options.get("vessel_id","utility_shuttle"))
	if not VESSELS.has(_starting_vessel): return {"ok":false,"reason":"unknown_vessel_profile"}
	return {"ok":is_finite(_initial_inventory_mass) and _initial_inventory_mass>=0.0}

func _ready() -> void:
	PLAYER="player:explorer"
	external_control=true
	INPUT.install()
	if world.is_empty(): world=GENERATOR.generate(31003)
	interior=Node2D.new()
	interior.name="AnchoragePhysicalPlanar"
	add_child(interior)
	exterior=Node3D.new()
	exterior.name="AnchoragePhysicalExterior"
	add_child(exterior)
	interior_layout=ANCHORAGE.build(interior,world)
	_doors=interior_layout.hatches
	exterior_layout=GEOMETRY.build_exterior(exterior)
	exterior_layout.home_anchor.set_meta("entity_id","dock:departure")
	exterior_layout.target_anchor.set_meta("entity_id","dock:anchorage")
	exterior_layout.cargo.set_meta("entity_id","cargo:survey_core")
	add_child(coordinator)
	add_child(mechanics)
	coordinator.register_frame(INTERIOR,Transform3D(Basis.IDENTITY,ENTRY_ORIGIN))
	coordinator.register_frame(EXTERIOR,Transform3D.IDENTITY)
	coordinator.register_capture_anchor(CAPTURE,INTERIOR,Vector3(2,1.1,0),1.8,500.0,200.0,1000.0)
	coordinator.register_domain("2d",interior,Callable(self,"_actor_factory_2d"))
	coordinator.register_domain("3d",exterior,Callable(self,"_actor_factory_3d"))
	_spawn_vessel(_starting_vessel)
	actor=ACTOR3.new()
	actor.configure(PLAYER,ship.hull_point_to_world(ship.model.definition.boarding_point_m))
	actor.sector_id=EXTERIOR
	actor.set_gravity(Vector3.ZERO)
	exterior.add_child(actor)
	base_mass_kg=actor.mass
	inventory_mass_kg=_initial_inventory_mass
	if inventory_mass_kg>0:
		actor.inertia*=float(base_mass_kg+inventory_mass_kg)/float(actor.mass)
		actor.mass=base_mass_kg+inventory_mass_kg
	actor.session.inventory_ids=["inventory:player:explorer"]
	var admitted: Dictionary=coordinator.register_entity(actor.snapshot(),actor)
	if not bool(admitted.get("accepted",false)): initialization_error=str(admitted.get("reason","actor_registration_failed"))
	var vault: Dictionary=interior_layout.rooms_by_id[world.roles.machine_vault]
	_sentinel=ANCHORAGE.wall(interior,"anchorage:security",ANCHORAGE.vec(vault.origin_m)+Vector3(float(vault.extent_m[0])*0.5,2.6,0),Vector2(0.5,0.5))
	_build_resource_bodies()
	initialized=initialization_error.is_empty() and BACKEND.is_rapier_pair()
	if not initialized:
		initialization_error="actual_rapier_pair_unavailable" if initialization_error.is_empty() else initialization_error
		set_physics_process(false)
	registered_world=layout_snapshot()
	_update_visibility()
	_publish_presentation(Engine.get_physics_frames())
	call_deferred("_start_departure")

func _start_departure() -> void:
	if not initialized: return
	_secure_home_berth()
	if start_aboard: board_ship()
	_message="Release the departure berth with C. Pilot towards the ancient station; N provides bounded approach assistance."

func _actor_factory_2d(record: Dictionary) -> Node:
	var body: Node=super._actor_factory_2d(record)
	if body is RigidBody2D and str(record.kind)=="astronaut":
		for child in interior.get_children():
			if child is StaticBody2D and bool(child.get_meta("es_climb",false)):
				# Handhold rails are climb sensors rather than full-width obstacles.
				# Rays retain the physical support; collision exception permits passing.
				body.add_collision_exception_with(child)
	return body

func _unhandled_input(_event: InputEvent) -> void:
	pass # Application owns a single camera-independent input bridge.

func _process(delta: float) -> void:
	frame_samples_ms.append(delta*1000.0)
	if frame_samples_ms.size()>3600: frame_samples_ms.pop_front()
	if performance_capture.observe_frame(): _finish_performance_capture("duration_or_capacity")

func _update_visibility() -> void:
	# Presentation consumes snapshots in its own scene; diagnostic donor meshes
	# remain hidden without disabling a solver, network or collision body.
	if is_instance_valid(interior): interior.visible=false
	if is_instance_valid(exterior): exterior.visible=false
	_display_domain="2d" if actor is RigidBody2D else "3d"

func _physics_process(delta: float) -> void:
	if not initialized: return
	super._physics_process(delta)
	if not is_instance_valid(actor): return
	var location: Dictionary=location_snapshot()
	if actor is RigidBody2D:
		var room: Dictionary=interior_layout.rooms_by_id.get(location.sector_id,{})
		var gravity:=Vector3(0,-9.81,0)
		if str(room.get("alias","")) in ["archive","machine_vault","service_bypass"]: gravity=Vector3.ZERO
		# Real vertical service shafts use suit propulsion; switch the field when
		# within their registered gap, not when a menu transition is requested.
		var p: Vector3=actor_position_m()
		for shaft: Dictionary in interior_layout.shafts:
			if absf(p.x-float(shaft.x_m))<1.4 and p.y>1.8: gravity=Vector3.ZERO
		actor.set_gravity(gravity)
	if not _previous_location.is_empty() and str(location.sector_id)!=str(_previous_location.sector_id) and bool(location.is_interior):
		var receipt: Dictionary={"accepted":true,"event_type":"physical_compartment_crossing","tick":location.tick,
			"entity_id":PLAYER,"generation":actor.generation,"from_sector_id":_previous_location.sector_id,"to_sector_id":location.sector_id,
			"position_m":location.position_m.duplicate(),"world_position_m":location.world_position_m.duplicate(),"physical_observation":true}
		compartment_receipts.append(receipt)
		if compartment_receipts.size()>256: compartment_receipts.pop_front()
	_previous_location=location
	current_compartment=str(location.sector_id)

func _room_at(position_m: Vector3) -> String:
	# Main/branch volumes are exact habitat extents. During a connecting shaft,
	# membership remains its source until the physically crossed branch deck.
	for room: Dictionary in world.sectors:
		var origin: Vector3=ANCHORAGE.vec(room.origin_m)
		if position_m.x>=origin.x and position_m.x<=origin.x+float(room.extent_m[0]) and position_m.y>=origin.y-0.3 and position_m.y<=origin.y+float(room.extent_m[1])+0.1:
			return str(room.id)
	for shaft: Dictionary in interior_layout.shafts:
		if absf(position_m.x-float(shaft.x_m))<=1.5 and position_m.y>=float(shaft.bottom_m)-0.3 and position_m.y<=float(shaft.top_m)+0.3:
			return str(shaft.branch_sector_id) if (position_m.y>=float(shaft.branch_floor_m)-0.3 if float(shaft.branch_floor_m)>0 else position_m.y<0.0) else str(shaft.main_sector_id)
	return current_compartment

func location_snapshot() -> Dictionary:
	if not is_instance_valid(actor): return {}
	var p: Vector3=actor_position_m()
	var indoors: bool=actor is RigidBody2D
	var room_id: String=_room_at(p) if indoors else current_compartment
	var room: Dictionary=interior_layout.rooms_by_id.get(room_id,{})
	var origin: Vector3=ANCHORAGE.vec(room.get("origin_m",[0,0,0]))
	var local: Vector3=p-origin if indoors else p
	return {"schema_version":1,"entity_id":PLAYER,"generation":actor.generation,"tick":Engine.get_physics_frames(),
		"sector_id":room_id,"physical_sector_id":actor.sector_id,"physics_domain":"2d" if indoors else "3d",
		"position_m":[local.x,local.y,local.z],"world_position_m":[p.x,p.y,p.z],"sector_origin_m":[origin.x,origin.y,origin.z],
		"is_interior":indoors,"aboard":not str(actor.session.vehicle_id).is_empty(),"vehicle_id":actor.session.vehicle_id,
		"mass_kg":actor.mass,"base_mass_kg":base_mass_kg,"inventory_mass_kg":inventory_mass_kg,
		"mode":actor.session.mode,"grounded":actor.grounded,"magnetic":actor.magnetic,
		"tether_active":actor.session.tether.active,"grip_active":bool(actor.grip_state().get("active",false)),
		"room_index":_room_index(room_id),"authoritative":true}

func _room_index(id: String) -> int:
	for i in range(world.sectors.size()):
		if world.sectors[i].id==id: return i
	return 0

func layout_snapshot() -> Dictionary:
	var hatches: Array=[]
	for id: String in _doors:
		var door: Dictionary=_doors[id]
		hatches.append({"id":id,"centre_m":door.centre_m.duplicate(),"size_m":door.size_m.duplicate(),"open":door.open,"a":door.a,"b":door.b})
	return {"schema_version":1,"coordinate_space":"physical_sector_metres_xyz","planar_pixels_per_metre":64.0,
		"regions":interior_layout.get("regions",[]).duplicate(true),"shafts":interior_layout.get("shafts",[]).duplicate(true),
		"colliders":interior_layout.get("colliders",[]).duplicate(true),"hatches":hatches,
		"interior_frame_origin_m":[ENTRY_ORIGIN.x,ENTRY_ORIGIN.y,ENTRY_ORIGIN.z],"airlock_interior_m":[2,1.1,0],
		"airlock_exterior_m":[6,0,-30],"departure_berth_m":[0,0,0],"station_berth_m":[0,0,-27],
		"apertures":[_breach_aperture()],"art_floor_y_m":-5.5,"physical_floor_y_m":0.0,"art_horizontal_mapping":"sector-centred; continuous metres; camera follows long sectors",
		"handhold_rails":"physical ray supports with actor collision exception; not solid cross-corridor walls"}

func sync_hatches(environment: Dictionary) -> Dictionary:
	var results: Array=[]
	var connections: Variant=environment.get("connections",{})
	if connections is Array:
		var mapped: Dictionary={}
		for row: Dictionary in connections: mapped[str(row.id)]=row
		connections=mapped
	# Preflight the complete change before any collider changes state.
	for id: String in _doors:
		if not connections.has(id): continue
		var door: Dictionary=_doors[id]
		var closing: bool=bool(door.open) and float(connections[id].get("open_fraction",0))<0.5
		if closing and actor is RigidBody2D:
			var p: Vector3=actor_position_m()-ANCHORAGE.vec(door.centre_m)
			if absf(p.x)<float(door.size_m[0])*0.5+0.5 and absf(p.y)<float(door.size_m[1])*0.5+1.0:
				return {"ok":false,"reason":"occupied_aperture","connection_id":id,"receipts":[]}
	for id: String in _doors:
		if not connections.has(id): continue
		var wants_open: bool=float(connections[id].get("open_fraction",0.0))>=0.5
		var door: Dictionary=_doors[id]
		if bool(door.open)==wants_open: continue
		if not wants_open and actor is RigidBody2D:
			var p: Vector3=actor_position_m()-ANCHORAGE.vec(door.centre_m)
			if absf(p.x)<float(door.size_m[0])*0.5+0.5 and absf(p.y)<float(door.size_m[1])*0.5+1.0:
				results.append({"accepted":false,"connection_id":id,"reason":"occupied_aperture"})
				continue
		door.shape.disabled=wants_open
		door.open=wants_open
		results.append({"accepted":true,"connection_id":id,"open":wants_open,"tick":Engine.get_physics_frames()})
	return {"ok":true,"receipts":results}

func nearby_hatch() -> Dictionary:
	if not actor is RigidBody2D: return {}
	var selected: Dictionary={}
	var nearest: float=3.0
	for id: String in _doors:
		var door: Dictionary=_doors[id]
		var distance: float=actor_position_m().distance_to(ANCHORAGE.vec(door.centre_m))
		if distance<nearest:
			nearest=distance
			selected={"connection_id":id,"distance_m":distance,"open":door.open,"a":door.a,"b":door.b}
	return selected

func interact() -> Dictionary:
	if not initialized: return {"accepted":false,"reason":"not_initialized"}
	if actor is RigidBody2D:
		if actor_position_m().distance_to(Vector3(2,1.1,0))<1.6:
			return request_domain("3d",false)
		var hatch: Dictionary=nearby_hatch()
		return {"accepted":false,"reason":"habitat_authorization_required","hatch":hatch}
	if not str(actor.session.vehicle_id).is_empty(): return exit_ship()
	if actor.global_position.distance_to(EXTERIOR_HATCH)<1.8: return request_domain("2d",true)
	return board_ship()

func request_domain(destination: String, capture: bool = false) -> Dictionary:
	if not str(actor.session.vehicle_id).is_empty(): return {"accepted":false,"reason":"leave_vehicle_first"}
	if destination=="2d" and actor_position_m().distance_to(EXTERIOR_HATCH)>1.8: return {"accepted":false,"reason":"outside_registered_airlock"}
	if destination=="3d" and actor_position_m().distance_to(Vector3(2,1.1,0))>1.6: return {"accepted":false,"reason":"outside_registered_airlock"}
	return super.request_domain(destination,capture)

func set_guidance(enabled: bool, home: bool = false) -> void:
	navigation_assist=enabled
	_return_guidance=home
	if enabled: pilot_assist=true

func _approach_command(command: Dictionary) -> void:
	var old_recover: bool=bool(ledger.recover)
	ledger.recover=_return_guidance
	super._approach_command(command)
	ledger.recover=old_recover

func toggle_tether() -> Dictionary:
	if actor is RigidBody2D and not actor.session.tether.active:
		var best: Node=interior_layout.tether_anchor
		var minimum: float=INF
		for anchor: Node in interior_layout.tether_anchors:
			var p:=Vector3(anchor.position.x/64.0,-anchor.position.y/64.0,0)
			var distance: float=actor_position_m().distance_to(p)
			if distance<minimum: minimum=distance; best=anchor
		interior_layout.tether_anchor=best
	return super.toggle_tether()

func message() -> String:
	return _message

func toggle_grab() -> Dictionary:
	if not actor is RigidBody2D or bool(actor.grip_state().get("active",false)):
		return super.toggle_grab()
	# The laboratory has one demonstration crate. The expedition also has real
	# finite-content caches; ordinary equipment input must reach their bodies.
	var nearest: RigidBody2D=interior_layout.cargo
	var distance: float=actor_position_m().distance_to(Vector3(nearest.position.x/64.0,-nearest.position.y/64.0,0))
	for candidate: RigidBody2D in source_bodies.values():
		if candidate.freeze: continue
		var measured: float=actor_position_m().distance_to(Vector3(candidate.position.x/64.0,-candidate.position.y/64.0,0))
		if measured<distance: distance=measured; nearest=candidate
	var accepted: bool=actor.grab_body(nearest)
	_has_grab=accepted
	var result: Dictionary={"accepted":accepted,"reason":"object_grabbed" if accepted else "object_out_of_reach",
		"entity_id":str(nearest.get_meta("entity_id",nearest.name))}
	_event("grab",result)
	_message="Physical cargo gripped. G releases it; recover its supplies through field work." if accepted else "Move within arm's reach of a loose container."
	return result

func presentation_state(fraction: float) -> Dictionary:
	var state: Dictionary=super.presentation_state(fraction)
	state["location"]=location_snapshot()
	state["ship"]=spacecraft_runtime_snapshot()
	state["actor_record"]=live_actor_record()
	state["tether"]=actor.tether_render_state()
	state["grip"]=actor.grip_state()
	var cargo: Array=[_plain_body_record(exterior_layout.cargo,"cargo:survey_core","3d"),_plain_body_record(interior_layout.cargo,"cargo:workshop_crate","2d")]
	for id: String in source_bodies:
		var record: Dictionary=_plain_body_record(source_bodies[id],id,"2d")
		record.state["contents_claimed"]=source_claims.has(id)
		cargo.append(record)
	state["cargo"]=cargo
	state["control_mode"]="ship" if not str(actor.session.vehicle_id).is_empty() else ("interior" if actor is RigidBody2D else "eva")
	state["tick"]=Engine.get_physics_frames()
	state["sequence"]=Engine.get_physics_frames()
	state["input_sequence"]=input_bridge.sequence
	state["room_index"]=state.location.room_index
	state["sector_id"]=state.location.sector_id
	state["sector_origin_m"]=state.location.sector_origin_m
	state["hatches"]=layout_snapshot().hatches
	var completed_placements: Dictionary={}
	for id: String in placed_bodies: completed_placements[id]=coordinator.snapshot(id)
	state["placements"]=completed_placements
	state["layout"]=registered_world
	return state

func spacecraft_runtime_snapshot() -> Dictionary:
	var state: Dictionary=ship.snapshot()
	# The selected donor retains its previous allocator result for diagnostics.
	# Its body callback applies no forces while docked/frozen. Publish that actual
	# guard result as live actuation, keeping the previous allocation explicit.
	var applies: bool=ship.authoritative and not ship.freeze and not ship.docked
	state["actuation_enabled"]=applies
	if not applies:
		state["previous_control_allocation"]=state.get("thrusters",{}).duplicate(true)
		state["thrusters"]={"actuations":[],"force_n":Vector3.ZERO,"torque_nm":Vector3.ZERO,"guard":"docked_frozen_or_inactive"}
	return state

func live_actor_record() -> Dictionary:
	var record: Dictionary=coordinator.snapshot(PLAYER)
	var live: Dictionary=actor.snapshot()
	if record.is_empty() or live.is_empty(): return record
	# Coordinator capture refreshes durable adapter data and native observations;
	# locomotion labels are live actor observations rather than persisted intent.
	for key: String in ["mode","grounded","magnetic","climbing","tether","grip"]:
		if live.state.has(key): record.state[key]=live.state[key].duplicate(true) if live.state[key] is Dictionary or live.state[key] is Array else live.state[key]
	return record

func snapshot_state() -> Dictionary:
	var state: Dictionary=super.snapshot_state()
	state["actor"]=live_actor_record()
	state["vehicle_telemetry"]=spacecraft_runtime_snapshot()
	return state

func begin_performance_capture(duration_s: float = 60.0) -> Dictionary:
	return performance_capture.begin(_performance_context(),duration_s)

func _performance_context() -> Dictionary:
	var context: Dictionary = super._performance_context()
	context["mission"] = "ES-EXPEDITION-CONVERGENCE-004"
	context["application"] = "res://scenes/expedition/anchorage.tscn"
	context["control_source"] = str(get_meta("es_control_source", "external_commands"))
	if is_instance_valid(actor): context["gravity_m_s2"] = _arr(actor.gravity_m_s2)
	context["compartment"] = str(location_snapshot().get("sector_id", ""))
	return context

func _finish_performance_capture(reason: String) -> void:
	last_performance_capture=performance_capture.finish(_performance_context(),reason)
	if bool(last_performance_capture.get("accepted",false)) and not bool(last_performance_capture.get("headless",true)):
		var source: String=str(last_performance_capture.get("initial_context",{}).get("control_source","external_commands"))
		last_performance_capture["evidence_class"]="interactive_rendered_wall_clock_capture" if source=="human_input" else "scripted_rendered_wall_clock_capture"
	call_deferred("_save_performance_capture")

static func _arr(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func _build_resource_bodies() -> void:
	for source: Dictionary in world.resources:
		var room: Dictionary=interior_layout.rooms_by_id[source.sector_id]
		var position_m: Vector3=ANCHORAGE.vec(room.origin_m)+Vector3(float(room.extent_m[0])*0.5,0.5,0)
		for point: Dictionary in world.get("expedition_interactions",[]):
			if point.id==source.id:
				position_m=ANCHORAGE.vec(point.world_position_m)
				position_m.y=ANCHORAGE.vec(room.origin_m).y+0.5
		var body:=RigidBody2D.new()
		body.name=str(source.id).replace(":","_")
		body.position=ANCHORAGE.canvas(position_m)
		body.mass=1.0+_items_mass(source.items)
		body.gravity_scale=0.0
		body.constant_force=Vector2(0,body.mass*9.81*64.0)
		body.collision_layer=4
		body.collision_mask=1
		body.linear_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
		body.angular_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
		body.linear_damp=0.0
		body.angular_damp=0.0
		body.set_meta("entity_id",source.id)
		var shape:=CollisionShape2D.new()
		var box:=RectangleShape2D.new()
		box.size=Vector2(0.7,0.7)*64.0
		shape.shape=box
		body.add_child(shape)
		interior.add_child(body)
		source_bodies[str(source.id)]=body
		source_contents[str(source.id)]=source.items.duplicate(true)

static func _items_mass(items: Dictionary) -> float:
	var mass: float=0.0
	for id: String in items:
		if ACCOUNT.CATALOG.has(id): mass+=float(items[id])*float(ACCOUNT.CATALOG[id].mass_kg)
	return mass

func _producer_key(request: Dictionary) -> String:
	return str(request.get("graph_id","gameplay"))+"|"+str(request.get("event_type",""))+"|"+str(request.get("entity_id",""))+"|"+str(request.get("generation",-1))

func _preflight_request(request: Dictionary, context: Dictionary, staged_sources: Dictionary) -> String:
	if not UNITS.json_safe(request) or not request.get("payload") is Dictionary: return "invalid_request_payload"
	for key in ["tick","sequence","generation"]:
		if not _number(request.get(key)) or float(request[key])!=floorf(float(request[key])) or int(request[key])<0: return "invalid_envelope_"+key
	if int(request.tick)>Engine.get_physics_frames() or Engine.get_physics_frames()-int(request.tick)>120: return "expired_request"
	var key: String=_producer_key(request)
	if int(request.sequence)<=int(staged_sources.get(key,-1)): return "duplicate_or_stale_request_sequence"
	staged_sources[key]=int(request.sequence)
	var payload: Dictionary=request.payload
	if payload.has("expected_physics_generation") and int(payload.expected_physics_generation)!=actor.generation: return "stale_physical_generation"
	match str(request.get("event_type","")):
		"inventory_mass_update_request":
			if request.get("entity_id")!=PLAYER: return "inventory_identity_mismatch"
			if not _number(payload.get("inventory_mass_kg")) or float(payload.inventory_mass_kg)<0 or float(payload.inventory_mass_kg)>500: return "invalid_inventory_mass"
			if not _number(payload.get("previous_inventory_mass_kg")) or absf(float(payload.previous_inventory_mass_kg)-inventory_mass_kg)>0.000001: return "inventory_mass_precondition"
			if not str(actor.session.vehicle_id).is_empty() and absf(float(payload.inventory_mass_kg)-inventory_mass_kg)>0.000001: return "disembark_for_mass_exchange"
			var source: String=str(payload.get("source_entity_id",""))
			if str(payload.get("action_id",""))=="salvage":
				if not source_bodies.has(source) or source_claims.has(source): return "source_contents_already_claimed_or_unknown"
				if not actor is RigidBody2D: return "physical_source_not_in_domain"
				var source_position:=Vector3(source_bodies[source].position.x/64.0,-source_bodies[source].position.y/64.0,0)
				if actor_position_m().distance_to(source_position)>3.0: return "physical_source_out_of_reach"
				var delta: float=float(payload.inventory_mass_kg)-inventory_mass_kg
				if absf(delta-_items_mass(source_contents[source]))>0.00001: return "source_contents_mass_mismatch"
		"construction_attachment_request":
			var id: String=str(request.get("entity_id",""))
			if id.is_empty() or placed_records.has(id) or coordinator.active_authorities(id)>0: return "construction_identity_exists"
			if not actor is RigidBody2D or not str(actor.session.vehicle_id).is_empty(): return "construction_requires_planar_access"
			if not _number(payload.get("mass_kg")) or float(payload.mass_kg)<=0 or float(payload.mass_kg)>1000: return "invalid_construction_mass"
			if not payload.get("pose_m") is Dictionary or not UNITS.numeric_array(payload.pose_m.get("position_xyz"),3): return "invalid_construction_pose"
			if not interior_layout.rooms_by_id.has(payload.get("sector_id","")): return "unknown_construction_sector"
			var p: Vector3=ANCHORAGE.vec(interior_layout.rooms_by_id[payload.sector_id].origin_m)+ANCHORAGE.vec(payload.pose_m.position_xyz)
			if p.distance_to(actor_position_m())>3.5: return "construction_mount_out_of_reach"
			if _placement_overlaps(p): return "construction_volume_occupied"
		"construction_mass_update_request":
			if not placed_bodies.has(str(request.get("entity_id",""))): return "construction_owner_missing"
			if not _number(payload.get("mass_kg")) or float(payload.mass_kg)<=0 or float(payload.mass_kg)>1000: return "invalid_construction_mass"
		_:
			return "unsupported_transaction_request"
	return ""

func _placement_overlaps(position_m: Vector3) -> bool:
	var query:=PhysicsShapeQueryParameters2D.new()
	var box:=RectangleShape2D.new()
	box.size=Vector2(0.55,0.55)*64.0
	query.shape=box
	query.transform=Transform2D(0,ANCHORAGE.canvas(position_m))
	query.collision_mask=7
	return not interior.get_world_2d().direct_space_state.intersect_shape(query,8).is_empty()

func apply_habitat_transaction(requests: Array, context: Dictionary) -> Dictionary:
	requests=_json_keys(requests)
	var id: String=str(context.get("transaction_id",""))
	var rejected: Dictionary={"ok":false,"transaction_id":id,"receipts":[]}
	if not initialized or id.is_empty() or physical_transactions.has(id): rejected.reason="unavailable_or_duplicate_transaction"; return rejected
	if int(context.get("expected_actor_generation",-1))!=actor.generation: rejected.reason="stale_physical_generation"; return rejected
	if int(context.get("tick",-1))!=Engine.get_physics_frames(): rejected.reason="not_current_fixed_tick"; return rejected
	if str(context.get("action_id",""))=="environment_step":
		var environmental_receipts: Array=[]
		for request: Dictionary in requests:
			var applied: Dictionary=apply_environment_request(request,context)
			environmental_receipts.append(applied)
			if applied.get("impact") is Dictionary: _habitat_impacts.append(applied.impact)
		var all_completed: bool=true
		for row: Dictionary in environmental_receipts: all_completed=all_completed and bool(row.accepted)
		physical_transactions[id]={"tick":Engine.get_physics_frames(),"requests":requests.size(),"environment":true}
		_trim_environment_transactions()
		return {"ok":all_completed,"transaction_id":id,"receipts":environmental_receipts,"completed":all_completed,"reason":"independently_completed_environment_effects"}
	var staged_sources: Dictionary=physical_sources.duplicate(true)
	var mass_requests: int=0
	var staged_ids: Dictionary={}
	for request: Variant in requests:
		if not request is Dictionary: rejected.reason="invalid_request"; return rejected
		var reason: String=_preflight_request(request,context,staged_sources)
		if not reason.is_empty(): rejected.reason=reason; return rejected
		if str(request.event_type)=="inventory_mass_update_request": mass_requests+=1
		if str(request.event_type)=="construction_attachment_request":
			if staged_ids.has(str(request.entity_id)): rejected.reason="duplicate_staged_construction"; return rejected
			staged_ids[str(request.entity_id)]=true
	if mass_requests>1: rejected.reason="multiple_inventory_updates_in_atomic_batch"; return rejected
	# Everything that can reject is checked before either authority publishes.
	# Construction is staged with collisions/processing disabled before activation.
	var staged: Dictionary={}
	for request: Dictionary in requests:
		if request.event_type=="construction_attachment_request":
			var built: Dictionary=_stage_placement(request.payload)
			if not bool(built.get("ok",false)):
				for entry: Dictionary in staged.values(): entry.body.free()
				rejected.reason=str(built.get("reason","placement_stage_failed")); return rejected
			staged[str(request.entity_id)]=built
	var receipts: Array=[]
	var construction_mass: float=0.0
	var activations: Dictionary={}
	for entity_id: String in staged:
		var activated: Dictionary=_activate_placement(staged[entity_id])
		if not bool(activated.get("accepted",false)):
			# No inventory/source mutation has occurred yet. Remove only identities
			# created by this transaction and restore their initially absent tombstones.
			for rollback_id: String in activations:
				coordinator.retire_entity(rollback_id,int(placed_records[rollback_id].generation))
				coordinator._retired_generations.erase(rollback_id)
				placement_joints[rollback_id].joint.free()
				placement_joints[rollback_id].anchor.free()
				placement_joints.erase(rollback_id)
				placed_bodies.erase(rollback_id)
				placed_records.erase(rollback_id)
			for staged_id: String in staged:
				if not activations.has(staged_id) and is_instance_valid(staged[staged_id].body): staged[staged_id].body.free()
			rejected.reason="physical_placement_commit_rolled_back"
			rejected.detail=activated
			return rejected
		activations[entity_id]=activated
	for request: Dictionary in requests:
		if request.event_type=="construction_attachment_request": construction_mass+=float(request.payload.mass_kg)
	for request: Dictionary in requests:
		var payload: Dictionary=request.payload
		var receipt: Dictionary={"accepted":true,"event_type":request.event_type,"sequence":request.sequence,
			"entity_id":request.get("entity_id",""),"generation":request.generation,"physics_generation":actor.generation,
			"tick":Engine.get_physics_frames(),"transaction_id":id,"completed":true}
		match str(request.event_type):
			"inventory_mass_update_request":
				var next_mass: float=float(payload.inventory_mass_kg)
				var delta: float=next_mass-inventory_mass_kg
				var old_mass: float=actor.mass
				var source: String=str(payload.get("source_entity_id",""))
				var source_velocity:=Vector3.ZERO
				if str(payload.get("action_id",""))=="salvage":
					var source_body: RigidBody2D=source_bodies[source]
					source_velocity=Vector3(source_body.linear_velocity.x/64.0,-source_body.linear_velocity.y/64.0,0)
					source_body.mass=1.0
					source_body.constant_force=Vector2(0,9.81*64.0)
					source_claims[source]={"transaction_id":id,"mass_kg":delta,"items":source_contents[source].duplicate(true)}
					source_contents[source]={}
					receipt["source_entity_id"]=source
					receipt["source_contents_retired"]=true
				var velocity: Vector3=Vector3(actor.linear_velocity.x/64.0,-actor.linear_velocity.y/64.0,0) if actor is RigidBody2D else actor.linear_velocity
				var momentum: Vector3=velocity*old_mass
				var next_body_mass: float=base_mass_kg+next_mass
				var new_velocity: Vector3=(momentum+source_velocity*delta)/next_body_mass if delta>0 else velocity
				var ratio: float=next_body_mass/old_mass
				actor.inertia*=ratio
				actor.mass=next_body_mass
				# The coordinator retains the unrepresented volumetric axes while a
				# planar body owns Izz. Scale that carried mass model by the same ratio.
				if actor is RigidBody2D and coordinator._entities.has(PLAYER):
					var physical: Dictionary=coordinator._entities[PLAYER].record.state.get("physical_inertia",{})
					if physical.get("diagonal_kg_m2") is Array:
						physical.diagonal_kg_m2[0]=float(physical.diagonal_kg_m2[0])*ratio
						physical.diagonal_kg_m2[1]=float(physical.diagonal_kg_m2[1])*ratio
				if actor is RigidBody2D:
					actor.linear_velocity=ANCHORAGE.canvas(new_velocity)
					if delta>0: actor.angular_velocity/=ratio
				else:
					actor.linear_velocity=new_velocity
					if delta>0: actor.angular_velocity/=ratio
				if delta<0: station_material_kg+=maxf(0,-delta-construction_mass)
				inventory_mass_kg=next_mass
				receipt["mass_before_kg"]=old_mass
				receipt["mass_after_kg"]=next_body_mass
				receipt["incoming_momentum_ns"]=_arr(source_velocity*maxf(delta,0))
				receipt["mass_exchange_model"]="coincident_carried_payload; source velocity retained, removed payload leaves at carrier velocity"
			"construction_attachment_request":
				receipt.merge(activations[str(request.entity_id)],true)
			"construction_mass_update_request":
				var body: RigidBody2D=placed_bodies[str(request.entity_id)]
				var ratio: float=float(payload.mass_kg)/body.mass
				body.inertia*=ratio
				body.mass=float(payload.mass_kg)
				placed_records[str(request.entity_id)].mass_kg=body.mass
				receipt["mass_after_kg"]=body.mass
		receipts.append(receipt)
	physical_sources=staged_sources
	physical_transactions[id]={"tick":Engine.get_physics_frames(),"requests":requests.size(),"actor_generation":actor.generation}
	for receipt: Dictionary in receipts: physical_receipts.append(receipt)
	if physical_receipts.size()>512: physical_receipts=physical_receipts.slice(-512)
	return {"ok":true,"transaction_id":id,"receipts":receipts,"completed":true}

func _trim_environment_transactions() -> void:
	var environmental: Array=[]
	for id: String in physical_transactions:
		if bool(physical_transactions[id].get("environment",false)): environmental.append(id)
	for i in range(maxi(0,environmental.size()-128)): physical_transactions.erase(environmental[i])

func _stage_placement(entity: Dictionary) -> Dictionary:
	var record: Dictionary={}
	for key: String in ["schema_version","entity_id","sector_id","kind","physics_domain","generation","pose_m","linear_velocity_m_s","angular_velocity_rad_s","mass_kg","state"]:
		if not entity.has(key): return {"ok":false,"reason":"construction_record_missing_"+key}
		record[key]=entity[key].duplicate(true) if entity[key] is Dictionary or entity[key] is Array else entity[key]
	var p: Vector3=ANCHORAGE.vec(interior_layout.rooms_by_id[entity.sector_id].origin_m)+ANCHORAGE.vec(entity.pose_m.position_xyz)
	record["physics_domain"]="2d"
	record["sector_id"]=INTERIOR
	record.pose_m.position_xyz=_arr(p)
	record.state["habitat_sector_id"]=entity.sector_id
	record.state["physical_attachment"]="fixed_station_mount"
	var body:=RigidBody2D.new()
	body.name=str(entity.entity_id).replace(":","_")
	body.mass=float(entity.mass_kg)
	body.inertia=body.mass*0.6*0.6/6.0*64.0*64.0
	body.gravity_scale=0.0
	body.freeze=true
	body.collision_layer=4
	body.collision_mask=3
	body.process_mode=Node.PROCESS_MODE_INHERIT
	body.position=ANCHORAGE.canvas(p)
	body.linear_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
	body.angular_damp_mode=RigidBody2D.DAMP_MODE_REPLACE
	body.linear_damp=0.0
	body.angular_damp=0.0
	var shape:=CollisionShape2D.new()
	var box:=RectangleShape2D.new()
	box.size=Vector2(0.55,0.55)*64.0
	shape.shape=box
	body.add_child(shape)
	var adapter=BODY_ADAPTER.new(body,"2d")
	if not adapter.stage_in_host(interior) or not adapter.apply_record(record):
		var record_error: String=UNITS.record_error(record)
		body.free()
		return {"ok":false,"reason":"placement_body_stage_refused:"+record_error}
	return {"ok":true,"body":body,"record":record,"adapter":adapter}

func _activate_placement(staged: Dictionary) -> Dictionary:
	var body: RigidBody2D=staged.body
	var record: Dictionary=staged.record
	body.collision_layer=4
	body.collision_mask=3
	var admission: Dictionary=coordinator.register_entity(record,body)
	if not bool(admission.get("accepted",false)): return admission
	var anchor:=ANCHORAGE.wall(interior,str(record.entity_id)+":mount",ANCHORAGE.vec(record.pose_m.position_xyz),Vector2(0.05,0.05))
	anchor.collision_layer=0
	anchor.collision_mask=0
	var joint:=PinJoint2D.new()
	interior.add_child(joint)
	joint.position=body.position
	joint.angular_limit_enabled=true
	joint.angular_limit_lower=0.0
	joint.angular_limit_upper=0.0
	joint.node_a=joint.get_path_to(body)
	joint.node_b=joint.get_path_to(anchor)
	joint.disable_collision=true
	placed_bodies[str(record.entity_id)]=body
	placed_records[str(record.entity_id)]=record
	placement_joints[str(record.entity_id)]={"joint":joint,"anchor":anchor}
	return {"accepted":true,"reason":"physical_fixed_mount_created","physical_entity_id":record.entity_id,"physics_domain":"2d","mass_after_kg":body.mass}

func apply_environment_request(request: Dictionary, context: Dictionary = {}) -> Dictionary:
	request=_json_keys(request)
	var receipt: Dictionary={"accepted":false,"event_type":request.get("event_type",""),"sequence":request.get("sequence",-1),
		"entity_id":request.get("entity_id",PLAYER),"graph_id":request.get("graph_id",""),"tick":Engine.get_physics_frames(),"completed":false}
	if not initialized or not UNITS.json_safe(request) or not request.get("payload") is Dictionary:
		receipt.reason="invalid_environment_request"; return receipt
	for key in ["tick","sequence","generation"]:
		if not _number(request.get(key)) or float(request[key])!=floorf(float(request[key])) or int(request[key])<0:
			receipt.reason="invalid_environment_fence"; return receipt
	if int(request.tick)>Engine.get_physics_frames() or Engine.get_physics_frames()-int(request.tick)>120:
		receipt.reason="expired_environment_request"; return receipt
	if int(context.get("expected_actor_generation",actor.generation))!=actor.generation:
		receipt.reason="stale_physical_generation"; return receipt
	var key: String=_producer_key(request)
	if int(request.sequence)<=int(physical_sources.get(key,-1)):
		receipt.reason="duplicate_or_stale_environment_sequence"; return receipt
	var payload: Dictionary=request.payload
	match str(request.event_type):
		"pressure_flow_request":
			var connection: String=str(payload.get("connection_id",""))
			var door: Dictionary=_doors.get(connection,{})
			if connection=="anchorage:scar_breach":
				var aperture: Dictionary=_breach_aperture()
				door={"centre_m":aperture.centre_m,"size_m":[0.2,2.8],"a":world.roles.scar,"open":true}
			if door.is_empty():
				receipt.reason="no_registered_pressure_aperture"; return receipt
			for field in ["duration_s","mass_flow_kg_s","pressure_force_bound_n"]:
				if not _number(payload.get(field)) or float(payload[field])<0:
					receipt.reason="invalid_pressure_quantity"; return receipt
			var aperture: Vector3=ANCHORAGE.vec(door.centre_m)
			var impulse:=Vector3.ZERO
			if actor is RigidBody2D and bool(door.open) and actor_position_m().distance_to(aperture)<2.5:
				var direction:=Vector3.RIGHT if float(door.size_m[1])>float(door.size_m[0]) else Vector3.UP
				if direction==Vector3.UP and interior_layout.rooms_by_id.has(door.a) and interior_layout.rooms_by_id.has(door.get("b","")):
					if float(interior_layout.rooms_by_id[door.b].origin_m[1])<float(interior_layout.rooms_by_id[door.a].origin_m[1]): direction=Vector3.DOWN
				if str(payload.get("from_compartment_id",""))!=str(door.a): direction=-direction
				# A local, bounded momentum-flux model; the pressure bound is never
				# applied as an unlimited entire-compartment force to the astronaut.
				var force_n: float=minf(float(payload.pressure_force_bound_n),float(payload.mass_flow_kg_s)*40.0)
				var exposure: float=clampf(1.0-actor_position_m().distance_to(aperture)/2.5,0,1)
				impulse=direction*force_n*minf(float(payload.duration_s),0.1)*exposure
				actor.apply_central_impulse(ANCHORAGE.canvas(impulse))
				station_momentum_ns-=impulse
			receipt["impulse_ns"]=_arr(impulse)
			receipt["reason"]="local_pressure_impulse_completed" if impulse.length_squared()>0 else "no_exposed_physical_target"
			receipt["model"]="bounded local 40m/s momentum flux, 2.5m aperture radius, fixed station reaction ledger"
		"physical_attack_request":
			if str(request.get("entity_id",""))!="anchorage:security" or str(request.get("target_entity_id",PLAYER))!=PLAYER:
				receipt.reason="no_registered_physical_attacker"; return receipt
			if int(payload.get("expires_tick",request.tick))<Engine.get_physics_frames(): receipt.reason="expired_attack"; return receipt
			if not actor is RigidBody2D or location_snapshot().sector_id!=world.roles.machine_vault:
				receipt.reason="target_outside_physical_attack_volume"; return receipt
			if not _number(payload.get("energy_j")) or float(payload.energy_j)<0 or float(payload.energy_j)>1000:
				receipt.reason="invalid_attack_energy"; return receipt
			var from: Vector2=_sentinel.position
			var to: Vector2=actor.position
			var query:=PhysicsRayQueryParameters2D.create(from,to,7,[_sentinel.get_rid()])
			var hit: Dictionary=interior.get_world_2d().direct_space_state.intersect_ray(query)
			if hit.is_empty() or hit.get("collider")!=actor:
				receipt.reason="physical_line_of_sight_blocked_no_impact"
				receipt.accepted=true
				receipt.completed=true
				physical_sources[key]=int(request.sequence)
				return receipt
			_physics_sequence+=1
			var impulse: Vector2=(to-from).normalized()*minf(sqrt(2.0*float(payload.energy_j)*actor.mass),25.0)
			actor.apply_central_impulse(impulse*64.0)
			station_momentum_ns-=Vector3(impulse.x,-impulse.y,0)
			receipt["impact"]={"schema_version":1,"event_type":"physical_impact","entity_id":PLAYER,"generation":actor.generation,
				"tick":Engine.get_physics_frames(),"sequence":_physics_sequence,"payload":{"impact_id":"impact:sentinel:%d"%_physics_sequence,
				"source_entity_id":"anchorage:security","authority":"2d","energy_j":float(payload.energy_j),
				"expected_damage_generation":int(context.get("expected_damage_generation",0)),"hit_position_m":[hit.position.x/64.0,-hit.position.y/64.0,0]}}
			receipt.reason="physical_ray_impact_confirmed"
		_:
			receipt.reason="unsupported_environment_request"; return receipt
	physical_sources[key]=int(request.sequence)
	receipt.accepted=true
	receipt.completed=true
	receipt["physics_generation"]=actor.generation
	physical_receipts.append(receipt)
	if physical_receipts.size()>512: physical_receipts=physical_receipts.slice(-512)
	return receipt

func process_physical_requests(requests: Array, context: Dictionary = {}) -> Array:
	var receipts: Array=[]
	for request: Dictionary in requests: receipts.append(apply_environment_request(request,context))
	return receipts

func take_habitat_impacts() -> Array:
	var result: Array=_habitat_impacts.duplicate(true)
	_habitat_impacts.clear()
	return result

func _plain_body_record(body: Node, id: String, domain: String) -> Dictionary:
	var p: Vector3
	var v: Vector3
	var w: Vector3
	var q: Quaternion
	if domain=="2d":
		p=Vector3(body.position.x/64.0,-body.position.y/64.0,0)
		v=Vector3(body.linear_velocity.x/64.0,-body.linear_velocity.y/64.0,0)
		w=Vector3(0,0,-body.angular_velocity)
		q=Quaternion(Vector3.BACK,-body.rotation)
	else:
		p=body.position
		v=body.linear_velocity
		w=body.angular_velocity
		q=body.basis.get_rotation_quaternion()
	return {"schema_version":1,"entity_id":id,"sector_id":INTERIOR if domain=="2d" else EXTERIOR,
		"kind":"cargo","physics_domain":domain,"generation":0,"mass_kg":body.mass,
		"pose_m":{"position_xyz":_arr(p),"quaternion_xyzw":[q.x,q.y,q.z,q.w]},
		"linear_velocity_m_s":_arr(v),"angular_velocity_rad_s":_arr(w),"state":{}}

func capture_state() -> Dictionary:
	if not initialized or not is_instance_valid(actor): return {}
	var dock_id: String=""
	if mechanics.docks.has(ship.get_instance_id()):
		var anchor: Node=mechanics.docks[ship.get_instance_id()].anchor.get_ref()
		dock_id="dock:departure" if anchor==exterior_layout.home_anchor else "dock:anchorage"
	var sources: Dictionary={}
	for id: String in source_bodies: sources[id]=_plain_body_record(source_bodies[id],id,"2d")
	var placements: Dictionary={}
	for id: String in placed_bodies: placements[id]=coordinator.snapshot(id)
	var doors: Dictionary={}
	for id: String in _doors: doors[id]=bool(_doors[id].open)
	var tow: Dictionary={}
	if not _tow_id.is_empty() and mechanics.tows.has(_tow_id):
		var held: Dictionary=mechanics.tows[_tow_id]
		tow={"active":true,"ship_anchor_m":_arr(held.ship_anchor),"cargo_anchor_m":_arr(held.cargo_anchor),"length_m":held.length_m,
			"work_j":held.work_j,"stiffness_n_m":held.stiffness_n_m,"damping_n_s_m":held.damping_n_s_m,"break_force_n":held.break_force_n}
	var data: Dictionary={"schema_version":1,"world_id":world.world_id,"tick":Engine.get_physics_frames(),
		"actor":coordinator.snapshot(PLAYER),"ship":coordinator.snapshot(SHIP_ID),"dock_anchor_id":dock_id,
		"ledger":ledger.duplicate(true),"inventory_mass_kg":inventory_mass_kg,"base_mass_kg":base_mass_kg,
		"location":location_snapshot(),"physical_transactions":physical_transactions.duplicate(true),"physical_sources":physical_sources.duplicate(true),
		"source_bodies":sources,"source_contents":source_contents.duplicate(true),"source_claims":source_claims.duplicate(true),
		"placed_records":placements,"station_material_kg":station_material_kg,"station_momentum_ns":_arr(station_momentum_ns),
		"doors":doors,"tether":actor.session.tether.snapshot(),"grip":actor.grip_state(),"tow":tow,
		"cargo_3d":_plain_body_record(exterior_layout.cargo,"cargo:survey_core","3d"),
		"cargo_2d":_plain_body_record(interior_layout.cargo,"cargo:workshop_crate","2d"),
		"capture_ledger":coordinator.capture_anchor_ledger(CAPTURE),"input_sequence":input_bridge.sequence,
		"physical_sequence":_physics_sequence,"pilot_assist":pilot_assist,"navigation_assist":navigation_assist,"return_guidance":_return_guidance,
		"save_ready":coordinator._queue.is_empty() and actor.physical_geometry_state().status=="standing_settled",
		"hardware_acceptance":false}
	data.tether["local_point_m"]=_arr(actor._tether_local_m)
	data.grip["local_point_m"]=_arr(actor._grab_local_m)
	return data if UNITS.json_safe(data) else {}

func validate_state(data: Dictionary, source_world: Dictionary) -> Dictionary:
	if not UNITS.json_safe(data) or data.get("schema_version")!=1 or data.get("world_id")!=source_world.get("world_id"):
		return {"ok":false,"reason":"invalid_physical_save_world"}
	if not bool(data.get("save_ready",false)): return {"ok":false,"reason":"finish_transfer_and_stand_before_save"}
	for key in ["actor","ship","ledger","location","physical_transactions","physical_sources","source_bodies","source_contents","source_claims","placed_records","doors","tether","grip","tow","cargo_2d","cargo_3d","capture_ledger"]:
		if not data.get(key) is Dictionary: return {"ok":false,"reason":"missing_physical_save_"+key}
	for key in ["inventory_mass_kg","base_mass_kg","station_material_kg"]:
		if not _number(data.get(key)) or float(data[key])<0: return {"ok":false,"reason":"invalid_saved_"+key}
	if float(data.base_mass_kg)<=0 or absf(float(data.actor.get("mass_kg",0))-float(data.base_mass_kg)-float(data.inventory_mass_kg))>0.00001:
		return {"ok":false,"reason":"saved_actor_inventory_mass_mismatch"}
	if not UNITS.numeric_array(data.get("station_momentum_ns"),3): return {"ok":false,"reason":"invalid_saved_station_momentum"}
	for key in ["tick","input_sequence","physical_sequence"]:
		if not _number(data.get(key)) or float(data[key])!=floorf(float(data[key])) or float(data[key])<0: return {"ok":false,"reason":"invalid_saved_clock"}
	for record: Dictionary in [data.actor,data.ship,data.cargo_2d,data.cargo_3d]:
		var error: String=UNITS.record_error(record)
		if not error.is_empty(): return {"ok":false,"reason":"invalid_body_record:"+error}
	if data.actor.entity_id!=PLAYER or data.ship.entity_id!=SHIP_ID or data.ship.physics_domain!="3d" or data.actor.physics_domain not in ["2d","3d"]:
		return {"ok":false,"reason":"physical_save_identity_changed"}
	if not data.actor.state.get("adapter") is Dictionary or not data.ship.state.get("adapter") is Dictionary:
		return {"ok":false,"reason":"physical_adapter_missing"}
	var candidate_actor: Node=ACTOR2.new() if data.actor.physics_domain=="2d" else ACTOR3.new()
	candidate_actor.configure(PLAYER)
	var actor_ok: bool=candidate_actor.import_snapshot(data.actor)
	candidate_actor.free()
	if not actor_ok: return {"ok":false,"reason":"actor_snapshot_not_representable"}
	var candidate_ship=SHIP.new()
	candidate_ship.configure(str(data.ship.state.adapter.get("vessel_id","")),SHIP_ID,int(data.ship.generation))
	var ship_ok: bool=candidate_ship.validate_physical_record(data.ship) and candidate_ship.import_physical_state(data.ship.state.adapter)
	var principal_to_hull: Basis=candidate_ship.principal_to_hull
	var port: Vector3=candidate_ship.model.definition.docking_port_m
	var saved_crew_mass: float=float(candidate_ship.crew_payload.get("mass_kg",0.0))
	candidate_ship.free()
	if not ship_ok: return {"ok":false,"reason":"ship_snapshot_not_representable"}
	var seated: String=str(data.actor.state.adapter.get("vehicle_id",""))
	var occupant: String=str(data.ship.state.adapter.get("occupant_id",""))
	if (not seated.is_empty() and (seated!=SHIP_ID or occupant!=PLAYER or data.actor.physics_domain!="3d")) or (seated.is_empty() and not occupant.is_empty()):
		return {"ok":false,"reason":"physical_saved_occupancy_mismatch"}
	if not seated.is_empty() and absf(saved_crew_mass-float(data.actor.mass_kg))>0.00001:
		return {"ok":false,"reason":"saved_crew_mass_disagrees_with_actor"}
	if data.dock_anchor_id not in ["","dock:departure","dock:anchorage"]: return {"ok":false,"reason":"unknown_saved_berth"}
	if not str(data.dock_anchor_id).is_empty():
		var hull_basis: Basis=Basis(UNITS.quaternion(data.ship.pose_m.quaternion_xyzw))*principal_to_hull.transposed()
		var anchor: Node=exterior_layout.home_anchor if data.dock_anchor_id=="dock:departure" else exterior_layout.target_anchor
		var point: Vector3=ANCHORAGE.vec(data.ship.pose_m.position_xyz)+hull_basis*port
		var target: Vector3=anchor.position+port
		var point_velocity: Vector3=ANCHORAGE.vec(data.ship.linear_velocity_m_s)+ANCHORAGE.vec(data.ship.angular_velocity_rad_s).cross(hull_basis*port)
		if point.distance_to(target)>1.25 or point_velocity.length()>1.2 or hull_basis.get_rotation_quaternion().angle_to(Quaternion.IDENTITY)>0.4:
			return {"ok":false,"reason":"saved_berth_outside_physical_admission"}
	for id: String in _doors:
		if not data.doors.get(id) is bool: return {"ok":false,"reason":"missing_saved_hatch"}
	if data.source_bodies.size()!=source_bodies.size() or data.source_contents.size()!=source_bodies.size(): return {"ok":false,"reason":"saved_source_set_changed"}
	for source: Dictionary in source_world.resources:
		var id: String=str(source.id)
		if not data.source_bodies.get(id) is Dictionary or not data.source_contents.get(id) is Dictionary:
			return {"ok":false,"reason":"saved_source_missing"}
		var record: Dictionary=data.source_bodies[id]
		if not UNITS.record_error(record).is_empty() or record.entity_id!=id or record.physics_domain!="2d": return {"ok":false,"reason":"saved_source_body_invalid"}
		var contents: Dictionary=data.source_contents[id]
		if data.source_claims.has(id):
			if not contents.is_empty() or not data.source_claims[id] is Dictionary or data.source_claims[id].get("items")!=source.items:
				return {"ok":false,"reason":"claimed_source_contents_recreated"}
		elif contents!=source.items: return {"ok":false,"reason":"source_contents_changed"}
		if absf(float(record.mass_kg)-1.0-_items_mass(contents))>0.00001: return {"ok":false,"reason":"source_physical_mass_mismatch"}
	for id: String in data.placed_records:
		var record: Variant=data.placed_records[id]
		if not record is Dictionary or not UNITS.record_error(record).is_empty() or record.get("entity_id")!=id or record.get("physics_domain")!="2d" or not record.state.get("slot_id") is String:
			return {"ok":false,"reason":"invalid_saved_physical_placement"}
		if not id.begins_with("construction:") or not interior_layout.rooms_by_id.has(record.state.get("habitat_sector_id","")):
			return {"ok":false,"reason":"unknown_saved_construction_identity"}
		var known_slot: bool=false
		for slot: Dictionary in source_world.construction_slots:
			if slot.id==record.state.slot_id:
				known_slot=id=="construction:"+str(slot.id) and slot.sector_id==record.state.habitat_sector_id and record.kind in slot.allowed
		if not known_slot: return {"ok":false,"reason":"saved_construction_slot_mismatch"}
	if bool(data.tether.get("active",false)):
		var anchor: Node=_anchor_by_id(str(data.tether.get("anchor_id","")))
		if anchor==null or not _number(data.tether.get("rest_length_m")) or float(data.tether.rest_length_m)<0.8 or float(data.tether.rest_length_m)>30:
			return {"ok":false,"reason":"saved_tether_anchor_invalid"}
		if (data.actor.physics_domain=="2d" and not anchor is Node2D) or (data.actor.physics_domain=="3d" and not anchor is Node3D) or not seated.is_empty():
			return {"ok":false,"reason":"saved_tether_owner_domain_mismatch"}
		if not UNITS.numeric_array(data.tether.get("local_point_m",[0,0,0]),3): return {"ok":false,"reason":"invalid_tether_local_point"}
	if bool(data.grip.get("active",false)):
		var id: String=str(data.grip.get("entity_id",""))
		var held: Dictionary=data.cargo_3d if id=="cargo:survey_core" else (data.cargo_2d if id=="cargo:workshop_crate" else data.source_bodies.get(id,{}))
		if held.is_empty() or _cargo_by_id(id)==null: return {"ok":false,"reason":"saved_grip_target_missing"}
		if held.physics_domain!=data.actor.physics_domain or not seated.is_empty(): return {"ok":false,"reason":"saved_grip_owner_domain_mismatch"}
		if not UNITS.numeric_array(data.grip.get("local_point_m",[0,0,0]),3): return {"ok":false,"reason":"invalid_grip_local_point"}
		var point: Vector3=ANCHORAGE.vec(held.pose_m.position_xyz)+Basis(UNITS.quaternion(held.pose_m.quaternion_xyzw))*ANCHORAGE.vec(data.grip.get("local_point_m",[0,0,0]))
		if point.distance_to(ANCHORAGE.vec(data.actor.pose_m.position_xyz))>float(actor.session.profile.grab_reach_m)*2.0 or float(held.mass_kg)>float(actor.session.profile.grab_max_mass_kg):
			return {"ok":false,"reason":"saved_grip_beyond_active_constraint_bound"}
	if bool(data.tow.get("active",false)):
		for key: String in ["length_m","work_j","stiffness_n_m","damping_n_s_m","break_force_n"]:
			if not _number(data.tow.get(key)) or float(data.tow[key])<0: return {"ok":false,"reason":"invalid_saved_tow_parameter"}
		if float(data.tow.length_m)<0.5 or not UNITS.numeric_array(data.tow.get("ship_anchor_m"),3) or not UNITS.numeric_array(data.tow.get("cargo_anchor_m"),3):
			return {"ok":false,"reason":"invalid_saved_tow_geometry"}
	return {"ok":true,"reason":"physical_save_preflight_passed"}

func restore_state(data: Dictionary, source_world: Dictionary) -> Dictionary:
	var checked: Dictionary=validate_state(data,source_world)
	if not bool(checked.ok): return checked
	# Stage replacement owners disabled. Nothing yields or solves during commit.
	var actor_record: Dictionary=data.actor.duplicate(true)
	var ship_record: Dictionary=data.ship.duplicate(true)
	actor_record.generation=maxi(int(actor_record.generation),int(actor.generation))+1
	ship_record.generation=maxi(int(ship_record.generation),int(ship.generation))+1
	var next_actor: Node=_actor_factory_2d(actor_record) if actor_record.physics_domain=="2d" else _actor_factory_3d(actor_record)
	var next_ship: Node=_actor_factory_3d(ship_record)
	var aa=BODY_ADAPTER.new(next_actor,str(actor_record.physics_domain))
	var sa=BODY_ADAPTER.new(next_ship,"3d")
	var host: Node=interior if actor_record.physics_domain=="2d" else exterior
	if not aa.stage_in_host(host) or not sa.stage_in_host(exterior) or not aa.apply_record(actor_record) or not sa.apply_record(ship_record):
		next_actor.free(); next_ship.free()
		return {"ok":false,"reason":"saved_owner_staging_failed"}
	var next_coordinator=COORDINATOR.new()
	add_child(next_coordinator)
	next_coordinator.register_frame(INTERIOR,Transform3D(Basis.IDENTITY,ENTRY_ORIGIN))
	next_coordinator.register_frame(EXTERIOR,Transform3D.IDENTITY)
	next_coordinator.register_capture_anchor(CAPTURE,INTERIOR,Vector3(2,1.1,0),1.8,500,200,1000)
	next_coordinator.register_domain("2d",interior,Callable(self,"_actor_factory_2d"))
	next_coordinator.register_domain("3d",exterior,Callable(self,"_actor_factory_3d"))
	var old_actor: Node=actor
	var old_ship: Node=ship
	var previous_actor_adapter=coordinator._entities[PLAYER].adapter
	var previous_ship_adapter=coordinator._entities[SHIP_ID].adapter
	var previous_command: Dictionary=old_ship.model.command.duplicate(true)
	var previous_throttles: PackedFloat64Array=old_ship.model.throttles.duplicate()
	previous_actor_adapter.set_authority(false)
	previous_ship_adapter.set_authority(false)
	# Restore staged collision channels before constructing the coordinator adapter.
	next_actor.collision_layer=2
	next_actor.collision_mask=13
	next_actor.process_mode=Node.PROCESS_MODE_INHERIT
	next_ship.collision_layer=int(next_ship.model.definition.collision_layer)
	next_ship.collision_mask=int(next_ship.model.definition.collision_mask)
	next_ship.process_mode=Node.PROCESS_MODE_INHERIT
	var accepted_actor: Dictionary=next_coordinator.register_entity(actor_record,next_actor)
	var accepted_ship: Dictionary=next_coordinator.register_entity(ship_record,next_ship)
	if not bool(accepted_actor.get("accepted",false)) or not bool(accepted_ship.get("accepted",false)):
		next_actor.free(); next_ship.free(); next_coordinator.free()
		previous_actor_adapter.set_authority(true); previous_ship_adapter.set_authority(true)
		old_ship.model.command=previous_command; old_ship.model.throttles=previous_throttles
		return {"ok":false,"reason":"saved_owner_admission_failed","actor":accepted_actor,"ship":accepted_ship}
	var next_mechanics=LINKS.new()
	add_child(next_mechanics)
	if not str(data.dock_anchor_id).is_empty():
		var anchor: Node=exterior_layout.home_anchor if data.dock_anchor_id=="dock:departure" else exterior_layout.target_anchor
		var port: Vector3=next_ship.model.definition.docking_port_m
		var docked: Dictionary=next_mechanics.request_dock(next_ship,anchor,{"ship_port_m":port,"anchor_port_m":port})
		if not bool(docked.get("accepted",false)):
			next_actor.free(); next_ship.free(); next_coordinator.free(); next_mechanics.free()
			previous_actor_adapter.set_authority(true); previous_ship_adapter.set_authority(true)
			old_ship.model.command=previous_command; old_ship.model.throttles=previous_throttles
			return {"ok":false,"reason":"saved_dock_rejected","detail":docked}
	# All replacements admitted; retire old authority and publish one complete set.
	old_actor.release_tether()
	old_actor.release_object()
	mechanics.release_dock(old_ship)
	if not _tow_id.is_empty(): mechanics.release_tow(_tow_id)
	mechanics.free()
	coordinator.free()
	old_actor.free()
	old_ship.free()
	for id: String in placement_joints:
		placement_joints[id].joint.free()
		placement_joints[id].anchor.free()
	for body: Node in placed_bodies.values(): body.free()
	placement_joints.clear(); placed_bodies.clear(); placed_records.clear()
	actor=next_actor
	ship=next_ship
	coordinator=next_coordinator
	mechanics=next_mechanics
	pose_history=POSE_HISTORY.new()
	_apply_plain_body(exterior_layout.cargo,data.cargo_3d)
	_apply_plain_body(interior_layout.cargo,data.cargo_2d)
	for id: String in source_bodies: _apply_plain_body(source_bodies[id],data.source_bodies[id])
	source_contents=data.source_contents.duplicate(true)
	source_claims=data.source_claims.duplicate(true)
	for id: String in data.placed_records:
		var record: Dictionary=data.placed_records[id].duplicate(true)
		var room: Dictionary=interior_layout.rooms_by_id[record.state.habitat_sector_id]
		record.sector_id=record.state.habitat_sector_id
		record.pose_m.position_xyz=_arr(ANCHORAGE.vec(record.pose_m.position_xyz)-ANCHORAGE.vec(room.origin_m))
		var built: Dictionary=_stage_placement(record)
		if bool(built.get("ok",false)): _activate_placement(built)
	for id: String in _doors:
		_doors[id].open=bool(data.doors[id])
		_doors[id].shape.disabled=bool(data.doors[id])
	inventory_mass_kg=float(data.inventory_mass_kg)
	base_mass_kg=float(data.base_mass_kg)
	ledger=data.ledger.duplicate(true)
	physical_transactions=data.physical_transactions.duplicate(true)
	physical_sources=data.physical_sources.duplicate(true)
	station_material_kg=float(data.station_material_kg)
	station_momentum_ns=ANCHORAGE.vec(data.station_momentum_ns)
	current_compartment=str(data.location.sector_id)
	input_bridge.sequence=maxi(input_bridge.sequence,int(data.input_sequence))+1
	_physics_sequence=maxi(_physics_sequence,int(data.physical_sequence))+1
	pilot_assist=bool(data.pilot_assist)
	navigation_assist=bool(data.navigation_assist)
	_return_guidance=bool(data.return_guidance)
	_input_override={}
	_habitat_impacts.clear()
	_tow_id=""
	if bool(data.tether.get("active",false)):
		actor.attach_tether(_anchor_by_id(str(data.tether.anchor_id)),ANCHORAGE.vec(data.tether.get("local_point_m",[0,0,0])),float(data.tether.rest_length_m))
	actor.session.tether.spool_work_j=float(data.tether.get("spool_work_j",0))
	actor.session.tether.broken=bool(data.tether.get("broken",false))
	if bool(data.grip.get("active",false)):
		# Reconstruct an already admitted compliant grip within its active release
		# bound. New grabs still use the donor's shorter acquisition reach.
		var held: Node=_cargo_by_id(str(data.grip.entity_id))
		actor._grabbed=weakref(held)
		actor._grab_local_m=ANCHORAGE.vec(data.grip.get("local_point_m",[0,0,0]))
		actor.add_collision_exception_with(held)
	if bool(data.tow.get("active",false)):
		var towing: Dictionary=mechanics.attach_tow(ship,exterior_layout.cargo,ANCHORAGE.vec(data.tow.ship_anchor_m),ANCHORAGE.vec(data.tow.cargo_anchor_m),float(data.tow.length_m),{
			"stiffness_n_m":data.tow.stiffness_n_m,"damping_n_s_m":data.tow.damping_n_s_m,"break_force_n":data.tow.break_force_n})
		if bool(towing.get("accepted",false)):
			_tow_id=str(towing.tow_id)
			mechanics.tows[_tow_id].work_j=float(data.tow.work_j)
	var saved_ledger: Dictionary=data.capture_ledger
	var anchor_ledger: Dictionary=coordinator._anchors[CAPTURE]
	anchor_ledger.impulse_received_ns=ANCHORAGE.vec(saved_ledger.get("impulse_received_ns",[0,0,0]))
	anchor_ledger.angular_impulse_received_nms=ANCHORAGE.vec(saved_ledger.get("angular_impulse_about_anchor_received_nms",[0,0,0]))
	anchor_ledger.heat_received_j=float(saved_ledger.get("heat_received_j",0))
	anchor_ledger.work_supplied_j=float(saved_ledger.get("work_supplied_j",0))
	anchor_ledger.captures=int(saved_ledger.get("captures",0))
	_publish_presentation(Engine.get_physics_frames())
	_update_visibility()
	_previous_location=location_snapshot()
	return {"ok":true,"accepted":true,"reason":"physical_world_replaced_atomically","actor_generation":actor.generation,"ship_generation":ship.generation,
		"active_actor_authorities":coordinator.active_authorities(PLAYER),"active_ship_authorities":coordinator.active_authorities(SHIP_ID)}

func _apply_plain_body(body: Node, record: Dictionary) -> void:
	var adapter=BODY_ADAPTER.new(body,str(record.physics_domain))
	adapter.apply_record(record)
	if body is RigidBody2D and source_bodies.values().has(body): body.constant_force=Vector2(0,body.mass*9.81*64.0)

func _anchor_by_id(id: String) -> Node:
	if id=="anchor:salvage": return exterior_layout.tether_anchor
	for anchor: Node in interior_layout.tether_anchors:
		if str(anchor.get_meta("entity_id",""))==id: return anchor
	return null

func _cargo_by_id(id: String) -> Node:
	if id=="cargo:survey_core": return exterior_layout.cargo
	if id=="cargo:workshop_crate" or id=="PhysicalWorkshopCrate": return interior_layout.cargo
	return source_bodies.get(id)

func resource_location(id: String) -> Dictionary:
	if not source_bodies.has(id): return {}
	var body: RigidBody2D=source_bodies[id]
	var p:=Vector3(body.position.x/64.0,-body.position.y/64.0,0)
	var room_id: String=_room_at(p)
	var origin: Vector3=ANCHORAGE.vec(interior_layout.rooms_by_id[room_id].origin_m)
	return {"entity_id":id,"sector_id":room_id,"position_m":_arr(p-origin),"world_position_m":_arr(p),
		"claimed":source_claims.has(id),"mass_kg":body.mass,"contents":source_contents.get(id,{}).duplicate(true),"authoritative":true}

func _breach_aperture() -> Dictionary:
	if not interior_layout.get("rooms_by_id",{}).has(world.get("roles",{}).get("scar","")): return {}
	var room: Dictionary=interior_layout.rooms_by_id[world.roles.scar]
	var p: Vector3=ANCHORAGE.vec(room.origin_m)+Vector3(float(room.extent_m[0]),1.4,0)
	var area: float=0.0
	for connection: Dictionary in world.graph.connections:
		if connection.id=="anchorage:scar_breach": area=float(connection.area_m2)
	return {"id":"anchorage:scar_breach","sector_id":world.roles.scar,"centre_m":_arr(p),"direction_xyz":[1,0,0],
		"area_m2":area,"gas_only":true,"collision_policy":"sub-capsule hole; character wall collider retained"}

static func _json_keys(value: Variant) -> Variant:
	# Habitat permits Godot StringName dictionary keys; the shared physical
	# contract persists plain JSON strings. Normalize only those types, never
	# stringify vectors, handles, nonfinite values or arbitrary objects.
	if value is Dictionary:
		var result: Dictionary={}
		for key: Variant in value:
			if not key is String and not key is StringName: return value
			result[str(key)]=_json_keys(value[key])
		return result
	if value is Array:
		var result: Array=[]
		for child: Variant in value: result.append(_json_keys(child))
		return result
	if value is StringName: return str(value)
	return value

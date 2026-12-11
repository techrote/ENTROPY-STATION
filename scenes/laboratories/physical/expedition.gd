extends Node
## Original cumulative orbital recovery laboratory; physical adapters own motion.
const COORDINATOR = preload("res://core/physics_domains/domain_coordinator.gd")
const BACKEND = preload("res://core/physics_domains/backend_identity.gd")
const ACTOR2 = preload("res://gameplay/actors/astronaut_2d.gd")
const ACTOR3 = preload("res://gameplay/actors/astronaut_3d.gd")
const SHIP = preload("res://gameplay/spacecraft/spacecraft_body_3d.gd")
const SHIP2 = preload("res://gameplay/spacecraft/spacecraft_body_2d.gd")
const LINKS = preload("res://gameplay/spacecraft/mechanical_links.gd")
const GEOMETRY = preload("res://scenes/laboratories/physical/lab_geometry.gd")
const INPUT = preload("res://scenes/laboratories/physical/input_bridge.gd")
const POSE_HISTORY = preload("res://core/physics_domains/pose_history.gd")
const PERFORMANCE_CAPTURE = preload("res://scenes/laboratories/physical/performance_capture.gd")
var PLAYER: String = "astronaut:salvager" # Configurable before ready for cumulative identity.
const SHIP_ID: String = "spacecraft:player"
const INTERIOR: String = "physical:interior"
const EXTERIOR: String = "physical:exterior"
const CAPTURE: String = "capture:airlock"
const VESSELS: Array[String] = ["utility_shuttle","salvage_tug","survey_cutter","cargo_platform","eva_rig"]
const VESSEL_NAMES: Array[String] = ["Utility shuttle","Salvage tug","Survey cutter","Cargo platform","Personal propulsion rig"]
var coordinator = COORDINATOR.new()
var mechanics = LINKS.new()
var input_bridge = INPUT.new()
var pose_history = POSE_HISTORY.new()
var performance_capture = PERFORMANCE_CAPTURE.new()
var last_performance_capture: Dictionary = {}
var last_performance_file: Dictionary = {}
var _capture_build_identity: Dictionary = {}
var _capture_button: Button
var actor: Node
var ship: RigidBody3D
var interior: Node2D
var exterior: Node3D
var interior_layout: Dictionary
var exterior_layout: Dictionary
var camera_2d: Camera2D
var camera_3d: Camera3D
var external_control: bool = false
var initialized: bool = false
var initialization_error: String = ""
var pilot_assist: bool = true
var navigation_assist: bool = false
var ledger: Dictionary = {"interior":false,"board":false,"flight":false,"dock":false,"eva":false,"secure":false,"recover":false,"return":false}
var events: Array[Dictionary] = []
var frame_samples_ms: Array[float] = []
var control_samples_us: Array[float] = []
var _pending_board: bool = false
var _pending_board_generation: int = -1
var _request_sequence: int = 0
var _ship_generation: int = 0
var _display_domain: String = ""
var _camera_reset: bool = true
var _input_override: Dictionary = {}
var _has_grab: bool = false
var _cargo_grab_start := Vector3.ZERO
var _tow_id: String = ""
var _gravity_index: int = 0
var _hud_accumulator: float = 0.0
var _message: String = "Cross the service concourse to the shuttle access."
var _header: Label
var _objective: Label
var _status: Label
var _prompt: Label
var _help: PanelContainer
var _selector: OptionButton
var _assist_check: CheckButton
var _gravity_button: Button
var _mouse_delta := Vector2.ZERO
var _rope_mesh: MeshInstance3D
var _rope_material: StandardMaterial3D

func _ready() -> void:
    if OS.get_cmdline_user_args().has("--physical-export-smoke"):
        external_control = true
    INPUT.install()
    if not InputMap.has_action("es_navigation"):
        InputMap.add_action("es_navigation")
        var key := InputEventKey.new()
        key.physical_keycode = KEY_N
        InputMap.action_add_event("es_navigation", key)
    interior = Node2D.new()
    interior.name = "PlanarConcourse"
    add_child(interior)
    exterior = Node3D.new()
    exterior.name = "OrbitalAnchorage"
    add_child(exterior)
    interior_layout = GEOMETRY.build_interior(interior)
    exterior_layout = GEOMETRY.build_exterior(exterior)
    _rope_mesh = MeshInstance3D.new()
    _rope_mesh.mesh = ImmediateMesh.new()
    _rope_material = StandardMaterial3D.new()
    _rope_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _rope_material.albedo_color = Color(1.0,0.72,0.25)
    exterior.add_child(_rope_mesh)
    camera_2d = Camera2D.new()
    camera_2d.zoom = Vector2(0.9,0.9)
    interior.add_child(camera_2d)
    camera_3d = Camera3D.new()
    camera_3d.near = 0.05
    camera_3d.far = 250.0
    camera_3d.fov = 62.0
    exterior.add_child(camera_3d)
    add_child(coordinator)
    add_child(mechanics)
    coordinator.register_frame(INTERIOR,Transform3D(Basis.IDENTITY,Vector3(-19.2,-1.1,0)))
    coordinator.register_frame(EXTERIOR,Transform3D.IDENTITY)
    coordinator.register_capture_anchor(CAPTURE,INTERIOR,Vector3(19.2,1.1,0),2.5,500.0,200.0,1000.0)
    coordinator.register_domain("2d",interior,Callable(self,"_actor_factory_2d"))
    coordinator.register_domain("3d",exterior,Callable(self,"_actor_factory_3d"))
    actor = ACTOR2.new()
    actor.configure(PLAYER,Vector3(1.7,1.4,0))
    actor.sector_id = INTERIOR
    actor.set_gravity(interior_gravity_m_s2())
    interior.add_child(actor)
    var admitted: Dictionary = coordinator.register_entity(actor.snapshot(),actor)
    if not bool(admitted.get("accepted",false)):
        initialization_error = str(admitted.get("reason","actor_registration_failed"))
    _spawn_vessel("utility_shuttle")
    _build_hud()
    initialized = initialization_error.is_empty() and BACKEND.is_rapier_pair()
    if not initialized:
        _message = "Physical laboratory unavailable: " + initialization_error
        set_physics_process(false)
    _update_visibility()
    _refresh_hud()
    call_deferred("_secure_home_berth")
    if OS.get_cmdline_user_args().has("--physical-export-smoke"):
        call_deferred("_export_smoke")

func _export_smoke() -> void:
    await preload("res://tests/physical/export_smoke.gd").run(self)

func _unhandled_input(event: InputEvent) -> void:
    if get_viewport().gui_get_focus_owner() != null and not external_control:
        _mouse_delta = Vector2.ZERO
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        return
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
    elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _mouse_delta += event.relative
    elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
    if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _actor_factory_2d(record: Dictionary) -> Node:
    if str(record.kind) == "spacecraft":
        var vessel = SHIP2.new()
        vessel.configure(str(record.state.adapter.vessel_id),str(record.entity_id),int(record.generation))
        vessel.sector_id = str(record.sector_id)
        return vessel
    var body = ACTOR2.new()
    body.configure(str(record.entity_id),Vector3.ZERO)
    body.sector_id = str(record.sector_id)
    body.set_gravity(interior_gravity_m_s2())
    return body

func _actor_factory_3d(record: Dictionary) -> Node:
    if str(record.kind) == "spacecraft":
        var vessel = SHIP.new()
        vessel.configure(str(record.state.adapter.vessel_id),str(record.entity_id),int(record.generation))
        vessel.sector_id = str(record.sector_id)
        return vessel
    var body = ACTOR3.new()
    body.configure(str(record.entity_id),Vector3.ZERO)
    body.sector_id = str(record.sector_id)
    body.set_gravity(Vector3.ZERO)
    return body

func _spawn_vessel(vessel_id: String) -> void:
    if is_instance_valid(ship):
        mechanics.release_dock(ship)
        if not _tow_id.is_empty():
            mechanics.release_tow(_tow_id)
            _tow_id = ""
        var retired: Dictionary = coordinator.retire_entity(SHIP_ID,ship.generation)
        if not bool(retired.get("accepted",false)):
            initialization_error = "vessel_retirement:" + str(retired.get("reason","unknown"))
            return
        pose_history.retire(SHIP_ID,ship.generation)
        _ship_generation += 1
    ship = SHIP.new()
    ship.configure(vessel_id,SHIP_ID,_ship_generation)
    ship.sector_id = EXTERIOR
    exterior.add_child(ship)
    ship.global_position = Vector3.ZERO
    var admitted: Dictionary = coordinator.register_entity(ship.entity_record(),ship)
    if not bool(admitted.get("accepted",false)):
        initialization_error = "vessel_registration:" + str(admitted.get("reason","unknown"))
    pilot_assist = bool(ship.model.definition.default_assist)
    _camera_reset = true

func docking_options() -> Dictionary:
    # Service fixtures keep a shared hull-origin berth; the real constraint
    # joins the vessel-specific bow point to the corresponding berth socket.
    var port: Vector3 = ship.model.definition.docking_port_m
    return {"ship_port_m": port, "anchor_port_m": port}

func _secure_home_berth() -> void:
    if is_instance_valid(ship) and not ship.docked:
        _event("home_berth",mechanics.request_dock(ship,exterior_layout.home_anchor,docking_options()))

func select_vessel(index: int) -> bool:
    if _pending_board:
        _message = "Finish the airlock handoff before changing the vessel."
        return false
    if index < 0 or index >= VESSELS.size() or not is_instance_valid(ship):
        return false
    if not ship.occupant_id.is_empty() or ship.global_position.length() > 2.0:
        _message = "Change vessels at the home berth while disembarked."
        return false
    _spawn_vessel(VESSELS[index])
    call_deferred("_secure_home_berth")
    _message = VESSEL_NAMES[index] + " secured at the service berth."
    return initialization_error.is_empty()

func _physics_process(delta: float) -> void:
    var began: int = Time.get_ticks_usec()
    var tick: int = Engine.get_physics_frames()
    var completed: Array[Dictionary] = coordinator.advance_fixed_tick(tick)
    for receipt: Dictionary in completed:
        _event("domain_transfer",receipt)
        if str(receipt.get("entity_id","")) != PLAYER:
            continue
        if bool(receipt.get("accepted",false)):
            actor = coordinator.current_body(PLAYER)
            _camera_reset = true
            _update_visibility()
            if actor is RigidBody3D and _pending_board:
                board_ship(true)
                _pending_board = false
            else:
                _pending_board = false
                if actor is RigidBody2D and bool(ledger.recover):
                    ledger["return"] = true
                _message = "Airlock handoff committed. Suit and equipment identity retained."
        else:
            _pending_board = false
            _message = "Airlock: " + str(receipt.get("reason","rejected"))
    if not is_instance_valid(actor):
        return
    var ui_owns_input: bool = not external_control and get_viewport().gui_get_focus_owner() != null
    if ui_owns_input:
        _mouse_delta = Vector2.ZERO
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        if Input.is_action_just_pressed("ui_cancel"):
            get_viewport().gui_get_focus_owner().release_focus()
            _message = "Movement controls active. Tab selects the controls panel."
        # Keep this complete tick neutral even when cancel releases widget focus.
    if not external_control and not ui_owns_input:
        if Input.is_action_just_pressed("es_use"): interact()
        if Input.is_action_just_pressed("es_dock"): toggle_dock()
        if Input.is_action_just_pressed("es_tether"): toggle_tether()
        if Input.is_action_just_pressed("es_grab"): toggle_grab()
        if Input.is_action_just_pressed("es_navigation"):
            navigation_assist = not navigation_assist
            if navigation_assist: pilot_assist = true
            _message = "Approach guidance " + ("engaged; pilot inputs override." if navigation_assist else "off.")
        if Input.is_action_just_pressed("es_gravity"): cycle_gravity()
        if Input.is_action_just_pressed("es_help"): _help.visible = not _help.visible
        if Input.is_action_just_pressed("es_capture"): toggle_performance_capture()
        if Input.is_action_just_pressed("es_reset"):
            get_tree().reload_current_scene()
            return
    var planar: bool = actor is RigidBody2D
    var seated: bool = not str(actor.session.vehicle_id).is_empty()
    var command: Dictionary
    if external_control:
        command = _input_override.duplicate(true)
        input_bridge.sequence += 1
        command["tick"] = tick
        command["sequence"] = input_bridge.sequence
        command["generation"] = actor.generation
    elif ui_owns_input:
        command = input_bridge.neutral_command(tick,actor.generation)
    else:
        var flying: bool = seated or (actor.gravity_m_s2.length_squared() < 0.01 and not actor.grounded and not actor.magnetic and not actor.climbing)
        command = input_bridge.command(tick,actor.generation,planar,flying)
        if _mouse_delta.length_squared() > 0:
            var mouse_rate: Vector3 = Vector3(-_mouse_delta.y,-_mouse_delta.x,0) * input_bridge.sensitivity / (600.0 * delta)
            if input_bridge.invert_pitch: mouse_rate.x = -mouse_rate.x
            if planar: mouse_rate = Vector3(0,0,-_mouse_delta.x * input_bridge.sensitivity / (600.0 * delta))
            command["rotate"] = (Vector3(command.rotate) + mouse_rate).limit_length(1.0)
            command["rotation"] = command.rotate
            _mouse_delta = Vector2.ZERO
    if seated:
        command["generation"] = ship.generation
        command["entity_id"] = SHIP_ID
        if bool(command.get("assist_toggle",false)): pilot_assist = not pilot_assist
        command["assist"] = pilot_assist
        if navigation_assist and Vector3(command.get("translation",Vector3.ZERO)).length() < 0.1 and Vector3(command.get("rotation",Vector3.ZERO)).length() < 0.1:
            _approach_command(command)
        var admitted: Dictionary = coordinator.accept_command(command)
        if bool(admitted.get("accepted",false)):
            ship.submit_command(command)
            if not _tow_id.is_empty() and float(command.get("reel",0.0)) > 0.0:
                mechanics.reel_tow(_tow_id,-minf(1.0,float(command.reel))*0.8*delta)
        if actor is Node3D:
            actor.global_transform = ship.hull_transform()
            actor.linear_velocity = ship.velocity_at_hull_point(Vector3.ZERO)
            actor.angular_velocity = ship.angular_velocity
    else:
        command["entity_id"] = PLAYER
        var admitted: Dictionary = coordinator.accept_command(command)
        if bool(admitted.get("accepted",false)): actor.submit_input(command)
        if actor is RigidBody3D and navigation_assist: navigation_assist = false
    _witness_progress()
    _publish_presentation(tick)
    var callback_us: float = float(Time.get_ticks_usec() - began)
    control_samples_us.append(callback_us)
    performance_capture.observe_control_callback(callback_us)
    if control_samples_us.size() > 3600: control_samples_us.pop_front()

func inject_input(command: Dictionary) -> void:
    external_control = true
    _input_override = command.duplicate(true)

func _approach_command(command: Dictionary) -> void:
    var anchor: StaticBody3D = exterior_layout.home_anchor if bool(ledger.recover) else exterior_layout.target_anchor
    var guide: Dictionary = mechanics.guidance(ship,anchor,docking_options())
    var local: Vector3 = ship.hull_basis().transposed() * Vector3(guide.suggested_velocity_m_s)
    command["translation"] = (local / maxf(float(ship.model.definition.speed_m_s),0.1)).limit_length(1.0)
    command["assist"] = true
    if float(guide.distance_m) < 0.65 and float(guide.relative_speed_m_s) < 0.6:
        command["translation"] = Vector3.ZERO
        command["brake"] = true
        if float(guide.alignment_rad) < 0.35 and not ship.docked:
            var result: Dictionary = mechanics.request_dock(ship,anchor,docking_options())
            if bool(result.get("accepted",false)):
                if anchor == exterior_layout.target_anchor: ledger["dock"] = true
                _event("guided_dock",result)
                navigation_assist = false
                _message = "Docking clamps secured. Press E for EVA."

func interact() -> Dictionary:
    if not initialized or not is_instance_valid(actor): return {"accepted":false,"reason":"not_initialized"}
    if _pending_board: return {"accepted":false,"reason":"airlock_handoff_pending"}
    if actor is RigidBody2D:
        if actor_position_m().distance_to(interior_layout.hatch_m) > 1.2:
            _message = "Move to the amber shuttle access on the right."
            return {"accepted":false,"reason":"outside_interior_hatch"}
        if not ship.docked or ship.global_position.length() > 2.0 or not ship.occupant_id.is_empty() or actor.has_active_constraints():
            return {"accepted":false,"reason":"airlock_seat_not_ready"}
        _pending_board = true
        _pending_board_generation = ship.generation
        return request_domain("3d",false)
    if not str(actor.session.vehicle_id).is_empty(): return exit_ship()
    if actor.global_position.length() < 2.5 and (bool(ledger.recover) or Input.is_action_pressed("es_brake")):
        return request_domain("2d",true)
    var boarding: Vector3 = ship.hull_point_to_world(ship.model.definition.boarding_point_m)
    if actor.global_position.distance_to(boarding) <= 3.2: return board_ship()
    if actor.global_position.length() < 2.5: return request_domain("2d",true)
    _message = "Approach the vessel's side hatch, or the home airlock."
    return {"accepted":false,"reason":"no_interaction_in_reach"}

func request_domain(destination: String,capture: bool = false) -> Dictionary:
    _request_sequence += 1
    var request: Dictionary = {"request_id":"expedition:%d" % _request_sequence,"entity_id":PLAYER,
        "expected_generation":actor.generation,"source_domain":"2d" if actor is RigidBody2D else "3d",
        "destination_domain":destination,"target_sector_id":INTERIOR if destination == "2d" else EXTERIOR,
        "requested_tick":Engine.get_physics_frames()+1,"capture_policy":"bounded_docking_capture" if capture else "reject",
        "capture_anchor_id":CAPTURE,"capture_max_offset_m":0.25,"capture_max_speed_m_s":3.0,"capture_max_spin_rad_s":2.0}
    var result: Dictionary = coordinator.request_transfer(request)
    if not bool(result.get("accepted",false)):
        _pending_board = false
        _message = "Transfer refused: " + str(result.get("reason","unknown"))
    return result

func board_ship(from_secured_airlock: bool = false) -> Dictionary:
    if not actor is RigidBody3D: return {"accepted":false,"reason":"actor_not_in_exterior"}
    var access: bool = from_secured_airlock and _pending_board and ship.docked and ship.global_position.length() < 2.0 and ship.generation == _pending_board_generation
    if from_secured_airlock and not access: return {"accepted":false,"reason":"airlock_seat_generation_or_berth_changed"}
    var boarding: Vector3 = ship.hull_point_to_world(ship.model.definition.boarding_point_m)
    if not access and actor.global_position.distance_to(boarding) > 3.2: return {"accepted":false,"reason":"vessel_out_of_reach"}
    if actor.has_active_constraints():
        _message = "Release your tether, object and magnetic boots before boarding."
        return {"accepted":false,"reason":"active_equipment_constraint"}
    if actor.has_method("vehicle_admission_status"):
        var geometry_admission: Dictionary = actor.vehicle_admission_status()
        if not bool(geometry_admission.get("accepted",false)):
            _message = "Stand upright and let your suit settle before boarding."
            _event("board",geometry_admission)
            return geometry_admission
    var result: Dictionary = ship.board(PLAYER,ship.generation,actor.snapshot())
    if bool(result.get("accepted",false)):
        if not actor.enter_vehicle(ship.entity_id):
            ship.cancel_boarding(PLAYER,ship.generation)
            return {"accepted":false,"reason":"actor_refused_seat"}
        ledger["board"] = true
        if bool(ledger.recover): ledger["return"] = true
        _camera_reset = true
        _message = "Pilot seated. C releases berth; Shift brakes; N guides approach."
    _event("board",result)
    return result

func exit_ship() -> Dictionary:
    if not actor is RigidBody3D or actor.session.vehicle_id != ship.entity_id or ship.occupant_id != actor.entity_id:
        return {"accepted":false,"reason":"occupancy_mismatch"}
    if ship.linear_velocity.length() > 1.8 or ship.angular_velocity.length() > 0.6:
        _message = "Brake or dock before disembarking."
        return {"accepted":false,"reason":"unsafe_disembark_velocity"}
    var preview: Dictionary = ship.preview_disembark(PLAYER,ship.generation)
    if not bool(preview.get("accepted",false)): return preview
    if not actor.can_exit_vehicle(preview.position_m,preview.linear_velocity_m_s,preview):
        _message = "The exterior hatch is obstructed."
        return {"accepted":false,"reason":"departure_volume_blocked"}
    var result: Dictionary = ship.disembark(PLAYER,ship.generation)
    if bool(result.get("accepted",false)):
        if not actor.exit_vehicle(result.position_m,result.linear_velocity_m_s,result):
            var rollback: Dictionary = ship.cancel_disembark(PLAYER,ship.generation)
            _event("disembark_rollback",rollback)
            return {"accepted":false,"reason":"actor_departure_rejected","rollback":rollback}
        actor.set_gravity(Vector3.ZERO)
        if bool(ledger.dock): ledger["eva"] = true
        _camera_reset = true
        _message = "EVA: B boots, T tether, R retract, G grip the survey core."
    _event("disembark",result)
    return result

func toggle_dock() -> Dictionary:
    if str(actor.session.vehicle_id).is_empty(): return {"accepted":false,"reason":"not_pilot"}
    var result: Dictionary
    if ship.docked:
        result = mechanics.release_dock(ship)
        _message = "Dock released. Flight authority active."
    else:
        var near_home: bool = ship.global_position.distance_to(exterior_layout.home_anchor.global_position) < ship.global_position.distance_to(exterior_layout.target_anchor.global_position)
        result = mechanics.request_dock(ship,exterior_layout.home_anchor if near_home else exterior_layout.target_anchor,docking_options())
        if bool(result.get("accepted",false)) and not near_home: ledger["dock"] = true
        _message = "Dock captured." if bool(result.get("accepted",false)) else "Approach slowly and align with the berth."
    _event("dock",result)
    return result

func toggle_tether() -> Dictionary:
    if not str(actor.session.vehicle_id).is_empty():
        if not _tow_id.is_empty():
            var released: Dictionary = mechanics.release_tow(_tow_id)
            _tow_id = ""
            return released
        var cargo: RigidBody3D = exterior_layout.cargo
        var tow_point: Vector3 = ship.model.definition.tow_point_m
        if cargo.global_position.distance_to(ship.hull_point_to_world(tow_point)) > 10.0: return {"accepted":false,"reason":"cargo_out_of_tow_reach"}
        var result: Dictionary = mechanics.attach_tow(ship,cargo,tow_point,Vector3.ZERO,6.0)
        if bool(result.get("accepted",false)): _tow_id = str(result.tow_id)
        _event("tow",result)
        return result
    if actor.session.tether.active:
        actor.release_tether()
        return {"accepted":true,"reason":"tether_released"}
    var anchor: Node = interior_layout.tether_anchor if actor is RigidBody2D else exterior_layout.tether_anchor
    var anchor_m: Vector3 = Vector3(anchor.global_position.x/64.0,-anchor.global_position.y/64.0,0) if actor is RigidBody2D else anchor.global_position
    var distance: float = actor_position_m().distance_to(anchor_m)
    if distance > 12.0: return {"accepted":false,"reason":"anchor_out_of_reach"}
    var accepted: bool = actor.attach_tether(anchor,Vector3.ZERO,maxf(1.0,distance+0.5))
    var result := {"accepted":accepted,"reason":"tether_attached","length_m":distance+0.5}
    _event("tether",result)
    _message = "Tether attached with slack. Hold R to retract; T releases."
    return result

func toggle_grab() -> Dictionary:
    if not str(actor.session.vehicle_id).is_empty(): return {"accepted":false,"reason":"pilot_cannot_reach_cargo"}
    _has_grab = bool(actor.grip_state().get("active",false))
    if _has_grab:
        actor.release_object()
        _has_grab = false
        return {"accepted":true,"reason":"object_released"}
    var cargo: Node = interior_layout.cargo if actor is RigidBody2D else exterior_layout.cargo
    var accepted: bool = actor.grab_body(cargo)
    _has_grab = accepted
    if accepted and actor is RigidBody3D and bool(ledger.eva): _cargo_grab_start = exterior_layout.cargo.global_position
    var result := {"accepted":accepted,"reason":"object_grabbed" if accepted else "object_out_of_reach"}
    _event("grab",result)
    _message = "Carry the core toward your vessel." if accepted else "Move within arm's reach."
    return result

func interior_gravity_m_s2() -> Vector3:
    var vectors: Array[Vector3] = [Vector3(0,-9.81,0),Vector3(0,-1.62,0),Vector3.ZERO,Vector3(-3,0,0)]
    return vectors[_gravity_index]

func cycle_gravity() -> void:
    if not actor is RigidBody2D:
        _message = "Interior gravity controls apply inside the station."
        return
    _gravity_index = (_gravity_index+1)%4
    var gravity: Vector3 = interior_gravity_m_s2()
    actor.set_gravity(gravity)
    interior_layout.cargo.constant_force = Vector2(gravity.x,-gravity.y) * interior_layout.cargo.mass * 64.0
    _message = ["Standard gravity","Low gravity","Zero gravity","Sideways gravity"][_gravity_index]

func _witness_progress() -> void:
    _has_grab = bool(actor.grip_state().get("active",false))
    if actor is RigidBody2D and actor_position_m().x > 10.0: ledger["interior"] = true
    if ship.global_position.length() > 8.0 and bool(ledger.board): ledger["flight"] = true
    if actor is RigidBody3D and bool(ledger.eva) and (actor.magnetic or actor.session.tether.active): ledger["secure"] = true
    if _has_grab and actor is RigidBody3D and actor_position_m().distance_to(ship.global_position) < 4.0 and exterior_layout.cargo.global_position.distance_to(_cargo_grab_start) > 0.3:
        ledger["recover"] = true

func _process(delta: float) -> void:
    if performance_capture.observe_frame():
        _finish_performance_capture("duration_or_capacity")
    frame_samples_ms.append(delta*1000.0)
    if frame_samples_ms.size() > 3600: frame_samples_ms.pop_front()
    if not is_instance_valid(actor): return
    _update_visibility()
    if actor is RigidBody2D:
        var desired: Vector2 = actor.global_position + Vector2(220,-130)
        camera_2d.global_position = desired if _camera_reset else camera_2d.global_position.lerp(desired,1.0-exp(-delta*8))
    else:
        var seated: bool = not str(actor.session.vehicle_id).is_empty()
        var target: Vector3 = ship.global_position if seated else actor.global_position
        var frame: Basis = ship.hull_basis() if seated else actor.global_basis.orthonormalized()
        var offset: Vector3 = frame * (Vector3(0,4,10) if seated else Vector3(0,1.8,5.2))
        var desired: Vector3 = target + offset
        camera_3d.global_position = desired if _camera_reset else camera_3d.global_position.lerp(desired,1.0-exp(-delta*7))
        camera_3d.look_at(target+frame.y*0.4,frame.y)
    _camera_reset = false
    _draw_cable()
    _hud_accumulator += delta
    if _hud_accumulator > 0.12:
        _hud_accumulator = 0.0
        _refresh_hud()

func _update_visibility() -> void:
    var domain: String = "2d" if actor is RigidBody2D else "3d"
    if domain == _display_domain: return
    _display_domain = domain
    interior.visible = domain == "2d"
    exterior.visible = domain == "3d"
    camera_2d.enabled = domain == "2d"
    camera_3d.current = domain == "3d"
    _camera_reset = true

func _draw_cable() -> void:
    var mesh := _rope_mesh.mesh as ImmediateMesh
    mesh.clear_surfaces()
    if not actor is RigidBody3D: return
    var a := Vector3.ZERO
    var b := Vector3.ZERO
    var length_m: float = 0.0
    var rope: Dictionary = actor.tether_render_state()
    if bool(rope.get("active",false)):
        a = rope.start_m
        b = rope.anchor_m
        length_m = float(rope.rest_length_m)
    elif not _tow_id.is_empty() and mechanics.tows.has(_tow_id):
        var tow: Dictionary = mechanics.tows[_tow_id]
        var cargo: Node3D = tow.cargo.get_ref()
        if not is_instance_valid(cargo): return
        a = ship.hull_point_to_world(tow.ship_anchor)
        b = cargo.to_global(tow.cargo_anchor)
        length_m = float(tow.length_m)
    else: return
    var slack: float = maxf(0,length_m-a.distance_to(b))
    mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,_rope_material)
    for i in range(17):
        var t: float = float(i)/16.0
        mesh.surface_add_vertex(a.lerp(b,t)+camera_3d.global_basis.y*sin(t*PI)*slack*0.25)
    mesh.surface_end()

func actor_position_m() -> Vector3:
    if actor is RigidBody2D: return Vector3(actor.global_position.x/64.0,-actor.global_position.y/64.0,0)
    return actor.global_position

func snapshot_state() -> Dictionary:
    return {"schema_version":1,"actor":coordinator.snapshot(PLAYER),"vehicle":coordinator.snapshot(SHIP_ID),
        "vehicle_telemetry":ship.snapshot(),"progress":ledger.duplicate(true),"events":events.duplicate(true),
        "transfers":coordinator.receipts(),"capture_ledger":coordinator.capture_anchor_ledger(CAPTURE),
        "active_actor_authorities":coordinator.active_authorities(PLAYER),"active_vehicle_authorities":coordinator.active_authorities(SHIP_ID),
        "headless":DisplayServer.get_name()=="headless","hardware_acceptance":false}

func _event(kind: String,data: Dictionary) -> void:
    events.append({"schema_version":1,"tick":Engine.get_physics_frames(),"event_type":kind,"payload":data.duplicate(true)})
    if events.size()>512: events.pop_front()

func _panel() -> PanelContainer:
    var panel := PanelContainer.new()
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.025,0.045,0.065,0.93)
    style.border_color = Color(0.15,0.32,0.38,0.8)
    style.set_border_width_all(1)
    style.content_margin_left=16
    style.content_margin_right=16
    style.content_margin_top=14
    style.content_margin_bottom=14
    panel.add_theme_stylebox_override("panel",style)
    return panel

func _label(text: String,size: int=16) -> Label:
    var label := Label.new()
    label.text=text
    label.add_theme_font_size_override("font_size",size)
    label.add_theme_color_override("font_color",Color(0.73,0.87,0.88))
    return label

func _build_hud() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    var control := Control.new()
    control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    control.mouse_filter=Control.MOUSE_FILTER_IGNORE
    canvas.add_child(control)
    var left := _panel()
    left.position=Vector2(20,20)
    left.custom_minimum_size=Vector2(280,0)
    control.add_child(left)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation",9)
    left.add_child(column)
    column.add_child(_label("ENTROPY STATION",23))
    _header=_label("ORBITAL RECOVERY / PHYSICAL LAB",13)
    column.add_child(_header)
    column.add_child(_label("EXPERIMENTAL / DRAFT / HOLD",12))
    _objective=_label("",15)
    column.add_child(_objective)
    _selector=OptionButton.new()
    for title: String in VESSEL_NAMES: _selector.add_item(title)
    _selector.item_selected.connect(select_vessel)
    column.add_child(_selector)
    _assist_check=CheckButton.new()
    _assist_check.text="Flight assistance [F]"
    _assist_check.button_pressed=pilot_assist
    _assist_check.toggled.connect(func(value: bool): pilot_assist=value; actor.session.translation_assist=value; actor.session.rotation_assist=value)
    column.add_child(_assist_check)
    _gravity_button=Button.new()
    _gravity_button.text="Interior gravity [V]"
    _gravity_button.pressed.connect(cycle_gravity)
    column.add_child(_gravity_button)
    var inversion := CheckButton.new()
    inversion.text="Invert pitch"
    inversion.toggled.connect(func(value: bool): input_bridge.invert_pitch=value)
    column.add_child(inversion)
    column.add_child(_label("Look sensitivity",13))
    var sensitivity := HSlider.new()
    sensitivity.min_value=0.25
    sensitivity.max_value=2.5
    sensitivity.step=0.05
    sensitivity.value=1.0
    sensitivity.value_changed.connect(func(value: float): input_bridge.sensitivity=value)
    column.add_child(sensitivity)
    var help_button := Button.new()
    help_button.text="Controls [F1]"
    help_button.pressed.connect(func(): _help.visible=not _help.visible)
    column.add_child(help_button)
    _capture_button=Button.new()
    _capture_button.text="Capture 60 s [F6]"
    _capture_button.pressed.connect(toggle_performance_capture)
    column.add_child(_capture_button)
    var captures_button:=Button.new()
    captures_button.text="Open captures"
    captures_button.pressed.connect(func():
        DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://physical-captures"))
        OS.shell_open(ProjectSettings.globalize_path("user://physical-captures")))
    column.add_child(captures_button)
    var right := _panel()
    right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    right.position=Vector2(-300,20)
    right.custom_minimum_size=Vector2(280,0)
    control.add_child(right)
    _status=_label("",14)
    right.add_child(_status)
    var bottom := _panel()
    bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    bottom.offset_left=320
    bottom.offset_right=-20
    bottom.offset_top=-82
    bottom.offset_bottom=-20
    control.add_child(bottom)
    _prompt=_label("",16)
    _prompt.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    bottom.add_child(_prompt)
    _help=_panel()
    _help.position=Vector2(320,20)
    _help.visible=false
    control.add_child(_help)
    _help.add_child(_label("CONTROLS\n\nWASD / movement and translation\nSpace / Ctrl / jump, up and down\nArrows / hold RMB / look\nQ / Z / roll     Shift / brake\nF / assistance     E / interact\nC / dock or release     N / approach\nB / boots     T / tether or tow\nR / retract     G / grip cargo\nV / gravity     F5 / restart\nF6 / capture 60 seconds of play\nTab / select controls     Esc / return\n\nCONTROLLER\nLeft/right sticks / move and look\nA / LB / vertical     X / interact\nB / dock     Y / boots     RB / brake\nLT / RT / roll     D-pad / equipment\nB / leave focused controls\n\nRelease equipment before boarding.\nAirlock return requires plane alignment.\nHigh-speed CCD remains unqualified.",15))

func _refresh_hud() -> void:
    if not is_instance_valid(actor) or not is_instance_valid(ship): return
    var labels: Dictionary={"interior":"Traverse concourse","board":"Enter a vessel","flight":"Fly to salvage berth","dock":"Secure docking clamps","eva":"Exit into EVA","secure":"Use boots or tether","recover":"Move the survey core","return":"Return to your vessel"}
    var lines := PackedStringArray()
    for key: String in labels: lines.append(("[x] " if bool(ledger[key]) else "[ ] ")+str(labels[key]))
    _objective.text="\n".join(lines)
    var seated: bool=not str(actor.session.vehicle_id).is_empty()
    var speed: float=ship.linear_velocity.length() if seated else Vector3(actor.snapshot().linear_velocity_m_s[0],actor.snapshot().linear_velocity_m_s[1],actor.snapshot().linear_velocity_m_s[2]).length()
    var domain: String="PLANAR" if actor is RigidBody2D else "VOLUMETRIC"
    _status.text="PHYSICAL STATE\n\n%s / generation %d\nSpeed %.2f m/s\nSuit %s\nShip %.0f kg\nEnergy %.1f MJ\nDock %s\nGuidance %s\nTether %s\n\nFPS %.0f\nF1 controls / F5 reset" % [domain,actor.generation,speed,str(actor.session.mode),ship.mass,ship.model.energy_j/1000000.0,"secured" if ship.docked else "free","on" if navigation_assist else "off","attached" if actor.session.tether.active else "free",Engine.get_frames_per_second()]
    _prompt.text="Controls focused: Esc / controller B returns to movement. Physics and guidance continue." if get_viewport().gui_get_focus_owner()!=null and not external_control else _message
    _assist_check.set_pressed_no_signal(pilot_assist if seated else actor.session.translation_assist)


func _performance_context() -> Dictionary:
    if _capture_build_identity.is_empty():
        var receipt_name: String = "physical-stage.json" if OS.has_feature("editor") else "PROVENANCE.json"
        var provenance_path: String = "res://physical-stage.json" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join("PROVENANCE.json")
        var parsed: Variant = null
        if FileAccess.file_exists(provenance_path):
            parsed = JSON.parse_string(FileAccess.get_file_as_string(provenance_path))
        _capture_build_identity = PERFORMANCE_CAPTURE.declared_build_identity(parsed,receipt_name)
    var viewport_size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
    var window: Window = get_window()
    var display_size: Array = []
    if DisplayServer.get_name() != "headless":
        var pixels: Vector2i = DisplayServer.window_get_size(window.get_window_id())
        display_size = [pixels.x,pixels.y]
    return {"source":_capture_build_identity.get("source",{}).duplicate(true),"build_identity":_capture_build_identity.duplicate(true),
        "vessel_id":str(ship.model.definition.vessel_id) if is_instance_valid(ship) else "",
        "assistance":pilot_assist,"domain":_display_domain,"control_source":"scripted" if external_control else "human_input",
        "actor_mode":str(actor.session.mode) if is_instance_valid(actor) else "",
        "gravity_m_s2":[interior_gravity_m_s2().x,interior_gravity_m_s2().y,interior_gravity_m_s2().z],
        "logical_viewport_size":[viewport_size.x,viewport_size.y],"window_pixels":[window.size.x,window.size.y],
        "display_window_pixels":display_size,"content_scale_mode":window.content_scale_mode,"content_scale_factor":window.content_scale_factor,
        "scaling_3d_scale":get_viewport().scaling_3d_scale,"route_ledger":ledger.duplicate(true)}

func begin_performance_capture(duration_s: float = 60.0) -> Dictionary:
    var result: Dictionary = performance_capture.begin(_performance_context(), duration_s)
    if bool(result.get("accepted", false)):
        _capture_button.text = "Save capture [F6]"
        _message = "Recording normal play for %.0f seconds. F6 saves early." % duration_s
    return result

func toggle_performance_capture() -> void:
    if performance_capture.active:
        _finish_performance_capture("manual")
    else:
        begin_performance_capture()

func _finish_performance_capture(reason: String) -> void:
    last_performance_capture = performance_capture.finish(_performance_context(), reason)
    _capture_button.text = "Capture 60 s [F6]"
    call_deferred("_save_performance_capture")

func _save_performance_capture() -> void:
    last_performance_file = PERFORMANCE_CAPTURE.write_report(last_performance_capture)
    _message = "Capture saved. Use Open captures for the report." if bool(last_performance_file.get("accepted", false)) else "Capture could not be saved: " + str(last_performance_file.get("reason", "unknown"))

func _publish_presentation(tick: int) -> void:
    var position_m: Vector3=actor_position_m()
    var q: Quaternion
    var velocity: Vector3
    var spin: Vector3
    if actor is RigidBody2D:
        q=Quaternion(Vector3(0,0,1),-actor.rotation)
        velocity=Vector3(actor.linear_velocity.x/64.0,-actor.linear_velocity.y/64.0,0)
        spin=Vector3(0,0,-actor.angular_velocity)
    else:
        q=actor.global_basis.orthonormalized().get_rotation_quaternion()
        velocity=actor.linear_velocity
        spin=actor.angular_velocity
    pose_history.observe({"entity_id":PLAYER,"generation":actor.generation,
        "physics_domain":"2d" if actor is RigidBody2D else "3d","sector_id":actor.sector_id,
        "pose_m":{"position_xyz":[position_m.x,position_m.y,position_m.z],"quaternion_xyzw":[q.x,q.y,q.z,q.w]},
        "linear_velocity_m_s":[velocity.x,velocity.y,velocity.z],"angular_velocity_rad_s":[spin.x,spin.y,spin.z]},tick)
    var transform: Transform3D=ship.hull_transform()
    q=transform.basis.get_rotation_quaternion()
    position_m=transform.origin
    velocity=ship.velocity_at_hull_point(Vector3.ZERO)
    spin=ship.angular_velocity
    pose_history.observe({"entity_id":SHIP_ID,"generation":ship.generation,"physics_domain":"3d","sector_id":ship.sector_id,
        "pose_m":{"position_xyz":[position_m.x,position_m.y,position_m.z],"quaternion_xyzw":[q.x,q.y,q.z,q.w]},
        "linear_velocity_m_s":[velocity.x,velocity.y,velocity.z],"angular_velocity_rad_s":[spin.x,spin.y,spin.z]},tick)

func presentation_state(fraction: float) -> Dictionary:
    return {"actor":pose_history.sample(PLAYER,fraction),"vessel_hull":pose_history.sample(SHIP_ID,fraction),
        "presentation_only":true,"authoritative":false}

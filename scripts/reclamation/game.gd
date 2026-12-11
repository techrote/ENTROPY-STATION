extends Node2D
## ES007: one ordinary planar application. Every controllable pose belongs to fleet.
const Fleet = preload("res://scripts/reclamation/actors/actor_fleet.gd")
const Profiles = preload("res://scripts/reclamation/actors/actor_profiles.gd")
const District = preload("res://presentation/reclamation/mooring_district.gd")
const Camera = preload("res://presentation/reclamation/reclamation_camera.gd")
const Habitat = preload("res://scripts/reclamation/habitat_bridge.gd")
const Machinery = preload("res://scripts/reclamation/machinery_authority.gd")
const ActorVisual = preload("res://presentation/reclamation/actor_visual.gd")
const Hud = preload("res://scripts/reclamation/game_hud.gd")
const Save = preload("res://core/persistence/planar_save_store.gd")
const SAVE_PATH: String = "user://es007/mooring-loom.json"
const SETTINGS_PATH: String = "user://es007/settings.json"
const ACTOR_ORDER: Array[String] = ["ship", "drone", "gyro", "buggy"]
const CRADLE: Vector2 = Vector2(166.4,-41.6)
var fleet: Node2D
var district: Node2D
var machinery: Node2D
var camera: Camera2D
var hud: CanvasLayer
var habitat = Habitat.new()
var layout: Dictionary = {}
var settings: Dictionary = {"assistance":"assisted","camera_profile":"flight","camera_zoom":0.62,"camera_follow_speed":3.8,"camera_lookahead_s":0.45,"camera_handoff":"smooth","survival":"standard","quality":"high","frame_cap":"60","family_cameras":{}}
var tick: int = 0
var sequence: int = 0
var revision: int = 0
var save_slot: String = SAVE_PATH
var ready_ok: bool = false
var startup_error: String = ""
var external_control: bool = false
var auto_resume_enabled: bool = true
var startup_resume_receipt: Dictionary = {}
var new_expedition_receipt: Dictionary = {}
var _initial_world: Dictionary = {}
var route_receipts: Array = []
var backend_class: String = ""
var _message: String = "Pilot to the illuminated berth. W thrust, A/D turn, Q/E lateral jets. F1 opens field notes."
var _message_left: float = 11.0
var _ui_clock: float = 0.0
var _elapsed: float = 0.0
var _frame_samples: Array[float] = []
var _tick_samples: int = 0
var _tick_hz: float = 60.0
var _sample_clock: float = 0.0
var _smoke_seconds: float = -1.0
var _report_path: String = ""
var _screenshot_path: String = ""
var _screenshot_done: bool = false
var _capture_after: float = 2.5
var _last_cargo_mass: float = -1.0
var _cargo_sequence: int = 0
var _interaction_cooldown: float = 0.0
var _pressures: Dictionary = {}
var _wall_frame_us: int = 0
var _recent_intervals: Array[float] = []
var _camera_actor_id: String = "ship"
var _neutral_input_required: bool = false
const MOVEMENT_KEYS: Array[Key]=[KEY_W,KEY_A,KEY_S,KEY_D,KEY_Q,KEY_E,KEY_SHIFT,KEY_R,KEY_SPACE]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	backend_class = str(PhysicsServer2D.get_class())
	if not "Rapier" in backend_class:
		_fail_start("Rapier2D is required. The configured physical server is " + backend_class + ". Run the supplied000PLAY launcher with its pinned dependencies.")
		return
	var init: Dictionary = habitat.initialise()
	if not init.ok:
		_fail_start("Infrastructure initialisation failed: " + str(init))
		return
	district = District.new();district.process_mode=Node.PROCESS_MODE_PAUSABLE;add_child(district)
	layout = district.get_layout()
	habitat.set_regions(layout.get("regions",[]))
	var geometry := Node2D.new();geometry.name="PlanarWorldGeometry";geometry.process_mode=Node.PROCESS_MODE_PAUSABLE;add_child(geometry)
	district.build_collision(geometry)
	machinery = Machinery.new();machinery.name="PhysicalMachinery";machinery.process_mode=Node.PROCESS_MODE_PAUSABLE;add_child(machinery)
	init = machinery.initialise(layout)
	if not init.ok:
		_fail_start("Machinery initialisation failed: " + str(init));return
	for id in machinery.machines:
		district.bind_machine(id,machinery.machines[id])
	fleet = Fleet.new();fleet.name="PlanarActorAuthority";fleet.process_mode=Node.PROCESS_MODE_PAUSABLE;add_child(fleet)
	fleet.spawn_actor("ship","spacecraft",Transform2D(0.0,_anchor("ship_spawn")))
	fleet.spawn_actor("drone","drone",Transform2D(0.0,_anchor("ship_spawn")+CRADLE))
	fleet.spawn_actor("gyro","gyrocrate",Transform2D(0.0,_anchor("gyro_spawn")))
	fleet.spawn_actor("buggy","buggy",Transform2D(0.0,_anchor("buggy_spawn")))
	var cradle: Dictionary = fleet.attach_actor("drone","ship",{"parent_anchor_px":CRADLE,"constraint_id":"mooring_loom:drone_cradle"})
	if not cradle.get("accepted",cradle.get("ok",false)):
		_fail_start("Initial physical cradle failed: " + str(cradle));return
	_dress_actors()
	fleet.control_changed.connect(_actor_changed)
	camera = Camera.new();camera.name="SideOnCamera";camera.process_mode=Node.PROCESS_MODE_PAUSABLE;add_child(camera);camera.set_target(fleet.selected_actor());district.set_camera(camera)
	hud = Hud.new();add_child(hud);hud.action_requested.connect(_ui_action)
	_load_settings();_apply_settings()
	_parse_arguments()
	ready_ok = true
	_update_cargo()
	_initial_world=snapshot()
	var existing_save: Dictionary=Save.load_save(save_slot)
	if existing_save.ok:
		revision=int(existing_save.revision)
		if auto_resume_enabled:
			camera.apply_profile({"handoff_mode":"instant"})
			startup_resume_receipt=restore_snapshot(existing_save.payload)
			if startup_resume_receipt.ok:
				_message="Saved expedition resumed. F5 saves; F2 offers configuration or a new expedition with an archive."
				_message_left=14.0
			else:
				_apply_camera()
				_message="Saved expedition rejected: "+str(startup_resume_receipt.get("reason","invalid state"))+". File preserved; F2 → New expedition archives it safely."
				_message_left=30.0
	elif existing_save.reason!="missing_save" and auto_resume_enabled:
		startup_resume_receipt=existing_save
		_message="Saved expedition is incompatible or damaged. Original files are preserved. F2 → New expedition archives them safely."
		_message_left=30.0
	_update_hud()
	print("ES007_READY " + JSON.stringify({"backend":backend_class,"actors":fleet.actors.keys(),"district":"mooring_loom","main_scene":"res://scenes/reclamation/mooring_loom.tscn","physics_domain":"2d","runtime":Engine.get_version_info().string}))

func _dress_actors() -> void:
	for body in fleet.actors.values():
		var skin=ActorVisual.new()
		body.add_child(skin)
		if not skin.configure(body):skin.queue_free()
		elif skin.has_method("set_quality"):skin.set_quality(str(settings.quality))

func _fail_start(reason: String) -> void:
	startup_error=reason;push_error(reason)
	var label:=Label.new();label.text=reason;label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.position=Vector2(80,80);label.size=Vector2(1120,600);label.add_theme_font_size_override("font_size",24);add_child(label)
	if DisplayServer.get_name()=="headless":get_tree().quit(2)

func _anchor(id: String) -> Vector2:
	var at: Array = layout.get("anchors",{}).get(id,[0.0,0.0])
	return Vector2(float(at[0]),float(at[1]))

func _parse_arguments() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--es007-smoke":_smoke_seconds=4.0
		elif arg.begins_with("--es007-seconds="):_smoke_seconds=float(arg.get_slice("=",1))
		elif arg.begins_with("--es007-report="):_report_path=arg.trim_prefix("--es007-report=")
		elif arg.begins_with("--es007-capture-after="):_capture_after=float(arg.get_slice("=",1))
		elif arg.begins_with("--es007-screenshot="):_screenshot_path=arg.trim_prefix("--es007-screenshot=")

func _physics_process(delta: float) -> void:
	if not ready_ok or get_tree().paused:return
	tick+=1;_tick_samples+=1;sequence+=1
	_interaction_cooldown=maxf(0.0,_interaction_cooldown-delta)
	machinery.set_power({"main_gate":habitat.power_fraction("doors"),"salvage_lift":habitat.power_fraction("lift")})
	machinery.advance(delta)
	for id in ["main_gate","service_shutter"]:
		habitat.set_completed_opening(id,float(machinery.observation(id).get("open_fraction",0.0)))
	habitat.advance(delta)
	for id in fleet.actors:
		var body = fleet.actor(id)
		var environment: Dictionary = habitat.environment_at(body.global_position)
		var exposure_scale: float=0.15 if settings.survival=="relaxed" else (1.0 if settings.survival=="survival" else 0.5)
		fleet.set_environment(id,environment.gravity_vector_mps2,float(environment.temperature_k),float(environment.radiation_sv_s)*exposure_scale)
		if settings.survival == "relaxed":
			body.receive_energy(float(body.profile.idle_w)*delta*0.75)
		if str(id)==habitat.charging_actor and body.global_position.distance_to(_anchor("charge"))<150.0 and habitat.power_fraction("charger")>0.95:
			# Fixed charging load is already debited from the real circuit. Accepted
			# battery energy is bounded by delivered power and 85% efficiency.
			body.receive_energy(float(habitat.simulation.machine("charger").delivered_w)*0.85*delta)
	if not external_control:
		_submit_keyboard_control()
	var selected=fleet.selected_actor()
	if selected.global_position.x>3780.0:
		habitat.progress.visited_gallery=true
	if selected.family in ["gyrocrate","buggy"] and selected.global_position.x>4020.0 and selected.linear_velocity.length()>20.0:
		habitat.progress.ground_vehicle_used=true
	if habitat.progress.returned and not fleet.actor("ship").attached and fleet.actor("ship").global_position.x<1400.0:
		habitat.progress.departed=true
	_update_cargo()

func _submit_keyboard_control() -> void:
	if _neutral_input_required:
		var held: bool=false
		for key in MOVEMENT_KEYS:
			if Input.is_physical_key_pressed(key):held=true
		if held:
			fleet.submit_control({"entity_id":fleet.selected_id,"generation":fleet.authority_generation,"sequence":sequence,"move":Vector2.ZERO,"assistance":str(settings.assistance)})
			return
		_neutral_input_required=false
	var move:=Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	var strafe: float=float(Input.is_physical_key_pressed(KEY_E))-float(Input.is_physical_key_pressed(KEY_Q))
	var body=fleet.selected_actor()
	var is_ground: bool=body.family in ["gyrocrate","buggy"]
	fleet.submit_control({"entity_id":fleet.selected_id,"generation":fleet.authority_generation,"sequence":sequence,"move":move,"strafe":strafe,"trim":strafe if is_ground else 0.0,"primary":Input.is_physical_key_pressed(KEY_W) and body.family!="buggy","brake":Input.is_physical_key_pressed(KEY_SHIFT),"recover":Input.is_physical_key_pressed(KEY_R),"charge":Input.is_physical_key_pressed(KEY_W),"hop":is_ground and Input.is_physical_key_pressed(KEY_SPACE),"assistance":str(settings.assistance)})

func _process(delta: float) -> void:
	if not ready_ok:return
	if not get_tree().paused:
		_elapsed+=delta;_ui_clock+=delta;_sample_clock+=delta;_message_left=maxf(0.0,_message_left-delta)
		var now_us: int=Time.get_ticks_usec()
		var interval_ms: float=float(now_us-_wall_frame_us)/1000.0 if _wall_frame_us>0 else delta*1000.0
		_wall_frame_us=now_us
		_frame_samples.append(interval_ms)
		_recent_intervals.append(interval_ms)
		if _recent_intervals.size()>60:_recent_intervals.pop_front()
		if _frame_samples.size()>7200:_frame_samples.pop_front()
		if _sample_clock>=1.0:
			_tick_hz=float(_tick_samples)/_sample_clock;_tick_samples=0;_sample_clock=0.0
	if _ui_clock>=0.1:
		_ui_clock=0.0;_update_hud();_update_presentation();hud.compact_after_intro(_elapsed,fleet.selected_actor().linear_velocity.length()>40.0)
	if not _screenshot_path.is_empty() and _elapsed>_capture_after and not _screenshot_done and DisplayServer.get_name()!="headless":
		_screenshot_done=true
		_save_screenshot.call_deferred()
	if _smoke_seconds>0.0 and _elapsed>=_smoke_seconds:
		_finish_smoke()

func _unhandled_input(event: InputEvent) -> void:
	if not ready_ok:return
	if event is InputEventMouseButton and event.pressed and not get_tree().paused:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			settings.camera_zoom=clampf(float(settings.camera_zoom)+(0.08 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -0.08),0.45,1.8);_apply_camera();return
	if not event is InputEventKey or not event.pressed or event.echo:return
	if get_tree().paused and not event.physical_keycode in [KEY_F1,KEY_F2,KEY_ESCAPE,KEY_F5,KEY_F9]:return
	match event.physical_keycode:
		KEY_F1:_toggle_menu("help")
		KEY_F2:_toggle_menu("settings")
		KEY_ESCAPE:_toggle_menu("help" if hud.help_panel.visible else "settings")
		KEY_F5:request_save()
		KEY_F9:request_load()
		KEY_1:select_actor("ship")
		KEY_2:select_actor("drone")
		KEY_3:select_actor("gyro")
		KEY_4:select_actor("buggy")
		KEY_TAB:select_actor(ACTOR_ORDER[(ACTOR_ORDER.find(str(fleet.selected_id))+1)%ACTOR_ORDER.size()])
		KEY_F:
			if not get_tree().paused:interact()
		KEY_G:
			if not get_tree().paused:deploy_or_recover()
		KEY_X:
			if not get_tree().paused:secure_or_release()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:_on_application_focus_exited()

func _on_application_focus_exited() -> void:
	if not ready_ok or external_control:return
	_neutral_input_required=true
	if not hud.menu_visible():_toggle_menu("settings")
	else:fleet.cancel_controls();sequence=0
	_message="Application paused after focus changed. Release movement keys, then F2 resumes."
	_message_left=14.0
	_update_hud()

func select_actor(id: String) -> Dictionary:
	var result: Dictionary=fleet.select_actor(id)
	_notify_receipt(result,"Control relay transferred. The other actors remain physical.")
	return result

func _actor_changed(id: String, _generation: int) -> void:
	sequence=0
	if is_instance_valid(camera):
		if not settings.has("family_cameras"):settings.family_cameras={}
		settings.family_cameras[_camera_actor_id]={"camera_profile":settings.camera_profile,"camera_zoom":settings.camera_zoom,"camera_follow_speed":settings.camera_follow_speed,"camera_lookahead_s":settings.camera_lookahead_s}
		_camera_actor_id=id
		camera.set_target(fleet.selected_actor())
		if settings.family_cameras.has(id):
			for key in settings.family_cameras[id]:settings[key]=settings.family_cameras[id][key]
		else:
			settings.camera_profile="flight" if fleet.selected_actor().family=="spacecraft" else "exploration"
			settings.camera_zoom=0.62 if fleet.selected_actor().family=="spacecraft" else (1.18 if fleet.selected_actor().family=="drone" else 1.08)
		_apply_camera()

func secure_or_release() -> Dictionary:
	var selected=fleet.selected_actor()
	if selected.entity_id!="ship":
		return _show_failure("Select the spacecraft[1] to operate its berth clamp.")
	var result: Dictionary
	if selected.attached:
		result=fleet.detach_actor("ship")
	else:
		result=fleet.dock_actor("ship","mooring_loom:berth",_anchor("ship_dock"))
		if _ok(result):habitat.progress.secured=true
	_notify_receipt(result,"Berth clamp released." if not selected.attached else "Physical berth clamp engaged. G deploys the Mote drone.")
	_record("dock",result)
	return result

func deploy_or_recover() -> Dictionary:
	var drone=fleet.actor("drone")
	var ship=fleet.actor("ship")
	var result: Dictionary
	if drone.attached:
		if not ship.attached:return _show_failure("Secure the spacecraft on the berth before deploying the drone.")
		result=fleet.detach_actor("drone")
		if _ok(result):
			habitat.progress.deployed=true;fleet.select_actor("drone")
		_notify_receipt(result,"Drone cradle released. Fly to the high service shutter; F operates it.")
	else:
		result=fleet.attach_actor("drone","ship",{"parent_anchor_px":CRADLE,"constraint_id":"mooring_loom:drone_cradle"})
		if _ok(result):
			habitat.progress.returned=bool(habitat.progress.visited_gallery)
			fleet.select_actor("ship")
		_notify_receipt(result,"Drone physically recovered. Select1 and X to release the berth, then depart.")
	_record("deployment",result)
	return result

func nearest_interaction() -> Dictionary:
	var actor=fleet.selected_actor()
	var selected: Dictionary={}
	var best: float=145.0
	for id in ["gate_control","gate_control_inside","service_control","service_control_inside","power","salvage","gravity","charge","lift_lower","lift_upper","lift_car"]:
		if not layout.get("anchors",{}).has(id) and id!="lift_car":continue
		var at: Vector2=machinery.machines.salvage_lift.global_position+Vector2(0,-76) if id=="lift_car" else _anchor(id)
		var distance: float=actor.global_position.distance_to(at)
		if distance<best:
			best=distance;selected={"id":id,"position_px":at,"distance_px":distance}
	return selected

func interact(requested: String="") -> Dictionary:
	if _interaction_cooldown>0.0:return {"ok":false,"reason":"interaction_cooldown"}
	var nearby: Dictionary=nearest_interaction()
	if nearby.is_empty():return _show_failure("Move within reach of an illuminated control or salvage cradle.")
	if not requested.is_empty() and requested!=str(nearby.id):return _show_failure("Requested interaction is not the nearest reachable physical anchor.")
	var id: String=str(nearby.id)
	var result: Dictionary
	match id:
		"gate_control","gate_control_inside":result=machinery.command("main_gate",0.0 if float(machinery.targets.main_gate)>0.5 else 1.0)
		"service_control","service_control_inside":result=machinery.command("service_shutter",0.0 if float(machinery.targets.service_shutter)>0.5 else 1.0)
		"power":result=habitat.restore_power()
		"salvage":
			result=_salvage_transaction()
		"gravity":result=habitat.toggle_gravity()
		"charge":
			habitat.charging_actor=str(fleet.selected_id)
			result={"ok":habitat.power_fraction("charger")>0.95,"reason":"Charging while this actor remains within reach." if habitat.power_fraction("charger")>0.95 else "Restore service power to enable charging."}
		"lift_lower","lift_upper","lift_car":result=machinery.command("salvage_lift",0.0 if float(machinery.targets.salvage_lift)>0.5 else 1.0)
		_:result={"ok":false,"reason":"Unknown interaction."}
	_interaction_cooldown=0.22
	_notify_receipt(result,"Infrastructure command accepted.")
	_record("interaction:"+id,result)
	return result

func _salvage_transaction() -> Dictionary:
	var old: Dictionary=habitat.snapshot()
	var result: Dictionary=habitat.salvage()
	if not result.ok:return result
	var previous_owner: String=habitat.cargo_owner
	habitat.cargo_owner=str(fleet.selected_id)
	var mass_receipt: Dictionary=fleet.set_cargo_mass(habitat.cargo_owner,habitat.inventory.mass_kg(),"inventory:salvage:"+str(tick))
	if not _ok(mass_receipt):
		habitat.restore(old);return {"ok":false,"reason":"Selected actor cannot carry the recovered cargo; transaction rolled back."}
	if previous_owner!=habitat.cargo_owner:
		fleet.set_cargo_mass(previous_owner,0.0,"inventory:release:"+str(tick))
	_last_cargo_mass=habitat.inventory.mass_kg()
	return result

func _update_cargo() -> void:
	var mass_kg: float=habitat.inventory.mass_kg()
	if absf(mass_kg-_last_cargo_mass)<0.00001:return
	_cargo_sequence+=1
	var result: Dictionary=fleet.set_cargo_mass(habitat.cargo_owner,mass_kg,"inventory:sync:"+str(_cargo_sequence)+":"+str(tick))
	if _ok(result):_last_cargo_mass=mass_kg

func _ok(receipt: Dictionary) -> bool:
	return bool(receipt.get("ok",receipt.get("accepted",false)))
func _notify_receipt(receipt: Dictionary, fallback: String) -> void:
	var reason: String=str(receipt.get("reason",receipt.get("status","")))
	var friendly: Dictionary={"dock_requires_actual_support":"Land with the landing gear touching the berth before engaging the clamp.","dock_rotation_too_fast":"Reduce rotation before engaging the berth clamp.","dock_out_of_reach":"Move onto the illuminated berth before engaging the clamp.","dock_speed_too_high":"Slow to below 0.85 m/s before engaging the clamp.","dock_too_fast":"Slow to below 0.85 m/s before engaging the clamp.","dock_attitude_outside_capture":"Settle upright before engaging the berth clamp.","attachment_out_of_reach":"Bring the Mote to the spacecraft's outer cradle, within 0.35 m, then press G.","attachment_relative_speed":"Match the spacecraft's speed and stabilise the drone before recovery."}
	if friendly.has(reason):reason=friendly[reason]
	_message=fallback if reason.is_empty() or _ok(receipt) and not " " in reason else reason
	_message_left=7.0
func _show_failure(reason: String) -> Dictionary:
	_message=reason;_message_left=6.0;return {"ok":false,"reason":reason}
func _record(kind: String, receipt: Dictionary) -> void:
	route_receipts.append({"tick":tick,"kind":kind,"selected_id":fleet.selected_id,"receipt":receipt.duplicate(true)})
	if route_receipts.size()>256:route_receipts.pop_front()

func snapshot() -> Dictionary:
	var authority: Dictionary=habitat.snapshot()
	return {"schema_version":1,"physics_domain":"2d","content_id":Save.CONTENT_ID,"tick":tick,"fleet":fleet.snapshot(),"simulation":authority.simulation,"inventory":authority.inventory,"machinery":machinery.snapshot(),"progress":authority.progress,"settings":settings.duplicate(true),"habitat_metadata":{"sequence":authority.sequence,"gravity_requested":authority.gravity_requested,"cargo_owner":authority.cargo_owner,"charging_actor":authority.charging_actor,"survival_mode":authority.survival_mode,"connection_values":authority.connection_values},"route_receipts":route_receipts.duplicate(true)}

func validate_snapshot(data: Dictionary) -> Dictionary:
	var result: Dictionary=Save.validate_payload(data)
	if not result.ok:return result
	var invalid: String=Fleet.validate_snapshot(data.fleet)
	if not invalid.is_empty():return {"ok":false,"reason":invalid}
	result=machinery.validate_snapshot(data.machinery)
	if not result.ok:return result
	var authority: Dictionary=data.get("habitat_metadata",{}).duplicate(true)
	for key in ["simulation","inventory","progress"]:authority[key]=data[key]
	result=habitat.validate_restore(authority)
	if not result.ok:return result
	for key in settings:
		if key in ["family_cameras","camera_handoff"]:continue
		if not data.settings.has(key):return {"ok":false,"reason":"incomplete settings snapshot"}
	if not str(data.settings.assistance) in ["assisted","damped","drift","vector"] or not str(data.settings.survival) in ["relaxed","standard","survival"] or not str(data.settings.quality) in ["low","medium","high"] or not str(data.settings.frame_cap) in ["60","120","unlimited"]:
		return {"ok":false,"reason":"invalid saved control or quality settings"}
	if not data.settings.get("family_cameras",{}) is Dictionary:
		return {"ok":false,"reason":"invalid saved actor camera profiles"}
	if not str(data.settings.get("camera_handoff","smooth")) in ["smooth","calm","instant"]:
		return {"ok":false,"reason":"invalid saved camera handoff"}
	var owner: String=str(authority.get("cargo_owner",""))
	var charging: String=str(authority.get("charging_actor",""))
	var cargo_total: float=0.0
	var owner_found: bool=false
	var charging_found: bool=charging.is_empty()
	for actor in data.fleet.actors:
		cargo_total+=float(actor.cargo_kg)
		if str(actor.entity_id)==owner:owner_found=true
		elif float(actor.cargo_kg)>0.0001:return {"ok":false,"reason":"physical cargo is assigned outside its inventory owner"}
		if str(actor.entity_id)==charging:charging_found=true
	var resources=Habitat.Resources.new()
	resources.restore(data.inventory)
	if not owner_found or absf(cargo_total-resources.mass_kg())>0.001:return {"ok":false,"reason":"inventory mass does not reconcile with physical cargo"}
	if not charging_found:return {"ok":false,"reason":"charging actor identity is absent from fleet"}
	for id in ["main_gate","service_shutter"]:
		if absf(float(data.simulation.connections[id].open_fraction)-float(data.machinery.machines[id].open_fraction))>0.0001:return {"ok":false,"reason":"pressure aperture and completed machinery disagree"}
	return {"ok":true}

func restore_snapshot(data: Dictionary) -> Dictionary:
	var validation: Dictionary=validate_snapshot(data)
	if not validation.ok:return validation
	# All authorities preflight before the first mutation. Installation only
	# reconstructs this validated completed snapshot; old input leases expire.
	var authority: Dictionary=data.habitat_metadata.duplicate(true)
	for key in ["simulation","inventory","progress"]:authority[key]=data[key]
	var result: Dictionary=fleet.restore(data.fleet)
	if not _ok(result):return result
	machinery.restore(data.machinery);habitat.restore(authority)
	_dress_actors()
	settings=data.settings.duplicate(true);settings.family_cameras=settings.get("family_cameras",{});settings.camera_handoff=settings.get("camera_handoff","smooth");tick=int(data.tick);sequence=0;_camera_actor_id=str(fleet.selected_id)
	route_receipts=data.get("route_receipts",[]).duplicate(true)
	_last_cargo_mass=habitat.inventory.mass_kg()
	# Restoring completed authority establishes a fresh presentation baseline;
	# an old paid repair must not emit new restoration sparks after F9/resume.
	district.reset_transients(1 if habitat.inventory.transactions.has("mooring_loom:generator_fuse") else 0)
	camera.set_target(fleet.selected_actor());_apply_settings();_update_presentation()
	return {"ok":true,"reason":"Completed planar world restored. Control lease renewed."}

func request_save() -> Dictionary:
	var data: Dictionary=snapshot()
	var checked: Dictionary=validate_snapshot(data)
	if not checked.ok:
		_notify_receipt(checked,"Save rejected.");return checked
	var result: Dictionary=Save.save(save_slot,data,revision)
	if result.ok:revision=int(result.revision)
	_notify_receipt(result,"Expedition saved with all actors, attachments and machinery.")
	_record("save",result);return result

func request_load() -> Dictionary:
	var loaded: Dictionary=Save.load_save(save_slot)
	if not loaded.ok:
		_notify_receipt(loaded,"Load rejected; existing game preserved.");return loaded
	var result: Dictionary=restore_snapshot(loaded.payload)
	if result.ok:revision=int(loaded.revision)
	_notify_receipt(result,"Expedition resumed.");_record("load",result);return result

func request_new_expedition() -> Dictionary:
	# Deliberate owner reset: archive completed authority and raw previous files.
	var current: Dictionary=snapshot()
	var checked: Dictionary=validate_snapshot(current)
	if not checked.ok:return _new_expedition_result(checked)
	var fresh: Dictionary=_initial_world.duplicate(true)
	fresh.settings=settings.duplicate(true)
	fresh.habitat_metadata.survival_mode=settings.survival
	checked=validate_snapshot(fresh)
	if not checked.ok:return _new_expedition_result(checked)
	var existing: Dictionary=Save.load_save(save_slot)
	if existing.ok and int(existing.revision)!=revision:
		return _new_expedition_result({"ok":false,"reason":"Saved expedition changed elsewhere. Load it before starting a new expedition.","expected_revision":revision,"actual_revision":existing.revision})
	var archive: String=save_slot.get_base_dir().path_join("archives").path_join("expedition-%d-%d"%[int(Time.get_unix_time_from_system()),Time.get_ticks_usec()])
	var saved_current: Dictionary=Save.save(archive.path_join("completed-world.json"),current,0)
	if not saved_current.ok:return _new_expedition_result(saved_current)
	var moved: Array=[]
	for suffix in ["",".previous",".pending",".previous.pending"]:
		var source: String=save_slot+suffix
		if not FileAccess.file_exists(source):continue
		var target: String=archive.path_join("previous-slot.json"+suffix)
		var digest: String=FileAccess.get_sha256(source)
		var error: Error=DirAccess.rename_absolute(source,target)
		if error!=OK:
			_rollback_archive(moved)
			return _new_expedition_result({"ok":false,"reason":"Archive move failed; existing expedition retained.","error":error,"archive_directory":archive})
		moved.append({"source":source,"archive":target,"sha256":digest})
		if FileAccess.get_sha256(target)!=digest:
			_rollback_archive(moved)
			return _new_expedition_result({"ok":false,"reason":"Archive byte verification failed; reset refused.","archive_directory":archive})
	var committed: Dictionary=Save.save(save_slot,fresh,0)
	if not committed.ok:
		_preserve_failed_new_slot(archive)
		_rollback_archive(moved)
		return _new_expedition_result(committed)
	camera.apply_profile({"handoff_mode":"instant"})
	var restored: Dictionary=restore_snapshot(fresh)
	if not restored.ok:
		_preserve_failed_new_slot(archive)
		_rollback_archive(moved)
		restore_snapshot(current)
		return _new_expedition_result(restored)
	revision=int(committed.revision)
	startup_resume_receipt={"ok":true,"reason":"explicit_new_expedition"}
	return _new_expedition_result({"ok":true,"reason":"New expedition started. Previous saved files and the completed world are archived.","archive_directory":archive,"archived_files":moved,"completed_world_path":archive.path_join("completed-world.json"),"revision":revision})

func _rollback_archive(moved: Array) -> void:
	for index in range(moved.size()-1,-1,-1):
		var row: Dictionary=moved[index]
		if FileAccess.file_exists(row.archive):DirAccess.rename_absolute(row.archive,row.source)

func _preserve_failed_new_slot(archive: String) -> void:
	for suffix in ["",".previous",".pending",".previous.pending"]:
		if FileAccess.file_exists(save_slot+suffix):DirAccess.rename_absolute(save_slot+suffix,archive.path_join("failed-new-slot.json"+suffix))

func _new_expedition_result(receipt: Dictionary) -> Dictionary:
	new_expedition_receipt=receipt.duplicate(true)
	_notify_receipt(receipt,str(receipt.get("reason","New expedition request completed.")))
	_record("new_expedition",receipt)
	return receipt


func _ui_action(action: String, payload: Variant) -> void:
	match action:
		"help","settings":_toggle_menu(action)
		"save":request_save()
		"load":request_load()
		"new_expedition":request_new_expedition()
		"setting":
			settings[str(payload.key)]=payload.value
			if str(payload.key)=="camera_profile":
				camera.set_profile(str(payload.value));settings.camera_zoom=float(camera.profile.zoom);settings.camera_follow_speed=float(camera.profile.response);settings.camera_lookahead_s=float(camera.profile.lookahead_seconds)
			_apply_settings();_write_settings()

func _toggle_menu(kind: String) -> void:
	if kind=="help":hud.toggle_help()
	else:hud.toggle_settings()
	get_tree().paused=hud.menu_visible()
	_neutral_input_required=true
	fleet.cancel_controls();sequence=0

func _apply_camera() -> void:
	settings.camera_zoom=clampf(float(settings.camera_zoom),0.45,1.8)
	settings.camera_follow_speed=clampf(float(settings.camera_follow_speed),2.0,12.0)
	settings.camera_lookahead_s=clampf(float(settings.camera_lookahead_s),0.0,0.8)
	camera.set_profile(str(settings.camera_profile))
	camera.apply_profile({"zoom":float(settings.camera_zoom),"response":float(settings.camera_follow_speed),"lookahead_seconds":float(settings.camera_lookahead_s),"handoff_mode":str(settings.camera_handoff)})
	if is_instance_valid(hud):hud.sync_settings(settings)
func _apply_settings() -> void:
	_apply_camera();habitat.survival_mode=str(settings.survival)
	district.set_quality(str(settings.quality))
	Engine.max_fps=0 if settings.frame_cap=="unlimited" else int(settings.frame_cap)
	for body in fleet.actors.values():
		body.assistance=str(settings.assistance)
		for skin in body.get_children():
			if skin.has_method("set_quality"):skin.set_quality(str(settings.quality))
	if is_instance_valid(hud):hud.sync_settings(settings)
func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):return
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if parsed is Dictionary:
		for key in settings:
			if parsed.has(key) and typeof(parsed[key])==typeof(settings[key]):settings[key]=parsed[key]
		if settings.family_cameras.has("ship"):
			for key in settings.family_cameras.ship:settings[key]=settings.family_cameras.ship[key]
		else:
			settings.camera_profile="flight";settings.camera_zoom=0.62
func _write_settings() -> void:
	settings.family_cameras[_camera_actor_id]={"camera_profile":settings.camera_profile,"camera_zoom":settings.camera_zoom,"camera_follow_speed":settings.camera_follow_speed,"camera_lookahead_s":settings.camera_lookahead_s}
	DirAccess.make_dir_recursive_absolute("user://es007")
	var file:=FileAccess.open(SETTINGS_PATH,FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(settings,"\t"));file.close()

func _update_presentation() -> void:
	var room: Dictionary=habitat.simulation.compartment("gallery")
	var connections: Dictionary={}
	for id in ["main_gate","service_shutter"]:
		var completed: Dictionary=habitat.simulation.state.connections[id]
		connections[id]={"signed_flow_mol_s":float(completed.last_flow_mol_s),"pressure_delta_pa":float(room.pressure_pa),"open_fraction":float(completed.open_fraction),"physical_aperture":machinery.observation(id)}
	# Presentation observes accepted completed state; it owns no opening or power.
	district.apply_environment_state({"pressure_pa":float(room.pressure_pa),"power_fraction":habitat.power_fraction("lighting"),"gravity_mps2":3.2*habitat.power_fraction("gravity"),"gravity_power_fraction":habitat.power_fraction("gravity"),"salvage_collected":habitat.progress.salvage_collected,"light_level":1.0,"connections":connections,"infrastructure_generation":habitat.simulation.state.generation,"restoration_serial":1 if habitat.inventory.transactions.has("mooring_loom:generator_fuse") and habitat.power_fraction("lighting")>0.95 else 0,"generator":habitat.simulation.machine("generator").duplicate(true)})

func _objective() -> String:
	var p: Dictionary=habitat.progress
	if p.departed:return "Foothold established. Your recovered memory and the living district remain persistent."
	if p.returned:return "Drone recovered. Select1, X to release the berth, then fly out to the left."
	if p.salvage_collected and p.ground_vehicle_used:return "Return the Mote to the spacecraft cradle and G to recover."
	if p.power_restored:
		return "Drive the parked Rook [4] through the powered gate to clear the lane, then explore with the Tumbler [3]. The upper archive holds salvage."
	if p.deployed:return "Use the drone service shutter above the main gate. Find and repair the gallery generator[F]."
	if p.secured:return "Spacecraft secured. G releases the drone; 1–4 selects physical actors."
	return "Approach the illuminated berth. Land gently, then X to secure."

func _update_hud() -> void:
	var body=fleet.selected_actor();var obs: Dictionary=body.observation();var env: Dictionary=habitat.environment_at(body.global_position)
	var near: Dictionary=nearest_interaction()
	var interaction: String="F: "+str(near.id).replace("_"," ").capitalize() if not near.is_empty() else "Relay linked · select 1 Kestrel, 2 Mote, 3 Tumbler, 4 Rook"
	if body.entity_id=="gyro" and body.global_position.x<3500.0 and fleet.actor("buggy").global_position.x<3650.0:
		interaction="ROOK BLOCKS THE LANE · select 4 and drive it through the powered gate first"
	if body.attached:
		interaction="BERTH CLAMP ENGAGED · X releases the spacecraft" if body.entity_id=="ship" else ("STOWED IN CRADLE · G deploys the Mote" if fleet.actor("ship").attached else "STOWED IN CRADLE · land and secure the spacecraft first")
	elif body.entity_id=="ship" and body.global_position.distance_to(_anchor("ship_dock"))<260.0:
		interaction="Dock: %s · %.2f m/s · %.0f° tilt · X secure"%["contact" if body.grounded else "landing gear clear",body.linear_velocity.length()/64.0,absf(rad_to_deg(wrapf(body.rotation,-PI,PI)))]
	if bool(machinery.observation("salvage_lift").get("blocked",false)):
		interaction+="  ·  LIFT STOPPED: clear below the platform or pressF to reverse"
	if _neutral_input_required and not get_tree().paused:interaction="RELEASE MOVEMENT KEYS TO REARM CONTROLS · momentum is preserved"
	var controls: String="W thrust · A/D turn · Q/E lateral · R upright · Shift brake · X secure · G deploy/recover · F interact · 1–4 actors · F1 help · F2 settings · F5 save · F9 load"
	if body.family=="gyrocrate":controls="A/D roll · W charge flywheel · Space hop · R self-right · Shift brake · F interact · 1–4 actors · F1 help · F2 settings · F5 save · F9 load"
	elif body.family=="buggy":controls="A/D drive · Q/E air lean · Space hop · Shift wheel brake · F interact · 1–4 actors · F1 help · F2 settings · F5 save · F9 load"
	var interval_ms: float=0.0
	for frame_ms in _recent_intervals:interval_ms+=frame_ms
	interval_ms/=maxi(1,_recent_intervals.size())
	var shown_fps: float=1000.0/maxf(0.01,interval_ms)
	var energy_text: String=str(roundi(float(obs.energy_fraction)*100.0))+"%"
	var hull_text: String=str(roundi(float(obs.integrity)*100.0))+"%"
	var telemetry: String="Energy "+energy_text+"  ·  Hull "+hull_text+"  ·  %.1f m/s\nMass %.1f kg  ·  %s  ·  %s"%[body.linear_velocity.length()/64.0,float(obs.mass_kg),"CONTACT" if obs.grounded else "FREE",str(settings.assistance).to_upper()]
	hud.update_state({"navigation":_navigation_hint(),"actor":str(obs.name).to_upper(),"telemetry":telemetry,"environment":"%s  ·  %.1f kPa  ·  %.0f K\nGravity %.1f m/s²  ·  Cargo %.1f kg"%[str(env.compartment_id).to_upper(),float(env.pressure_pa)/1000.0,float(env.temperature_k),float(env.gravity_mps2),habitat.inventory.mass_kg()],"objective":_objective(),"metrics":"%d FPS · %.2f ms/frame · %.1f Hz physics"%[shown_fps,interval_ms,_tick_hz],"interaction":interaction,"message":_message if _message_left>0.0 else "","controls":controls})


func _navigation_hint() -> String:
	var target_id: String="ship_dock"
	var label: String="BERTH"
	var p: Dictionary=habitat.progress
	if p.secured and not p.deployed:
		return "BERTH SECURED  ·  G deploys the Mote"
	if p.deployed and not p.power_restored:
		target_id="service_control" if fleet.selected_actor().global_position.x<3740.0 else "power"
		label="SERVICE SHUTTER" if target_id=="service_control" else "SERVICE GENERATOR"
	elif p.power_restored and not p.salvage_collected:
		target_id="salvage";label="ARCHIVE CRADLE"
	elif p.salvage_collected and not p.returned:
		target_id="ship_dock";label="SPACECRAFT CRADLE"
	elif p.returned:
		target_id="departure";label="DEPARTURE"
	var vector: Vector2=_anchor(target_id)-fleet.selected_actor().global_position
	var arrows: Array[String]=["→","↘","↓","↙","←","↖","↑","↗"]
	var direction:int=posmod(int(round(vector.angle()/(PI/4.0))),8)
	var vertical: String="  ·  %.1f m %s"%[absf(vector.y)/64.0,"below" if vector.y>0.0 else "above"] if absf(vector.y)>96.0 else ""
	return "%s  %s  %.1f m"%[label,arrows[direction],vector.length()/64.0]+vertical

func diagnostics() -> Dictionary:
	var samples: Array=_frame_samples.duplicate();samples.sort()
	var n:int=samples.size()
	return {"schema_version":1,"source":"ES007 cumulative application","ready":ready_ok,"startup_error":startup_error,"physics_backend":backend_class,"engine":Engine.get_version_info().string,"physics_domain":"2d","physics_tick_hz":_tick_hz,"completed_ticks":tick,"render_frames":n,"frame_p50_ms":samples[int(n*0.5)] if n>0 else 0.0,"frame_p95_ms":samples[mini(n-1,int(n*0.95))] if n>0 else 0.0,"frame_p99_ms":samples[mini(n-1,int(n*0.99))] if n>0 else 0.0,"display_server":DisplayServer.get_name(),"resolution":[get_viewport_rect().size.x,get_viewport_rect().size.y],"renderer":RenderingServer.get_current_rendering_method(),"configured_native_workers":ProjectSettings.get_setting("physics/rapier/solver/num_threads"),"timing_mode":"accelerated_fixed_fps" if "--fixed-fps" in OS.get_cmdline_args() else "wall_clock","renderer_device":RenderingServer.get_video_adapter_name(),"hardware_acceptance":false,"actor_count":fleet.actors.size(),"selected_id":fleet.selected_id,"attachments":fleet.attachments.size(),"machinery":machinery.snapshot(),"progress":habitat.progress.duplicate(true),"inventory":habitat.inventory.items.duplicate(true),"gas_balance":habitat.simulation.balance(),"disposition":"EXPERIMENTAL_DRAFT_HOLD"}

func _save_screenshot() -> void:
	await RenderingServer.frame_post_draw
	var image:=get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_screenshot_path.get_base_dir())
	var result: Error=image.save_png(_screenshot_path)
	print("ES007_SCREENSHOT "+JSON.stringify({"path":_screenshot_path,"error":result,"size":[image.get_width(),image.get_height()]}))

func _finish_smoke() -> void:
	_smoke_seconds=-1.0
	var report: Dictionary=diagnostics()
	if not _report_path.is_empty():
		DirAccess.make_dir_recursive_absolute(_report_path.get_base_dir())
		var file:=FileAccess.open(_report_path,FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(report,"\t"));file.close()
	print("ES007_SMOKE "+JSON.stringify(report))
	get_tree().quit(0 if ready_ok and tick>60 and fleet.actors.size()==4 else 3)

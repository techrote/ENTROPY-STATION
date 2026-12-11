extends Node2D
## ES007: one ordinary planar application. Every controllable pose belongs to fleet.
const Fleet = preload("res://scripts/reclamation/actors/actor_fleet.gd")
const Profiles = preload("res://scripts/reclamation/actors/actor_profiles.gd")
const District = preload("res://presentation/reclamation/mooring_district.gd")
const Camera = preload("res://presentation/reclamation/reclamation_camera.gd")
const Habitat = preload("res://scripts/reclamation/habitat_bridge.gd")
const Machinery = preload("res://scripts/reclamation/machinery_authority.gd")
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
var settings: Dictionary = {"assistance":"assisted","camera_profile":"flight","camera_zoom":0.62,"camera_follow_speed":3.8,"camera_lookahead_s":0.45,"survival":"standard","quality":"high","frame_cap":"60"}
var tick: int = 0
var sequence: int = 0
var revision: int = 0
var ready_ok: bool = false
var startup_error: String = ""
var external_control: bool = false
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
var _last_cargo_mass: float = -1.0
var _cargo_sequence: int = 0
var _interaction_cooldown: float = 0.0
var _pressures: Dictionary = {}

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
	fleet.control_changed.connect(_actor_changed)
	camera = Camera.new();camera.name="SideOnCamera";camera.process_mode=Node.PROCESS_MODE_PAUSABLE;add_child(camera);camera.set_target(fleet.selected_actor());district.set_camera(camera)
	hud = Hud.new();add_child(hud);hud.action_requested.connect(_ui_action)
	_load_settings();_apply_settings()
	_parse_arguments()
	ready_ok = true
	_update_cargo()
	_update_hud()
	print("ES007_READY " + JSON.stringify({"backend":backend_class,"actors":fleet.actors.keys(),"district":"mooring_loom","main_scene":"res://scenes/reclamation/mooring_loom.tscn","physics_domain":"2d","runtime":Engine.get_version_info().string}))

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
		fleet.set_environment(id,Vector2(0.0,-float(environment.gravity_mps2)),float(environment.temperature_k),float(environment.radiation_sv_s)*0.5)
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
	var move:=Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	var strafe: float=float(Input.is_physical_key_pressed(KEY_E))-float(Input.is_physical_key_pressed(KEY_Q))
	var body=fleet.selected_actor()
	var is_ground: bool=body.family in ["gyrocrate","buggy"]
	fleet.submit_control({"entity_id":fleet.selected_id,"generation":fleet.authority_generation,"sequence":sequence,"move":move,"strafe":strafe,"trim":strafe,"primary":Input.is_physical_key_pressed(KEY_W),"brake":Input.is_physical_key_pressed(KEY_SHIFT),"recover":Input.is_physical_key_pressed(KEY_R),"charge":Input.is_physical_key_pressed(KEY_W),"hop":is_ground and Input.is_physical_key_pressed(KEY_SPACE),"assistance":str(settings.assistance)})

func _process(delta: float) -> void:
	if not ready_ok:return
	if not get_tree().paused:
		_elapsed+=delta;_ui_clock+=delta;_sample_clock+=delta;_message_left=maxf(0.0,_message_left-delta)
		_frame_samples.append(delta*1000.0)
		if _frame_samples.size()>7200:_frame_samples.pop_front()
		if _sample_clock>=1.0:
			_tick_hz=float(_tick_samples)/_sample_clock;_tick_samples=0;_sample_clock=0.0
	if _ui_clock>=0.1:
		_ui_clock=0.0;_update_hud();_update_presentation()
	if not _screenshot_path.is_empty() and _elapsed>2.5 and not _screenshot_done and DisplayServer.get_name()!="headless":
		_screenshot_done=true
		_save_screenshot.call_deferred()
	if _smoke_seconds>0.0 and _elapsed>=_smoke_seconds:
		_finish_smoke()

func _unhandled_input(event: InputEvent) -> void:
	if not ready_ok:return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			settings.camera_zoom=clampf(float(settings.camera_zoom)+(0.08 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -0.08),0.45,1.8);_apply_camera();return
	if not event is InputEventKey or not event.pressed or event.echo:return
	match event.physical_keycode:
		KEY_F1:_toggle_menu("help")
		KEY_F2,KEY_ESCAPE:_toggle_menu("settings")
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

func select_actor(id: String) -> Dictionary:
	var result: Dictionary=fleet.select_actor(id)
	_notify_receipt(result,"Control relay transferred. The other actors remain physical.")
	return result

func _actor_changed(_id: String, _generation: int) -> void:
	sequence=0
	if is_instance_valid(camera):
		camera.set_target(fleet.selected_actor())
		if fleet.selected_actor().family=="spacecraft":
			settings.camera_profile="flight";settings.camera_zoom=0.62
		else:
			settings.camera_profile="exploration";settings.camera_zoom=1.18 if fleet.selected_actor().family=="drone" else 1.08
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
	for id in ["gate_control","gate_control_inside","service_control","service_control_inside","power","salvage","gravity","charge","lift_lower","lift_upper"]:
		if not layout.get("anchors",{}).has(id):continue
		var distance: float=actor.global_position.distance_to(_anchor(id))
		if distance<best:
			best=distance;selected={"id":id,"position_px":_anchor(id),"distance_px":distance}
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
		"lift_lower","lift_upper":result=machinery.command("salvage_lift",0.0 if float(machinery.targets.salvage_lift)>0.5 else 1.0)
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
	_message=fallback if reason.is_empty() or _ok(receipt) and not " " in reason else reason
	_message_left=7.0
func _show_failure(reason: String) -> Dictionary:
	_message=reason;_message_left=6.0;return {"ok":false,"reason":reason}
func _record(kind: String, receipt: Dictionary) -> void:
	route_receipts.append({"tick":tick,"kind":kind,"selected_id":fleet.selected_id,"receipt":receipt.duplicate(true)})
	if route_receipts.size()>256:route_receipts.pop_front()

func snapshot() -> Dictionary:
	var authority: Dictionary=habitat.snapshot()
	return {"schema_version":1,"physics_domain":"2d","content_id":Save.CONTENT_ID,"tick":tick,"fleet":fleet.snapshot(),"simulation":authority.simulation,"inventory":authority.inventory,"machinery":machinery.snapshot(),"progress":authority.progress,"settings":settings.duplicate(true),"habitat_metadata":{"sequence":authority.sequence,"gravity_requested":authority.gravity_requested,"cargo_owner":authority.cargo_owner,"survival_mode":authority.survival_mode,"connection_values":authority.connection_values},"route_receipts":route_receipts.duplicate(true)}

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
		if not data.settings.has(key):return {"ok":false,"reason":"incomplete settings snapshot"}
	var owner: String=str(authority.get("cargo_owner",""))
	var cargo_total: float=0.0
	var owner_found: bool=false
	for actor in data.fleet.actors:
		cargo_total+=float(actor.cargo_kg)
		if str(actor.entity_id)==owner:owner_found=true
	var resources=habitat.inventory.get_script().new()
	resources.restore(data.inventory)
	if not owner_found or absf(cargo_total-resources.mass_kg())>0.001:return {"ok":false,"reason":"inventory mass does not reconcile with physical cargo"}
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
	settings=data.settings.duplicate(true);tick=int(data.tick);sequence=0
	route_receipts=data.get("route_receipts",[]).duplicate(true)
	_last_cargo_mass=habitat.inventory.mass_kg()
	camera.set_target(fleet.selected_actor());_apply_settings();_update_presentation()
	return {"ok":true,"reason":"Completed planar world restored. Control lease renewed."}

func request_save() -> Dictionary:
	var data: Dictionary=snapshot()
	var checked: Dictionary=validate_snapshot(data)
	if not checked.ok:
		_notify_receipt(checked,"Save rejected.");return checked
	var result: Dictionary=Save.save(SAVE_PATH,data,revision)
	if result.ok:revision=int(result.revision)
	_notify_receipt(result,"Expedition saved with all actors, attachments and machinery.")
	_record("save",result);return result

func request_load() -> Dictionary:
	var loaded: Dictionary=Save.load_save(SAVE_PATH)
	if not loaded.ok:
		_notify_receipt(loaded,"Load rejected; existing game preserved.");return loaded
	var result: Dictionary=restore_snapshot(loaded.payload)
	if result.ok:revision=int(loaded.revision)
	_notify_receipt(result,"Expedition resumed.");_record("load",result);return result

func _ui_action(action: String, payload: Variant) -> void:
	match action:
		"help","settings":_toggle_menu(action)
		"save":request_save()
		"load":request_load()
		"setting":
			settings[str(payload.key)]=payload.value
			if str(payload.key)=="camera_profile":
				camera.set_profile(str(payload.value));settings.camera_zoom=float(camera.profile.zoom)
			_apply_settings();_write_settings()

func _toggle_menu(kind: String) -> void:
	if kind=="help":hud.toggle_help()
	else:hud.toggle_settings()
	get_tree().paused=hud.menu_visible()
	fleet.cancel_controls();sequence=0

func _apply_camera() -> void:
	camera.set_profile(str(settings.camera_profile))
	camera.apply_profile({"zoom":float(settings.camera_zoom),"response":float(settings.camera_follow_speed),"lookahead_seconds":float(settings.camera_lookahead_s)})
	if is_instance_valid(hud):hud.sync_settings(settings)
func _apply_settings() -> void:
	_apply_camera();habitat.survival_mode=str(settings.survival)
	district.set_quality(str(settings.quality))
	Engine.max_fps=0 if settings.frame_cap=="unlimited" else int(settings.frame_cap)
	for body in fleet.actors.values():body.assistance=str(settings.assistance)
	if is_instance_valid(hud):hud.sync_settings(settings)
func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):return
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if parsed is Dictionary:
		for key in settings:
			if parsed.has(key) and typeof(parsed[key])==typeof(settings[key]):settings[key]=parsed[key]
func _write_settings() -> void:
	DirAccess.make_dir_recursive_absolute("user://es007")
	var file:=FileAccess.open(SETTINGS_PATH,FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(settings,"\t"));file.close()

func _update_presentation() -> void:
	var room: Dictionary=habitat.simulation.compartment("gallery")
	district.apply_environment_state({"pressure_pa":float(room.pressure_pa),"power_fraction":habitat.power_fraction("lighting"),"gravity_mps2":3.2*habitat.power_fraction("gravity"),"salvage_collected":habitat.progress.salvage_collected,"light_level":1.0})

func _objective() -> String:
	var p: Dictionary=habitat.progress
	if p.departed:return "Foothold established. Your recovered memory and the living district remain persistent."
	if p.returned:return "Drone recovered. Select1, X to release the berth, then fly out to the left."
	if p.salvage_collected and p.ground_vehicle_used:return "Return the Mote to the spacecraft cradle and G to recover."
	if p.power_restored:
		return "Drive a rolling or wheeled actor through the gallery. Explore the upper archive and recover salvage."
	if p.deployed:return "Use the drone service shutter above the main gate. Find and repair the gallery generator[F]."
	if p.secured:return "Spacecraft secured. G releases the drone; 1–4 selects physical actors."
	return "Approach the illuminated berth. Land gently, then X to secure."

func _update_hud() -> void:
	var body=fleet.selected_actor();var obs: Dictionary=body.observation();var env: Dictionary=habitat.environment_at(body.global_position)
	var near: Dictionary=nearest_interaction()
	var interaction: String="F: "+str(near.id).replace("_"," ").capitalize() if not near.is_empty() else "Remote relay · all four actors share this physical district"
	var controls: String="W thrust · A/D turn · Q/E lateral · Shift brake · X secure · G deploy/recover · F interact · 1–4 actors · F1 help · F2 settings · F5 save · F9 load"
	if body.family=="gyrocrate":controls="A/D roll · W charge flywheel · Space hop · R self-right · Shift brake · F interact · 1–4 actors · F1 help · F2 settings · F5 save · F9 load"
	elif body.family=="buggy":controls="A/D drive · Q/E air lean · Space hop · Shift wheel brake · F interact · 1–4 actors · F1 help · F2 settings · F5 save · F9 load"
	hud.update_state({"actor":str(obs.name).to_upper(),"telemetry":"Energy %3.0f%%  ·  Hull %3.0f%%  ·  %.1f m/s\nMass %.1f kg  ·  %s  ·  %s"%[float(obs.energy_fraction)*100.0,float(obs.integrity)*100.0,body.linear_velocity.length()/64.0,float(obs.mass_kg),"CONTACT" if obs.grounded else "FREE",str(settings.assistance).to_upper()],"environment":"%s  ·  %.1f kPa  ·  %.0f K\nGravity %.1f m/s²  ·  Cargo %.1f kg"%[str(env.compartment_id).to_upper(),float(env.pressure_pa)/1000.0,float(env.temperature_k),float(env.gravity_mps2),habitat.inventory.mass_kg()],"objective":_objective(),"metrics":"%d FPS · %.2f ms · physics %.1f Hz"%[Engine.get_frames_per_second(),Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,_tick_hz],"interaction":interaction,"message":_message if _message_left>0.0 else "","controls":controls})

func diagnostics() -> Dictionary:
	var samples: Array=_frame_samples.duplicate();samples.sort()
	var n:int=samples.size()
	return {"schema_version":1,"source":"ES007 cumulative application","ready":ready_ok,"startup_error":startup_error,"physics_backend":backend_class,"engine":Engine.get_version_info().string,"physics_domain":"2d","physics_tick_hz":_tick_hz,"completed_ticks":tick,"render_frames":n,"frame_p50_ms":samples[int(n*0.5)] if n>0 else 0.0,"frame_p95_ms":samples[mini(n-1,int(n*0.95))] if n>0 else 0.0,"frame_p99_ms":samples[mini(n-1,int(n*0.99))] if n>0 else 0.0,"display_server":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"hardware_acceptance":false,"actor_count":fleet.actors.size(),"selected_id":fleet.selected_id,"attachments":fleet.attachments.size(),"machinery":machinery.snapshot(),"progress":habitat.progress.duplicate(true),"inventory":habitat.inventory.items.duplicate(true),"gas_balance":habitat.simulation.balance(),"disposition":"EXPERIMENTAL_DRAFT_HOLD"}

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

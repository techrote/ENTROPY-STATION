extends Node
## Single cumulative application. Authorities live in the three injected adapters.
const SAVE_PATH: String = "user://expedition-004/anchorage.json"
const AUTO_PATH: String = "user://expedition-004/anchorage-auto.json"
const SETTINGS_PATH: String = "user://expedition-004/preferences.cfg"
const PHYSICS_PATH: String = "res://physics/expedition/expedition_physics.gd"
const HABITAT_PATH: String = "res://gameplay/expedition/expedition_bridge.gd"
const VIEW_PATH: String = "res://presentation/expedition/expedition_view.gd"
const CHART = preload("res://scenes/expedition/chart.gd")
const SOUNDSCAPE = preload("res://scenes/expedition/soundscape.gd")
const SAVE_STORE = preload("res://core/persistence/habitat_save_store.gd")
var physical = null
var habitat = null
var presentation = null
var soundscape = null
var session: Node
var running: bool = false
var menu: Control
var menu_backdrop: Control
var pause_panel: Control
var help_panel: Control
var field_panel: Control
var diagnostics: Control
var chart_panel: Control
var checkpoint_panel: Control
var chart: Control
var hud: Control
var title_label: Label
var objective_label: Label
var vitals_label: Label
var prompt_label: Label
var message_label: Label
var telemetry_label: Label
var navigation_label: Label
var journal: RichTextLabel
var action_list: VBoxContainer
var inventory_label: Label
var instruments_label: Label
var difficulty_selector: OptionButton
var ship_selector: OptionButton
var continue_button: Button
var menu_message_label: Label
var quality: String = "balanced"
var exposure: float = 1.0
var effects_enabled: bool = true
var light_enabled: bool = true
var occlusion_assist: bool = true
var sound_volume: float = 0.35
var accessible_assist: bool = true
var pending_actions: Array[Dictionary] = []
var last_receipt: Dictionary = {}
var _ui_time: float = 0.0
var _action_signature: String = ""
var _smoke: bool = false
var _smoke_ticks: int = 0
var _capturing: bool = false
var last_combined_capture_path: String = ""
var _journal_lines: Array[String] = []
var _last_sector: String = ""
var test_control: bool = false
var _autosave_clock: float = 0.0
var _autosave_signature: String = ""
var _autosave_retry_s: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 100
	_load_preferences()
	_build_ui()
	var sampler = load("res://scenes/expedition/input_sampler.gd").new()
	sampler.application = self
	sampler.process_physics_priority = -100
	add_child(sampler)
	_smoke = "--portable-smoke" in OS.get_cmdline_user_args() or "--expedition-smoke" in OS.get_cmdline_user_args()
	if _smoke or "--new-expedition" in OS.get_cmdline_user_args():
		var result: Dictionary = start_new()
		if _smoke and not result.get("ok", false):
			print("ES_EXPEDITION_SMOKE=", JSON.stringify({"checks": 1, "failures": [result]}))
			get_tree().quit(1)

func start_new() -> Dictionary:
	_stop_session()
	var Bridge = load(HABITAT_PATH)
	var Physics = load(PHYSICS_PATH)
	var View = load(VIEW_PATH)
	if Bridge == null or Physics == null or View == null:
		return _report({"ok": false, "reason": "The cumulative application files are incomplete."})
	habitat = Bridge.new()
	var difficulty: String = ["relaxed", "standard", "demanding"][difficulty_selector.selected]
	var started: Dictionary = habitat.start(31003, difficulty)
	if not started.get("ok", false):
		return _report(started)
	session = Node.new()
	session.name = "ExpeditionAuthorities"
	session.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(session)
	physical = Physics.new()
	physical.configure(habitat.world, {"inventory_mass_kg": habitat.gameplay.inventory.mass_kg(), "vessel_id": ["utility_shuttle", "salvage_tug", "survey_cutter", "cargo_platform", "eva_rig"][ship_selector.selected]})
	session.add_child(physical)
	if not physical.initialized:
		return _report({"ok": false, "reason": physical.initialization_error})
	var bound: Dictionary = habitat.bind_physical(physical)
	if not bound.get("ok", false):
		return _report(bound)
	physical.pilot_assist = accessible_assist
	presentation = View.new()
	session.add_child(presentation)
	soundscape = SOUNDSCAPE.new()
	session.add_child(soundscape)
	soundscape.set_volume(sound_volume)
	if presentation.has_method("configure"):
		presentation.configure(habitat.world)
	_apply_quality()
	running = true
	menu.hide()
	menu_backdrop.hide()
	pause_panel.hide()
	hud.show()
	get_tree().paused = false
	if get_viewport().gui_get_focus_owner() != null: get_viewport().gui_get_focus_owner().release_focus()
	_action_signature = ""
	_autosave_clock = 0.0
	_autosave_signature = ""
	_autosave_retry_s = 0.0
	menu_message_label.hide()
	_report({"ok": true, "message": "The Anchorage is silent. Bring your vessel to its berth, secure the clamps, and survey the maintenance entrance."})
	return {"ok": true}

func sample_controls(_delta: float) -> void:
	if not running or get_tree().paused or test_control:
		return
	var blocked: bool = field_panel.visible or help_panel.visible or chart_panel.visible or diagnostics.visible or _smoke
	if blocked:
		physical.inject_input(physical.input_bridge.neutral_command(Engine.get_physics_frames(), physical.actor.generation))
		return
	if Input.is_action_just_pressed("es_use"):
		var interaction: Dictionary = physical.interact()
		if interaction.get("reason", "") == "habitat_authorization_required":
			var hatch: Dictionary = interaction.get("hatch", {})
			if not hatch.is_empty():
				pending_actions.append({"action": "hatch", "target": hatch.connection_id, "open": not hatch.open})
			else: field_panel.show()
		else: _report(interaction)
	if Input.is_action_just_pressed("es_dock"): _report(physical.toggle_dock())
	if Input.is_action_just_pressed("es_tether"): _report(physical.toggle_tether())
	if Input.is_action_just_pressed("es_grab"): _report(physical.toggle_grab())
	var location: Dictionary = physical.location_snapshot()
	var planar: bool = location.get("physics_domain", "") == "2d"
	var flying: bool = location.get("aboard", false) or (physical.actor.gravity_m_s2.length_squared() < 0.01 and not physical.actor.grounded)
	physical.inject_input(physical.input_bridge.command(Engine.get_physics_frames(), physical.actor.generation, planar, flying))

func _stop_session() -> void:
	get_tree().paused = false
	if _capturing and is_instance_valid(physical):
		if physical.performance_capture.active: physical.toggle_performance_capture()
		_finish_combined_capture()
	running = false
	if is_instance_valid(session):
		remove_child(session)
		session.free()
	physical = null
	habitat = null
	presentation = null
	soundscape = null
	pending_actions.clear()
	_journal_lines.clear()
	_last_sector = ""

func _physics_process(delta: float) -> void:
	if not running or get_tree().paused:
		return
	if habitat.paused:
		set_paused(true)
		return
	if _pause_incapacitated_explorer(): return
	for command: Dictionary in pending_actions:
		var result: Dictionary
		if command.get("action", "") == "hatch":
			result = habitat.set_hatch(command.target, command.open)
		else:
			result = habitat.perform(command.action, command.get("target", ""), command.get("params", {}))
		_report(result)
		if habitat.paused:
			pending_actions.clear()
			set_paused(true)
			return
	pending_actions.clear()
	var stepped: Dictionary = habitat.advance_fixed(delta)
	if not stepped.get("ok", false):
		_report(stepped)
		set_paused(true)
		return
	if _pause_incapacitated_explorer(): return
	_autosave_clock += delta
	_autosave_retry_s = maxf(0.0, _autosave_retry_s - delta)
	if not _smoke and not test_control and _autosave_retry_s <= 0.0 and _autosave_clock > 10.0 and habitat.pending_s < 0.00001:
		var phase: String = str(physical.location_snapshot().physics_domain) + "|" + str(habitat.gameplay.knowledge.keys()) + "|" + str(habitat.gameplay.safe_compartments.keys())
		if phase != _autosave_signature or _autosave_clock > 90.0:
			var saved: Dictionary = habitat.save_to(AUTO_PATH)
			_autosave_retry_s = 10.0
			if saved.get("ok", false):
				_autosave_signature = phase
				_autosave_clock = 0.0
				continue_button.disabled = false
	if _smoke:
		_smoke_ticks += 1
		if _smoke_ticks == 120:
			var identity: Dictionary = physical.snapshot_state()
			var failures: Array = []
			if not physical.initialized: failures.append("physical_not_initialized")
			if str(PhysicsServer2D.get_class()) != "RapierPhysicsServer2D": failures.append("backend_2d")
			if str(PhysicsServer3D.get_class()) != "RapierPhysicsServer3D": failures.append("backend_3d")
			if habitat.gameplay.player.entity_id != "player:explorer": failures.append("player_identity")
			if float(habitat.gameplay.time_s) < 1.5: failures.append("coupled_clock")
			if presentation == null: failures.append("layered_view_missing")
			var visual: Dictionary = presentation.snapshot() if presentation != null else {}
			if not visual.get("ready", false): failures.append("layered_view_not_ready")
			if int(visual.get("accepted_snapshots", 0)) < 3: failures.append("no_completed_visual_state")
			if visual.get("environment_id", "") != "es:orbital_approach": failures.append("source_art_not_presented")
			print("ES_EXPEDITION_SMOKE=", JSON.stringify({"checks": 9, "failures": failures,
				"source_scene": scene_file_path, "backend_2d": PhysicsServer2D.get_class(), "backend_3d": PhysicsServer3D.get_class(),
				"physical": identity, "presentation": visual, "habitat_time_s": habitat.gameplay.time_s,
				"user_arguments": Array(OS.get_cmdline_user_args()), "project_root": ProjectSettings.globalize_path("res://"),
				"headless": DisplayServer.get_name() == "headless", "hardware_acceptance": false}))
			get_tree().quit(0 if failures.is_empty() else 1)

func _process(delta: float) -> void:
	if not running:
		return
	if _capturing and not physical.performance_capture.active:
		_finish_combined_capture()
	if not get_tree().paused:
		var physical_frame: Dictionary = physical.presentation_state(Engine.get_physics_interpolation_fraction())
		var habitat_frame: Dictionary = habitat.presentation_state()
		var visual_receipt: Dictionary = presentation.submit_state(physical_frame, habitat_frame)
		if not bool(visual_receipt.get("ok", false)):
			_report({"ok": false, "reason": "Presentation paused: " + str(visual_receipt.get("reason", "completed state rejected"))})
			set_paused(true)
			if _smoke:
				print("ES_EXPEDITION_SMOKE=", JSON.stringify({"checks": 9, "failures": [visual_receipt], "source_scene": scene_file_path}))
				get_tree().quit(1)
		soundscape.submit_state(physical_frame, habitat_frame)
	_ui_time += delta
	if _ui_time >= 0.2:
		_ui_time = 0.0
		_refresh_hud()

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			if is_instance_valid(checkpoint_panel) and checkpoint_panel.visible: checkpoint_panel.hide()
			elif help_panel.visible: help_panel.hide()
			elif field_panel.visible: field_panel.hide()
			elif diagnostics.visible: diagnostics.hide()
			elif chart_panel.visible: chart_panel.hide()
			elif running: set_paused(not get_tree().paused)
		KEY_F1: help_panel.visible = not help_panel.visible
		KEY_TAB, KEY_I: field_panel.visible = not field_panel.visible if running else false
		KEY_M: chart_panel.visible = not chart_panel.visible if running else false
		KEY_F3: diagnostics.visible = not diagnostics.visible
		KEY_F9: if running: save_game()
		KEY_F10: continue_game()
		KEY_F11:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		KEY_L:
			light_enabled = not light_enabled
			if presentation != null: presentation.set_survey_enabled(light_enabled)
		KEY_N:
			if running:
				physical.set_guidance(not physical.navigation_assist)
				_report({"ok": true, "message": "Approach guidance " + ("engaged; direct pilot input overrides." if physical.navigation_assist else "disengaged.")})
		KEY_F6:
			if running:
				_toggle_combined_capture()
		_: return
	get_viewport().set_input_as_handled()

func set_paused(value: bool) -> Dictionary:
	if not running:
		return {"ok": false, "reason": "No active expedition"}
	if not value and habitat.paused:
		get_tree().paused = true
		pause_panel.show()
		return _report({"ok": false, "reason": "The expedition's physical and habitat authorities are suspended. Load a coherent checkpoint before resuming."})
	if not value and _incapacitated():
		get_tree().paused = true
		pause_panel.show()
		return _report({"ok": false, "reason": "The explorer is incapacitated. Choose a healthy committed checkpoint to continue."})
	get_tree().paused = value
	pause_panel.visible = value
	return {"ok": true, "paused": value}

func _incapacitated() -> bool:
	return running and habitat != null and float(habitat.gameplay.survival.state.health) <= 0.0

func _pause_incapacitated_explorer() -> bool:
	if not _incapacitated(): return false
	# Stop before automatic publication can replace the last viable checkpoint.
	# This is a menu pause, not a repair of health or physical state.
	pending_actions.clear()
	set_paused(true)
	_report({"ok": false, "reason": "Explorer incapacitated. The expedition is paused and your checkpoints are preserved. Choose a committed checkpoint to recover."})
	return true

func save_game() -> Dictionary:
	if not running:
		return _report({"ok": false, "reason": "Start an expedition before saving."})
	if habitat.paused:
		return _report({"ok": false, "reason": "A suspended authority cannot replace your committed expedition. Load a coherent checkpoint first."})
	if _incapacitated():
		return _report({"ok": false, "reason": "Your committed checkpoints are preserved while the explorer is incapacitated. Choose a healthy checkpoint to recover."})
	var result: Dictionary = habitat.save_to(SAVE_PATH)
	if result.get("ok", false):
		result["message"] = "Expedition saved. The previous committed save is retained for recovery."
		continue_button.disabled = false
	return _report(result)

func continue_game() -> Dictionary:
	var selected: Dictionary = _select_continue_checkpoint([SAVE_PATH, AUTO_PATH])
	if not selected.ok: return _report(selected)
	return load_checkpoint(str(selected.path))

func _select_continue_checkpoint(paths: Array) -> Dictionary:
	var selected: Dictionary = {}
	var failures: Array = []
	for slot: String in paths:
		var loaded: Dictionary = SAVE_STORE.load_save(slot)
		if not loaded.ok:
			failures.append({"path": slot, "reason": loaded.get("reason", "unreadable_checkpoint")})
			continue
		var source: String = str(loaded.get("source_path", slot))
		var modified: int = FileAccess.get_modified_time(source)
		if selected.is_empty() or modified > int(selected.modified):
			selected = {"ok": true, "path": slot, "source_path": source, "modified": modified,
				"revision": loaded.revision, "recovered": loaded.get("recovered", false)}
	return selected if not selected.is_empty() else {"ok": false, "reason": "No readable committed expedition is available. Open Checkpoints to inspect the preserved slots.", "detail": failures}

func load_checkpoint(selected: String) -> Dictionary:
	# SaveStore may recover a missing or damaged primary from its verified
	# predecessor. A raw existence check would bypass that recovery contract.
	var readable: Dictionary = SAVE_STORE.load_save(selected)
	if not readable.ok:
		return _report({"ok": false, "reason": "This checkpoint could not be verified. Choose another committed checkpoint; its files remain preserved.", "detail": readable})
	var had_session: bool = running
	if not running:
		var started: Dictionary = start_new()
		if not started.get("ok", false): return started
	var result: Dictionary = habitat.load_from(selected)
	if result.get("ok", false):
		get_tree().paused = habitat.paused or _incapacitated()
		pause_panel.visible = get_tree().paused
		field_panel.hide()
		chart_panel.hide()
		help_panel.hide()
		diagnostics.hide()
		if is_instance_valid(checkpoint_panel): checkpoint_panel.hide()
		pending_actions.clear()
		_autosave_clock = 0.0
		_autosave_retry_s = 0.0
		presentation.reset_session()
		result["message"] = ("Recovered the previous committed expedition" if bool(result.get("recovered", false)) else "Resumed the committed expedition") + " · revision %d." % int(result.get("revision", 0))
		if habitat.paused: result.message += " Its authorities remain suspended; choose a coherent checkpoint before resuming."
		elif _incapacitated(): result.message += " The explorer is incapacitated; choose a healthy checkpoint to continue."
		_action_signature = ""
	elif not had_session:
		# A failed Continue never leaves a fresh world running or autosaving.
		_stop_session()
		pause_panel.hide()
		hud.hide()
		menu.show()
		menu_backdrop.show()
	return _report(result)

func _open_checkpoints() -> void:
	if is_instance_valid(checkpoint_panel):
		checkpoint_panel.get_parent().remove_child(checkpoint_panel)
		checkpoint_panel.queue_free()
	checkpoint_panel = _panel(menu.get_parent(), Vector2(780, 580), "EXPEDITION CHECKPOINTS", "Choose the state you want to resume.")
	var checkpoint_style: StyleBoxFlat = checkpoint_panel.get_theme_stylebox("panel").duplicate()
	checkpoint_style.bg_color.a = 1.0
	checkpoint_panel.add_theme_stylebox_override("panel", checkpoint_style)
	var box: VBoxContainer = checkpoint_panel.get_meta("body")
	_label(box, "Automatic checkpoints and manual saves are separate. Earlier committed states remain available if a later decision leaves you in danger.", 20)
	for row in [["Manual save", SAVE_PATH], ["Automatic checkpoint", AUTO_PATH], ["Earlier manual save", SAVE_PATH + ".previous"], ["Earlier automatic checkpoint", AUTO_PATH + ".previous"]]:
		var path: String = row[1]
		var readable: Dictionary = SAVE_STORE.load_save(path)
		var exists: bool = bool(readable.get("ok", false))
		var label: String = row[0]
		if exists:
			var modified: int = FileAccess.get_modified_time(str(readable.get("source_path", path)))
			label += "  ·  " + Time.get_datetime_string_from_unix_time(modified).replace("T", " ") + " UTC"
			if bool(readable.get("recovered", false)): label += "  ·  recovered predecessor"
		else: label += "  ·  no readable committed state"
		var button: Button = _button(box, label, func(): load_checkpoint(path))
		button.disabled = not exists
	_button(box, "Close checkpoint selection", func(): checkpoint_panel.hide())

func _report(result: Dictionary) -> Dictionary:
	last_receipt = result.duplicate(true)
	var okay: bool = result.get("ok", result.get("accepted", false))
	var message: String = str(result.get("message", result.get("reason", result.get("error", "Operation accepted." if okay else "Operation was refused."))))
	if not okay: print("ES_EXPEDITION_REFUSAL=", JSON.stringify(result))
	message_label.text = message
	message_label.modulate = Color("d3e8df") if okay else Color("efc08a")
	if not running and is_instance_valid(menu_message_label):
		menu_message_label.text = message
		menu_message_label.modulate = message_label.modulate
		menu_message_label.show()
	_journal_lines.append(("" if okay else "REJECTED  ") + message)
	if _journal_lines.size() > 100: _journal_lines.pop_front()
	journal.text = "\n\n".join(PackedStringArray(_journal_lines))
	return result

func _refresh_hud() -> void:
	var status: Dictionary = habitat.status()
	var suit: Dictionary = status.get("survival", {})
	var location: Dictionary = physical.location_snapshot()
	if bool(location.get("aboard", false)):
		var target: Vector3 = physical.exterior_layout.target_anchor.global_position
		var distance: float = physical.ship.global_position.distance_to(target)
		navigation_label.text = "BERTH  %.1f m\nSPEED  %.2f m/s\n%s\nN  approach guidance" % [distance, physical.ship.linear_velocity.length(), "CLAMP SECURED" if physical.ship.docked else ("GUIDANCE ACTIVE" if physical.navigation_assist else "MANUAL FLIGHT")]
	elif not bool(location.get("is_interior", false)):
		navigation_label.text = "MAINTENANCE AIRLOCK\nRANGE  %.1f m\nT  tether    B  magnetic boots" % physical.actor_position_m().distance_to(Vector3(6, 0, -30))
	else:
		var ambient: Dictionary = status.get("environment", {})
		navigation_label.text = "PRESSURE  %.1f kPa\nTEMPERATURE  %.1f K\n%s" % [float(ambient.get("pressure_pa", 0)) / 1000.0, float(ambient.get("temperature_k", 0)), str(status.get("warnings", [""])[0]) if not status.get("warnings", []).is_empty() else "ATMOSPHERE SUPPORTS THE SUIT"]
	var sector: String = str(location.get("sector_id", ""))
	title_label.text = str(status.get("sector_label", "THE SEPULCHRAL ANCHORAGE")).to_upper() if str(location.get("physics_domain", "")) == "2d" else "THE BROKEN MERIDIAN  /  EXTERIOR"
	objective_label.text = str(status.get("objective", "Approach the maintenance berth."))
	if not physical.ledger.get("dock", false): objective_label.text = "Approach the berth • slow below capture speed • C to secure the docking clamps"
	elif str(location.get("physics_domain", "")) == "3d":
		objective_label.text = "E to disembark • traverse to the maintenance airlock" if bool(location.get("aboard", false)) else "Enter the maintenance airlock with E when in reach • release tether before entry"
	vitals_label.text = "O₂  %3.0f%%      ENERGY  %3.0f%%      SUIT  %3.0f%%\nHEALTH  %3.0f      CARRIED  %.1f kg" % [float(suit.get("oxygen_mol", 0)) / 8.0 * 100, float(suit.get("battery_j", 0)) / 1800000.0 * 100, float(suit.get("suit_integrity", 0)) * 100, float(suit.get("health", 0)), float(status.get("inventory_mass_kg", 0))]
	prompt_label.text = "E  physical interaction     TAB  field equipment     M  chart     F1  controls     ESC  pause"
	var inventory: Dictionary = status.get("inventory", {})
	var inventory_lines: Array[String] = []
	for item: String in inventory: inventory_lines.append("%s  ×%s" % [item.replace("_", " "), inventory[item]])
	inventory_label.text = "CARRIED EQUIPMENT\n" + "\n".join(PackedStringArray(inventory_lines))
	var ambient_now: Dictionary = status.get("environment", {})
	instruments_label.text = "FIELD INSTRUMENTS\nPressure  %.1f kPa\nTemperature  %.1f K\nCarried mass  %.2f kg\nSafe dwell  %.0f s\n\n%s" % [float(ambient_now.get("pressure_pa", 0)) / 1000.0, float(ambient_now.get("temperature_k", 0)), float(status.get("inventory_mass_kg", 0)), float(status.get("safe_dwell_s", 0)), "\n".join(PackedStringArray(status.get("warnings", [])))]
	var complete: Dictionary = status.get("completion", {})
	if bool(complete.get("expedition_complete", false)):
		objective_label.text = "EXPEDITION COMPLETE  •  Ancient equipment recovered  •  " + ("Safe foothold established" if complete.get("persistent_foothold", false) else "Returned to your spacecraft")
	var actions: Array = habitat.available_actions()
	_update_action_buttons(actions)
	if chart_panel.visible: chart.update_chart(habitat.world, location, habitat.simulation.snapshot(), physical.layout_snapshot())
	if sector != _last_sector:
		_last_sector = sector
		if not sector.is_empty() and bool(location.get("is_interior", false)): _report({"ok": true, "message": "Survey location: " + str(status.get("sector_label", sector))})
	if diagnostics.visible:
		var visual: Dictionary = presentation.snapshot()
		telemetry_label.text = "FPS  %.1f\nPhysics tick  %s\nDomain  %s  ·  generation %s\nHabitat time  %.2f s  ·  debt %.3f s\nCarried mass  %.3f kg\nVisual snapshots  %s accepted / %s rejected\nEnvironment  %s\nQuality  %s\nAuthority  %s" % [Engine.get_frames_per_second(), Engine.get_physics_frames(), location.get("physics_domain", ""), location.get("generation", ""), float(status.get("time_s", 0)), float(status.get("pending_s", 0)), float(status.get("inventory_mass_kg", 0)), visual.get("accepted_snapshots", 0), visual.get("rejected_snapshots", 0), visual.get("environment_id", ""), visual.get("quality", quality), "suspended" if habitat.paused else "active"]

func _update_action_buttons(actions: Array) -> void:
	var identities: Array = []
	for action: Dictionary in actions:
		identities.append([action.get("id", action.get("action", "")), action.get("target", action.get("target_id", "")), action.get("params", {})])
	var signature: String = JSON.stringify(identities)
	if signature != _action_signature:
		_action_signature = signature
		for child in action_list.get_children():
			action_list.remove_child(child)
			child.queue_free()
		for action: Dictionary in actions:
			var button: Button = _button(action_list, str(action.get("label", action.get("id", "Action"))), func():
				pending_actions.append({"action": str(action.get("id", action.get("action", ""))), "target": str(action.get("target", action.get("target_id", ""))), "params": action.get("params", {}).duplicate(true)}))
	# Reach, instrument readings and refusal text can change every physical tick.
	# Update those properties without destroying an action under the pointer or
	# losing keyboard focus between press and release.
	for index in range(actions.size()):
		var action: Dictionary = actions[index]
		var button: Button = action_list.get_child(index)
		button.text = str(action.get("label", action.get("id", "Action")))
		button.disabled = not bool(action.get("enabled", false))
		button.tooltip_text = str(action.get("description", "")) + "\n" + str(action.get("reason", ""))

func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 20
	add_child(canvas)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)
	var theme := Theme.new()
	theme.default_font_size = 19
	root.theme = theme
	menu_backdrop = TextureRect.new()
	root.add_child(menu_backdrop)
	menu_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	menu_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	menu_backdrop.texture = load("res://content/architecture/shared/orbital_vista.png")
	menu_backdrop.modulate = Color(0.30, 0.35, 0.36, 1.0)
	menu_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud = Control.new()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var header := VBoxContainer.new()
	header.position = Vector2(40, 28)
	header.size = Vector2(1200, 110)
	hud.add_child(header)
	title_label = _label(header, "THE SEPULCHRAL ANCHORAGE", 25, Color("d8e3da"))
	objective_label = _label(header, "", 20, Color("c1c2a4"))
	navigation_label = _label(hud, "", 18, Color("a8d0ca"))
	navigation_label.position = Vector2(1400, 32)
	navigation_label.size = Vector2(480, 150)
	navigation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var lower := VBoxContainer.new()
	hud.add_child(lower)
	lower.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	lower.offset_left = 40
	lower.offset_top = -154
	lower.offset_right = -40
	vitals_label = _label(lower, "", 19, Color("b0d1c9"))
	message_label = _label(lower, "", 20, Color("e6ddbd"))
	prompt_label = _label(lower, "", 16, Color("95aaa8"))
	hud.hide()
	menu = _panel(root, Vector2(660, 880), "ENTROPY STATION", "THE SEPULCHRAL ANCHORAGE")
	var box: VBoxContainer = menu.get_meta("body")
	_label(box, "A small vessel. An impossible age.\nThe lights ahead were old before your world had a name.", 23, Color("c2d2cd"))
	_label(box, "Pilot, board and investigate the maintenance district. Restore its damaged networks, recover their operating knowledge, and establish a place to return to.", 20)
	_label(box, "Survival", 18)
	difficulty_selector = OptionButton.new()
	for label in ["Relaxed — gradual exposure, time to explore", "Standard — equipment and habitat management", "Demanding — stricter survival"]: difficulty_selector.add_item(label)
	box.add_child(difficulty_selector)
	ship_selector = OptionButton.new()
	for label in ["Utility shuttle · forgiving all-round transport", "Salvage tug · heavy work and towing", "Survey cutter · responsive exploration craft", "Cargo platform · substantial carrying mass", "EVA rig · personal propulsion frame"]: ship_selector.add_item(label)
	box.add_child(ship_selector)
	_button(box, "Begin expedition", start_new)
	var continue_row := HBoxContainer.new()
	box.add_child(continue_row)
	continue_button = _button(continue_row, "Continue expedition", continue_game)
	continue_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(continue_row, "Checkpoints", _open_checkpoints)
	continue_button.disabled = not bool(_select_continue_checkpoint([SAVE_PATH, AUTO_PATH]).get("ok", false))
	menu_message_label = _label(box, "", 16, Color("efc08a"))
	menu_message_label.hide()
	_button(box, "Controls and expedition guide", func(): help_panel.show())
	_button(box, "Graphics and diagnostics", func(): diagnostics.show())
	_button(box, "Independent laboratories", func(): _open_laboratories())
	_button(box, "Exit", func(): get_tree().quit())
	_label(box, "EXPERIMENTAL EVALUATOR  /  ES-004\nPhysical owner acceptance remains pending.", 15, Color("a99b78"))
	pause_panel = _panel(root, Vector2(540, 490), "EXPEDITION PAUSED", "All physical and habitat clocks are paused.")
	box = pause_panel.get_meta("body")
	_button(box, "Resume", func(): set_paused(false))
	_button(box, "Save expedition  ·  F9", save_game)
	_button(box, "Choose a committed checkpoint", _open_checkpoints)
	_button(box, "Controls", func(): help_panel.show())
	_button(box, "Graphics and diagnostics", func(): diagnostics.show())
	_button(box, "Return to title", func(): _stop_session(); pause_panel.hide(); hud.hide(); menu.show(); menu_backdrop.show())
	pause_panel.hide()
	help_panel = _panel(root, Vector2(1080, 850), "FIELD MANUAL", "Physical exploration • persistent discoveries")
	box = help_panel.get_meta("body")
	_label(box, "SPACECRAFT / EVA\nW/S forward/back · A/D strafe · Space/Ctrl rise/descend\nArrow keys pitch/yaw · Q/Z roll · Shift brake · F stability assistance\nC docking clamp · E board, leave vessel or enter an airlock\nB magnetic boots · T tether · R reel in · G grip / release cargo\n\nINTERIORS\nA/D move · W/S climb or thrust vertically in zero gravity\nSpace jump · Ctrl crouch · B magnetic boots\nRelease constraints and stand upright before changing physical domains.\n\nFIELD WORK\nTAB or I opens nearby actions and carried equipment. Approach the actual apparatus; actions outside reach remain unavailable. M opens a topology chart.\nF9 saves · F10 loads · F11 fullscreen · L survey lamp · F3 diagnostics · F6 frame capture\n\nEXPEDITION\nSecure the berth and enter the maintenance airlock. Interpret the workshop diagram and recover its spares. The older service way holds the coolant sleeve. Isolate the generator, repair the coolant return, route reserve power and restore atmosphere. Read the archive sequence before approaching the sentinel. A shelter requires a compartment safe for 30 seconds. Return with your discoveries or save a foothold.", 20)
	_button(box, "Close manual", func(): help_panel.hide())
	help_panel.hide()
	field_panel = _panel(root, Vector2(1220, 850), "FIELD EQUIPMENT", "Operations require physical access. Tooltips explain a refused action.")
	box = field_panel.get_meta("body")
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	box.add_child(columns)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(740, 540)
	columns.add_child(scroll)
	action_list = VBoxContainer.new()
	action_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(action_list)
	var instruments := VBoxContainer.new()
	instruments.custom_minimum_size.x = 370
	instruments.add_theme_constant_override("separation", 20)
	columns.add_child(instruments)
	inventory_label = _label(instruments, "", 18)
	instruments_label = _label(instruments, "", 17, Color("a4c8c2"))
	journal = RichTextLabel.new()
	journal.custom_minimum_size = Vector2(1000, 105)
	journal.scroll_following = true
	box.add_child(journal)
	_button(box, "Return to exploration", func(): field_panel.hide())
	field_panel.hide()
	chart_panel = _panel(root, Vector2(1500, 860), "ANCHORAGE CHART", "The surviving service network")
	box = chart_panel.get_meta("body")
	chart = CHART.new()
	chart.custom_minimum_size = Vector2(1400, 610)
	box.add_child(chart)
	_button(box, "Close chart", func(): chart_panel.hide())
	chart_panel.hide()
	diagnostics = _panel(root, Vector2(900, 850), "GRAPHICS & DIAGNOSTICS", "Settings remain available during ordinary exploration.")
	box = diagnostics.get_meta("body")
	var options := OptionButton.new()
	for label in ["Economy", "Balanced", "Cinematic"]: options.add_item(label)
	options.select(["performance", "balanced", "full"].find(quality))
	options.item_selected.connect(func(index): quality = ["performance", "balanced", "full"][index]; _apply_quality())
	box.add_child(options)
	var slider := HSlider.new()
	slider.min_value = 0.4; slider.max_value = 2.0; slider.step = 0.05; slider.value = exposure
	slider.value_changed.connect(func(value): exposure = value; _apply_quality())
	_label(box, "Exposure", 17); box.add_child(slider)
	_check(box, "Spatial effects", effects_enabled, func(value): effects_enabled = value; _apply_quality())
	_check(box, "Survey light", light_enabled, func(value): light_enabled = value; _apply_quality())
	_check(box, "Occluded explorer silhouette", occlusion_assist, func(value): occlusion_assist = value; _apply_quality())
	_check(box, "Flight stability assistance", accessible_assist, func(value): accessible_assist = value; if physical != null: physical.pilot_assist = value)
	_check(box, "Show registered physical geometry", false, func(value): if presentation != null: presentation.set_geometry_debug(value))
	var map_selector := OptionButton.new()
	for label in ["Lit gameplay", "Albedo", "Normals", "Emissive", "Depth", "Alpha", "Roughness"]: map_selector.add_item(label)
	map_selector.item_selected.connect(func(index): if presentation != null: presentation.set_debug_view(["lit", "albedo", "normal", "emissive", "depth", "alpha", "roughness"][index]))
	box.add_child(map_selector)
	var survival_selector := OptionButton.new()
	for label in ["Relaxed survival", "Standard survival", "Demanding survival"]: survival_selector.add_item(label)
	survival_selector.item_selected.connect(func(index):
		difficulty_selector.select(index)
		if running: _report(habitat.set_difficulty(["relaxed", "standard", "demanding"][index])))
	box.add_child(survival_selector)
	var audio_slider := HSlider.new()
	audio_slider.min_value = 0.0; audio_slider.max_value = 1.0; audio_slider.step = 0.05; audio_slider.value = sound_volume
	audio_slider.value_changed.connect(func(value): sound_volume = value; if soundscape != null: soundscape.set_volume(value))
	_label(box, "Machinery and suit sound  ·  0 mutes", 17)
	box.add_child(audio_slider)
	telemetry_label = _label(box, "Start an expedition to view live telemetry.", 15)
	telemetry_label.custom_minimum_size.y = 210
	var diagnostic_actions := HBoxContainer.new()
	box.add_child(diagnostic_actions)
	_button(diagnostic_actions, "Open captures", _open_captures)
	_button(diagnostic_actions, "Close diagnostics", func(): diagnostics.hide(); _save_preferences())
	diagnostics.hide()
	# Ensure the message surface is available before any operation reports.
	message_label.text = ""

func _open_laboratories() -> void:
	var panel: Control = _panel(menu.get_parent(), Vector2(680, 540), "INDEPENDENT LABORATORIES", "Preserved donor experiments and authoring facilities")
	var box: VBoxContainer = panel.get_meta("body")
	for row in [["Physical foundation", "physical/expedition.tscn"], ["Layered visual exhibition", "visual/exhibition.tscn"], ["Habitat simulation", "habitat/habitat_lab.tscn"]]:
		_button(box, row[0], func(): get_tree().paused = false; get_tree().change_scene_to_file("res://scenes/laboratories/" + row[1]))
	_button(box, "Return", func(): panel.queue_free())

func _open_captures() -> void:
	var directory: String = ProjectSettings.globalize_path("user://physical-captures")
	var created: Error = DirAccess.make_dir_recursive_absolute(directory)
	if created not in [OK, ERR_ALREADY_EXISTS]:
		_report({"ok": false, "reason": "The performance capture folder could not be opened.", "error": created})
		return
	var opened: Error = OS.shell_open(directory)
	if opened != OK: _report({"ok": false, "reason": "The system file browser could not open the performance capture folder.", "error": opened})

func _toggle_combined_capture() -> void:
	if not running: return
	physical.set_meta("es_control_source", "scripted_test" if test_control or _smoke else "human_input")
	var finishing: bool = physical.performance_capture.active
	physical.toggle_performance_capture()
	if finishing:
		if _capturing: _finish_combined_capture()
	elif physical.performance_capture.active:
		presentation.telemetry.start_capture(0, 36000)
		_capturing = true
		_report({"ok": true, "message": "Capturing up to 60 seconds of actual physical cadence and renderer measurements. F6 stops and saves; Open captures shows the report."})

func _finish_combined_capture() -> void:
	if not _capturing or not is_instance_valid(physical) or not is_instance_valid(presentation): return
	_capturing = false
	var context: Dictionary = physical._performance_context()
	var report: Dictionary = {"schema_version": 1, "mission": "ES-EXPEDITION-CONVERGENCE-004",
		"utc": Time.get_datetime_string_from_system(true), "context": context,
		"source": context.get("source", {}).duplicate(true), "build_identity": context.get("build_identity", {}).duplicate(true),
		"physical": physical.last_performance_capture.duplicate(true),
		"visual": {"summary": presentation.telemetry.get_summary(), "raw_samples": presentation.telemetry.get_raw_samples()},
		"evidence_class": "headless_functional_capture" if DisplayServer.get_name() == "headless" else ("interactive_rendered_capture" if context.get("control_source") == "human_input" else "scripted_rendered_capture"),
		"hardware_owner_acceptance": false}
	var directory: String = "user://physical-captures"
	var created: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	if created not in [OK, ERR_ALREADY_EXISTS]:
		_report({"ok": false, "reason": "Combined performance capture could not create its folder.", "error": created})
		return
	var path: String = directory.path_join("expedition-%s-%s-%s.json" % [Time.get_datetime_string_from_system(true).replace(":", "-"), OS.get_process_id(), Time.get_ticks_usec()])
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_report({"ok": false, "reason": "Combined performance capture could not be written.", "error": FileAccess.get_open_error()})
		return
	file.store_string(JSON.stringify(report, "  ", true, true) + "\n")
	file.flush()
	var written: Error = file.get_error()
	file.close()
	if written != OK:
		_report({"ok": false, "reason": "Combined performance capture was not committed.", "error": written})
		return
	last_combined_capture_path = path
	_report({"ok": true, "message": "Saved combined physical and renderer capture. Open captures in Graphics & diagnostics to review it.", "path": path})

func _apply_quality() -> void:
	if presentation != null:
		presentation.set_quality(quality)
		presentation.set_exposure(exposure)
		presentation.set_effects_enabled(effects_enabled)
		presentation.set_survey_enabled(light_enabled)
		presentation.set_occlusion_assist(occlusion_assist)

func _load_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		quality = str(config.get_value("graphics", "quality", "balanced"))
		if quality not in ["performance", "balanced", "full"]: quality = "balanced"
		exposure = clampf(float(config.get_value("graphics", "exposure", 1.0)), 0.4, 2.0)
		effects_enabled = bool(config.get_value("graphics", "effects", true))
		light_enabled = bool(config.get_value("graphics", "survey_light", true))
		occlusion_assist = bool(config.get_value("graphics", "occlusion_assist", true))
		sound_volume = clampf(float(config.get_value("audio", "volume", 0.35)), 0.0, 1.0)

func _save_preferences() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://expedition-004"))
	var config := ConfigFile.new()
	config.set_value("graphics", "quality", quality)
	config.set_value("graphics", "exposure", exposure)
	config.set_value("graphics", "effects", effects_enabled)
	config.set_value("graphics", "survey_light", light_enabled)
	config.set_value("graphics", "occlusion_assist", occlusion_assist)
	config.set_value("audio", "volume", sound_volume)
	config.save(SETTINGS_PATH)

func _panel(parent: Node, dimensions: Vector2, heading: String, subtitle: String) -> Control:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = Vector2(960, 540) - dimensions * 0.5
	panel.size = dimensions
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.055, 0.065, 0.96)
	style.border_color = Color("526c69")
	style.set_border_width_all(1)
	style.set_content_margin_all(26)
	panel.add_theme_stylebox_override("panel", style)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	panel.add_child(body)
	_label(body, heading, 30, Color("e0e3d1"))
	_label(body, subtitle, 17, Color("95b7b0"))
	panel.set_meta("body", body)
	return panel

func _label(parent: Node, text: String, size_px: int = 20, color: Color = Color("c7d3ce")) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.01, 0.02, 0.02, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 3)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 42
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _check(parent: Node, text: String, value: bool, callback: Callable) -> void:
	var button := CheckButton.new()
	button.text = text
	button.button_pressed = value
	button.toggled.connect(callback)
	parent.add_child(button)

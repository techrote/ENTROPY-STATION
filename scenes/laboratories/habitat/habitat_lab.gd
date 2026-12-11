extends Control
## Standalone habitat expedition; shared bootstrap and physics configuration stay intact.
const Expedition = preload("res://scenes/laboratories/habitat/habitat_expedition.gd")
const HabitatView = preload("res://scenes/laboratories/habitat/habitat_view.gd")
const BG = Color("#081018")
const PANEL = Color("#101e29")
const TEXT = Color("#dce8e7")
const MUTED = Color("#8ba3ad")
const TEAL = Color("#77d4c0")
const AMBER = Color("#efbd79")
var model = Expedition.new()
var habitat_view = null
var _telemetry: RichTextLabel
var _warnings: Label
var _inventory: RichTextLabel
var _journal: RichTextLabel
var _systems: RichTextLabel
var _log: RichTextLabel
var _objective: Label
var _clock: Label
var _pause: Button
var _actions: VBoxContainer
var _exits: VBoxContainer
var _action_scroll: ScrollContainer
var _exit_controls: Dictionary = {}
var _tabs: TabContainer
var _profile: OptionButton
var _speed: OptionButton
var _status: Label
var _ui_accumulator: float = 1.0
var _action_signature: String = ""
var _selected_exit: String = ""
var _capture_path: String = ""
var _capture_frames: int = 0
var _capture_started: bool = false
var _new_dialog: ConfirmationDialog
var _new_pause_before: bool = false
var _walk_target: String = ""

func _ready() -> void:
	theme = _make_theme()
	_build_interface()
	var result: Dictionary = model.start()
	if not result.get("ok",false):
		_status.text = "Could not start the habitat expedition: " + str(result)
		push_error(_status.text)
		get_tree().quit(1)
		return
	habitat_view.expedition = model
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--habitat-screenshot="):
			_capture_path = arg.trim_prefix("--habitat-screenshot=")
		elif arg == "--habitat-chart":
			habitat_view.chart_mode = true
	# Reopening the evaluator resumes the exact saved state. A corrupt file is not overwritten.
	if _capture_path.is_empty() and (FileAccess.file_exists(Expedition.SAVE_PATH) or FileAccess.file_exists(Expedition.SAVE_PATH+".previous")):
		var resumed: Dictionary = model.load_from()
		if not resumed.get("ok",false):
			_status.text = "Saved expedition needs attention. The original file is preserved; F9 retries recovery."
	_refresh()

func _make_theme() -> Theme:
	var result: Theme = Theme.new()
	result.default_font = ThemeDB.fallback_font
	result.default_font_size = 16
	result.set_color("font_color","Label",TEXT)
	result.set_color("default_color","RichTextLabel",TEXT)
	result.set_color("font_color","Button",TEXT)
	result.set_color("font_disabled_color","Button",Color("#607780"))
	result.set_color("font_hover_color","Button",TEAL)
	for type in ["Button","OptionButton"]:
		for style in ["normal","hover","pressed","disabled","focus"]:
			var box: StyleBoxFlat = StyleBoxFlat.new()
			box.bg_color = PANEL.lightened(0.08) if style in ["hover","pressed"] else PANEL
			box.border_color = TEAL if style in ["hover","focus"] else Color("#35505b")
			box.set_border_width_all(1)
			box.set_corner_radius_all(4)
			box.content_margin_left = 12
			box.content_margin_right = 12
			box.content_margin_top = 8
			box.content_margin_bottom = 8
			result.set_stylebox(style,type,box)
	var panel: StyleBoxFlat = StyleBoxFlat.new()
	panel.bg_color = PANEL
	panel.border_color = Color("#263f4c")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(5)
	panel.set_content_margin_all(14)
	result.set_stylebox("panel","PanelContainer",panel)
	result.set_constant("separation","VBoxContainer",8)
	result.set_constant("separation","HBoxContainer",10)
	result.set_color("font_selected_color","TabBar",TEAL)
	result.set_color("font_unselected_color","TabBar",MUTED)
	return result

func _build_interface() -> void:
	var background: ColorRect = ColorRect.new()
	background.color = BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,18)
	add_child(margin)
	var outer: VBoxContainer = VBoxContainer.new()
	margin.add_child(outer)
	var header: HBoxContainer = HBoxContainer.new()
	outer.add_child(header)
	var titles: VBoxContainer = VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	var title: Label = Label.new()
	title.text = "ENTROPY STATION"
	title.add_theme_font_size_override("font_size",29)
	titles.add_child(title)
	var subtitle: Label = Label.new()
	subtitle.text = "SEPULCHRAL ANCHORAGE  /  HABITAT EXPEDITION 003"
	subtitle.add_theme_font_size_override("font_size",12)
	subtitle.modulate = MUTED
	titles.add_child(subtitle)
	_pause = _button("Pause · Esc",func(): model.paused = not model.paused; _refresh())
	header.add_child(_pause)
	header.add_child(_button("Chart · Tab",_toggle_chart))
	header.add_child(_button("Save · F5",_save))
	header.add_child(_button("Resume · F9",_load))
	header.add_child(_button("New",_request_new))
	var objective_panel: PanelContainer = PanelContainer.new()
	outer.add_child(objective_panel)
	var objective_row: HBoxContainer = HBoxContainer.new()
	objective_panel.add_child(objective_row)
	_objective = Label.new()
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_objective.modulate = AMBER
	objective_row.add_child(_objective)
	_clock = Label.new()
	_clock.modulate = MUTED
	objective_row.add_child(_clock)
	var middle: HBoxContainer = HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(middle)
	var view_panel: PanelContainer = PanelContainer.new()
	view_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(view_panel)
	habitat_view = HabitatView.new()
	habitat_view.custom_minimum_size = Vector2(450,350)
	habitat_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	habitat_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	habitat_view.exit_selected.connect(_focus_exit)
	view_panel.add_child(habitat_view)
	var sidebar: PanelContainer = PanelContainer.new()
	sidebar.custom_minimum_size = Vector2(390,0)
	middle.add_child(sidebar)
	var side: VBoxContainer = VBoxContainer.new()
	sidebar.add_child(side)
	var readout_title: Label = Label.new()
	readout_title.text = "FIELD INSTRUMENTS"
	readout_title.modulate = TEAL
	readout_title.add_theme_font_size_override("font_size",14)
	side.add_child(readout_title)
	_telemetry = _rich(146)
	side.add_child(_telemetry)
	_warnings = Label.new()
	_warnings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warnings.modulate = AMBER
	_warnings.add_theme_font_size_override("font_size",14)
	side.add_child(_warnings)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_tabs)
	var action_scroll: ScrollContainer = ScrollContainer.new()
	_action_scroll = action_scroll
	action_scroll.name = "Actions"
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(action_scroll)
	var action_stack: VBoxContainer = VBoxContainer.new()
	action_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_scroll.add_child(action_stack)
	_actions = VBoxContainer.new()
	action_stack.add_child(_actions)
	var exits_title: Label = Label.new()
	exits_title.text = "PRESSURE HATCHES"
	exits_title.modulate = TEAL
	exits_title.add_theme_font_size_override("font_size",13)
	action_stack.add_child(exits_title)
	_exits = VBoxContainer.new()
	action_stack.add_child(_exits)
	_inventory = _rich(0)
	_inventory.name = "Kit"
	_tabs.add_child(_inventory)
	_journal = _rich(0)
	_journal.name = "Records"
	_tabs.add_child(_journal)
	_systems = _rich(0)
	_systems.name = "Systems"
	_tabs.add_child(_systems)
	var settings: HBoxContainer = HBoxContainer.new()
	outer.add_child(settings)
	var profile_label: Label = Label.new()
	profile_label.text = "Survival"
	profile_label.modulate = MUTED
	settings.add_child(profile_label)
	_profile = OptionButton.new()
	for mode in ["Relaxed exploration","Standard expedition","Demanding survival"]:
		_profile.add_item(mode)
	_profile.item_selected.connect(func(index: int): _show_receipt(model.set_difficulty(["relaxed","standard","demanding"][index])); _refresh())
	settings.add_child(_profile)
	var speed_label: Label = Label.new()
	speed_label.text = "Time"
	speed_label.modulate = MUTED
	settings.add_child(speed_label)
	_speed = OptionButton.new()
	for speed in ["1× real time","2×","5×","20×"]:
		_speed.add_item(speed)
	_speed.item_selected.connect(func(index: int): model.time_scale = [1.0,2.0,5.0,20.0][index]; _refresh())
	settings.add_child(_speed)
	settings.add_child(_button("Observe 10 seconds",func(): model.queue_wait(10.0)))
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.text = "Experimental · Draft / HOLD"
	_status.modulate = MUTED
	settings.add_child(_status)
	var log_panel: PanelContainer = PanelContainer.new()
	log_panel.custom_minimum_size.y = 118
	outer.add_child(log_panel)
	_log = _rich(86)
	_log.scroll_following = true
	log_panel.add_child(_log)
	_new_dialog = ConfirmationDialog.new()
	_new_dialog.title = "New expedition"
	_new_dialog.dialog_text = "Start a new survey of the maintenance district? The previous committed save stays available until you save the new expedition."
	_new_dialog.confirmed.connect(_new_expedition)
	_new_dialog.canceled.connect(func(): model.paused = _new_pause_before)
	add_child(_new_dialog)

func _rich(height: float) -> RichTextLabel:
	var node: RichTextLabel = RichTextLabel.new()
	node.bbcode_enabled = true
	node.custom_minimum_size.y = height
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL if height <= 0 else Control.SIZE_FILL
	node.selection_enabled = true
	return node

func _button(label: String, callback: Callable) -> Button:
	var node: Button = Button.new()
	node.text = label
	node.pressed.connect(callback)
	return node

func _process(delta: float) -> void:
	if not model.ready:
		return
	var direction: Vector2 = Vector2.ZERO
	if not get_viewport().gui_get_focus_owner() is LineEdit and not _new_dialog.visible and not _profile.get_popup().visible and not _speed.get_popup().visible:
		direction.x = float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
		direction.y = float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))-float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
	if not direction.is_zero_approx():
		_walk_target = ""
	elif not _walk_target.is_empty() and not model.paused:
		if model.distance_to_exit(_walk_target) <= 1.3:
			var target: String = _walk_target
			_walk_target = ""
			_travel(target)
		else:
			var position: Array = model.player_entity.pose_m.position_xyz
			direction = (model.exit_anchor(_walk_target)-Vector2(float(position[0]),float(position[1]))).normalized()
	model.move_local(direction,delta)
	var result: Dictionary = model.advance(delta)
	if not result.get("ok",false):
		_status.text = str(result.get("reason","Simulation stopped"))
	_ui_accumulator += delta
	if _ui_accumulator >= 0.25:
		_ui_accumulator = 0.0
		_refresh()
	if not _capture_path.is_empty() and not _capture_started:
		_capture_frames += 1
		if _capture_frames > 15:
			_capture_started = true
			call_deferred("_capture")

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if _new_dialog.visible or _profile.get_popup().visible or _speed.get_popup().visible:
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			model.paused = not model.paused
		KEY_TAB:
			_toggle_chart()
		KEY_E:
			_action("inspect","")
		KEY_J:
			_tabs.current_tab = 2
		KEY_F5:
			_save()
		KEY_F9:
			_load()
		_:
			return
	get_viewport().set_input_as_handled()
	_refresh()

func _refresh() -> void:
	if not model.ready:
		return
	var status: Dictionary = model.status()
	habitat_view.refresh_snapshot()
	var env: Dictionary = status.environment
	var survival: Dictionary = status.get("survival",{})
	var pressure: float = float(env.get("pressure_pa",0.0))/1000.0
	var oxygen: float = float(env.get("oxygen_partial_pa",0.0))/1000.0
	var temp: float = float(env.get("temperature_k",0.0))
	var hazard_color: String = "#efbd79" if pressure < 50.0 or oxygen < 16.0 else "#77d4c0"
	_telemetry.text = "[color=%s]Pressure  %.1f kPa     O₂  %.1f kPa[/color]\nTemperature  %.1f K / %.1f °C\nRadiation  %.3f mSv/h\n\nSuit O₂  %.1f mol    Integrity  %d%%\nBattery  %.0f kJ       Health  %d%%" % [
		hazard_color,pressure,oxygen,temp,temp-273.15,float(env.get("radiation_sv_s",0.0))*3600000.0,
		float(survival.get("oxygen_mol",0.0)),int(round(float(survival.get("suit_integrity",1.0))*100)),
		float(survival.get("battery_j",0.0))/1000.0,int(round(float(survival.get("health",100.0))))]
	_objective.text = str(status.get("objective","Explore and restore the district."))
	var warning_rows: PackedStringArray = []
	for warning in status.get("warnings",[]):
		warning_rows.append(str(warning))
	_warnings.text = "\n".join(warning_rows)
	_warnings.visible = not warning_rows.is_empty()
	_clock.text = "%02d:%02d elapsed%s" % [int(model.elapsed_s)/60,int(model.elapsed_s)%60," · %.1fs queued" % model.pending_s if model.pending_s>0.5 else ""]
	_pause.text = "Continue · Esc" if model.paused else "Pause · Esc"
	_profile.select(maxi(0,["relaxed","standard","demanding"].find(str(status.get("difficulty","relaxed")))))
	_speed.select(maxi(0,[1.0,2.0,5.0,20.0].find(model.time_scale)))
	_refresh_actions()
	var inventory_text: String = "[color=#77d4c0]EQUIPMENT & SALVAGE[/color]\n\n"
	for item in status.get("inventory",{}):
		inventory_text += "%s  × %s\n" % [str(item).replace("_"," ").capitalize(),str(status.inventory[item])]
	inventory_text += "\nCarried mass  %.1f kg\n\n" % float(status.get("inventory_mass_kg",0.0))
	inventory_text += "Explorer + equipment  %.1f kg\n\n" % float(model.player_entity.mass_kg)
	inventory_text += "Suit servicing and construction are available in Actions. Supplies are consumed only after a successful operation.\n"
	for placement in model.gameplay.snapshot().construction.get("placements",{}).values():
		if placement.get("sector_id")==model.current_sector_id():
			inventory_text += "\n" + str(placement.get("kind","installation")).capitalize() + " · %.2f kg\n" % float(placement.get("mass_kg",0.0))
			var stored: Dictionary = placement.get("state",{}).get("stored_items",{})
			for item in stored:
				inventory_text += "  %s × %s\n" % [str(item).replace("_"," "),str(stored[item])]
			if placement.get("kind")=="beacon":
				inventory_text += "  Battery %.1f kJ\n" % (float(placement.get("state",{}).get("battery_j",0.0))/1000.0)
	_inventory.text = inventory_text
	var game: Dictionary = model.gameplay.snapshot()
	var record_text: String = "[color=#77d4c0]OPERATIONAL KNOWLEDGE[/color]\n\n"
	if game.get("knowledge",{}).is_empty():
		record_text += "Observe physical evidence, then interpret the machinery relationships it reveals.\n"
	for key in game.get("knowledge",{}):
		record_text += "• " + str(key).replace("_"," ").capitalize() + "\n"
	record_text += "\n[color=#77d4c0]RECORDED EVIDENCE[/color]\n\n"
	for discovery in model.world.get("discoveries",[]):
		if game.get("discoveries",{}).has(discovery.id):
			record_text += str(discovery.get("label",discovery.id)) + "\n" + str(discovery.get("observation","")) + "\n\n"
	record_text += "[color=#77d4c0]ESTABLISHED FOOTHOLDS[/color]\n\n"
	for room_id in game.get("safe_compartments",{}):
		record_text += str(model.sector_by_id(str(room_id)).get("label",room_id)) + (" · safe\n" if game.safe_compartments[room_id].get("currently_safe",false) else " · conditions changed\n")
	_journal.text = record_text
	_refresh_systems()
	var rows: Array = []
	for row in model.events.slice(maxi(0,model.events.size()-4)):
		rows.append("[color=#8ba3ad]%05.1fs[/color]  %s" % [float(row.get("time_s",0.0)),str(row.get("message",""))])
	_log.text = "\n".join(PackedStringArray(rows))

func _refresh_actions() -> void:
	var actions: Array = model.actions()
	var exits: Array = model.exits()
	var signature_parts: Array = []
	for edge in exits:
		signature_parts.append([edge.target_id,edge.open_fraction])
	var signature: String = JSON.stringify(actions)+JSON.stringify(signature_parts)+_selected_exit+model.current_sector_id()
	if signature == _action_signature:
		return
	_action_signature = signature
	_clear(_actions)
	_clear(_exits)
	_exit_controls.clear()
	for row in actions:
		var button: Button = _button(str(row.label),_action.bind(str(row.id),str(row.get("target_id","")),row.get("params",{})))
		button.disabled = not bool(row.get("enabled",true))
		button.tooltip_text = str(row.get("description","")) + ("\n"+str(row.get("reason","")) if button.disabled else "")
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_actions.add_child(button)
	for edge in exits:
		var group: VBoxContainer = VBoxContainer.new()
		_exits.add_child(group)
		_exit_controls[str(edge.target_id)] = group
		var label: Label = Label.new()
		label.text = ("› " if edge.target_id == _selected_exit else "") + str(edge.label)
		label.modulate = AMBER if edge.target_id == _selected_exit else TEXT
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		group.add_child(label)
		var row: HBoxContainer = HBoxContainer.new()
		group.add_child(row)
		var opened: bool = float(edge.open_fraction)>0.9
		var hatch: Button = _button("Close hatch" if opened else "Open hatch",_hatch.bind(str(edge.connection_id),not opened))
		hatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(hatch)
		var crossing: Button = _button("Enter",_travel.bind(str(edge.target_id)))
		crossing.disabled = not opened
		crossing.tooltip_text = "Open the pressure hatch first" if not opened else "Cross in the sealed suit"
		row.add_child(crossing)

func _refresh_systems() -> void:
	var sim: Dictionary = model.simulation.snapshot()
	var value: String = "[color=#77d4c0]MACHINERY TELEMETRY[/color]\n\n"
	for id in sim.get("machines",{}):
		var machine: Dictionary = sim.machines[id]
		value += str(machine.get("label",str(id).replace("anchorage:",""))) + "\n"
		var generator: bool = str(machine.get("kind",""))=="generator"
		value += "%s · %.1f K · %.0f W %s\n\n" % [str(machine.get("operating_state","unknown")),float(machine.get("temperature_k",293.15)),float(machine.get("output_w",0.0) if generator else machine.get("delivered_w",0.0)),"output" if generator else "received"]
	value += "[color=#77d4c0]CIRCUITS[/color]\n\n"
	for id in sim.get("circuits",{}):
		var circuit: Dictionary = sim.circuits[id]
		value += str(id).replace("anchorage:","") + " · " + ("closed" if circuit.get("breaker_closed",false) else "isolated") + "\n"
	value += "\n[color=#77d4c0]COOLANT[/color]\n\n"
	for id in sim.get("reservoirs",{}):
		value += str(id).replace("anchorage:","") + " · %.1f kg\n" % float(sim.reservoirs[id].get("mass_kg",0.0))
	value += "\nControls operate the measured state. A repaired component does not refill a reservoir or bypass a thermal latch."
	_systems.text = value

func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _action(id: String, target: String, params: Dictionary = {}) -> void:
	_show_receipt(model.perform(id,target,params))
	_action_signature = ""
	_refresh()

func _hatch(id: String, opened: bool) -> void:
	_show_receipt(model.set_hatch(id,opened))
	_action_signature = ""
	_refresh()

func _travel(id: String) -> void:
	if model.distance_to_exit(id)>1.8:
		_walk_target = id
		_status.text = "Approaching the hatch. Movement keys cancel the approach."
		return
	var result: Dictionary = model.travel(id)
	_show_receipt(result)
	if result.get("ok",false):
		_selected_exit = ""
		habitat_view.chart_mode = false
	_action_signature = ""
	_refresh()

func _focus_exit(id: String) -> void:
	for edge in model.exits():
		if str(edge.target_id)==id:
			_selected_exit = id
			_tabs.current_tab = 0
			_refresh()
			if _exit_controls.has(id):
				_action_scroll.call_deferred("ensure_control_visible",_exit_controls[id])
			return
	_status.text = "Move through connected hatches to survey that location."

func _toggle_chart() -> void:
	habitat_view.chart_mode = not habitat_view.chart_mode

func _save() -> void:
	_show_receipt(model.save_to())
	_refresh()

func _load() -> void:
	_walk_target = ""
	_show_receipt(model.load_from())
	_action_signature = ""
	_refresh()

func _show_receipt(result: Dictionary) -> void:
	_status.text = str(result.get("message","Action completed")) if result.get("ok",false) else str(result.get("reason",result.get("errors","Action unavailable"))).left(100)
	_status.modulate = TEAL if result.get("ok",false) else AMBER

func _request_new() -> void:
	_new_pause_before = model.paused
	model.paused = true
	_new_dialog.popup_centered(Vector2i(560,190))

func _new_expedition() -> void:
	_walk_target = ""
	var prior_revision: int = model.save_revision
	var difficulty: String = ["relaxed","standard","demanding"][_profile.selected]
	_show_receipt(model.start(31003,difficulty))
	model.save_revision = prior_revision
	_action_signature = ""
	_refresh()

func _capture() -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var error: Error = image.save_png(_capture_path)
	if error != OK:
		push_error("Habitat screenshot failed: "+str(error))
		get_tree().quit(1)
	else:
		print("HABITAT_SCREENSHOT ",_capture_path)
		get_tree().quit(0)


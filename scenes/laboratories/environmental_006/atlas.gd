extends Node3D
## ES-006: registered art, isolated collision fixtures, and snapshot-driven machinery.
## One ordinary viewport; the ES-002 compositor and exhibition remain independent.

signal atlas_ready
signal environment_changed(environment_id: String)
signal transition_completed(ok: bool)
signal command_observed(result: Dictionary)

const Renderer = preload("res://presentation/layered/layered_environment.gd")
const Machinery = preload("res://presentation/machinery_006/machinery_presenter.gd")
const FixtureAuthority = preload("res://presentation/machinery_006/lab_fixture_authority.gd")
const Spatial = preload("res://presentation/spatial_006/spatial_stage.gd")
const Effects = preload("res://presentation/fx/spatial_fx.gd")
const Telemetry = preload("res://presentation/telemetry/frame_telemetry.gd")
const Inspection = preload("res://presentation/layered/inspection_environment.gd")
const Sessions = preload("res://presentation/atlas_006/session_store.gd")
const CATALOGUE: String = "res://content/environments_006/catalogue.json"
const QUALITIES := ["performance", "balanced", "full"]
const VIEWS := ["lit", "albedo", "normal", "emissive", "depth", "alpha", "roughness", "ao", "material"]
const INK := Color("#0b1519")
const CREAM := Color("#e9e2d0")
const MUTED := Color("#a8b6af")
const GOLD := Color("#dfb76a")

@export var catalogue_path: String = CATALOGUE

var catalogue: Array = []
var selected_index: int = -1
var ready_ok: bool = false
var current_manifest: Dictionary = {}
var current_entry: Dictionary = {}
var compositor: Node3D
var machinery: Node3D
var spatial: Node3D
var spatial_fx: Node3D
var camera: Camera3D
var fixture: RefCounted
var telemetry: Node
var quality: String = "balanced"
var debug_view: String = "lit"
var effects_enabled: bool = true
var lamp_enabled: bool = true
var relight_gain: float = 1.0
var normal_gain: float = 1.0
var emission_gain: float = 1.0
var paused: bool = false
var last_error: String = ""
var last_command: Dictionary = {}
@export var session_path: String = "user://environmental_006/laboratory-session.json"

var _stage: Node3D
var _locations: Dictionary = {}
var _catalogue_sha256: String = ""
var _world: WorldEnvironment
var _inspection := Inspection.new()
var _transition_busy: bool = false
var _chrome: Control
var _lab: PanelContainer
var _lab_body: VBoxContainer
var _machine_rows: VBoxContainer
var _layer_rows: VBoxContainer
var _stats: Label
var _lab_heading: Label
var _place: Label
var _subtitle: Label
var _context: Label
var _status: Label
var _sequence_label: Label
var _interact: Button
var _location_selector: OptionButton
var _quality_selector: OptionButton
var _view_selector: OptionButton
var _fade: ColorRect
var _ui_timer: float = 0.0
var _lab_enabled: bool = false
var _geometry_enabled: bool = false
var _source_identity: Dictionary = {}

func _ready() -> void:
	name = "EntropyEnvironmentalAtlas006"
	_build_world()
	_build_interface()
	_read_source_identity()
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(catalogue_path)) if FileAccess.file_exists(catalogue_path) else null
	var checked: Dictionary = inspect_catalogue(value)
	if not checked.ok:
		_reject("Atlas could not open: " + str(checked.reason))
		atlas_ready.emit()
		return
	catalogue = value.environments.duplicate(true)
	_lab_heading.text = "MACHINERY CONTRACT STUDY" if value.get("production_locations", true) == false else "ENVIRONMENT WORKBENCH"
	_catalogue_sha256 = FileAccess.get_sha256(catalogue_path)
	for entry: Dictionary in catalogue:
		entry.id = str(entry.get("environment_id", entry.id))
		_location_selector.add_item(str(entry.title))
	var initial: int = 0
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--environment="):
			initial = clampi(argument.trim_prefix("--environment=").to_int(), 0, catalogue.size() - 1)
		elif argument.begins_with("--session-path="):
			session_path = argument.trim_prefix("--session-path=")
		elif argument == "--visual-lab":
			_lab_enabled = true
	ready_ok = load_environment_index(initial)
	set_lab_visible(_lab_enabled)
	telemetry.start_capture(60, 18000)
	atlas_ready.emit()

static func inspect_catalogue(value: Variant) -> Dictionary:
	if not value is Dictionary or value.get("schema_version") != 1 or not value.get("environments") is Array:
		return {"ok": false, "reason": "A versioned environment catalogue is required."}
	if value.environments.is_empty() or value.environments.size() > 64:
		return {"ok": false, "reason": "Catalogue must contain 1..64 locations."}
	var ids: Dictionary = {}
	for entry: Variant in value.environments:
		if not entry is Dictionary or not entry.get("id") is String or str(entry.id).is_empty():
			return {"ok": false, "reason": "Location identifiers must be nonempty and unique."}
		var canonical: Variant = entry.get("environment_id", entry.id)
		if not canonical is String or canonical.is_empty() or ids.has(canonical):
			return {"ok": false, "reason": "Canonical environment identifiers must be nonempty and unique."}
		ids[canonical] = true
		if not entry.get("title") is String or str(entry.title).is_empty():
			return {"ok": false, "reason": "Every location needs a title."}
		for key: String in ["manifest", "machinery", "spatial"]:
			var path: Variant = entry.get(key)
			if not path is String or not path.begins_with("res://content/") or not path.ends_with(".json") or path.contains(".."):
				return {"ok": false, "reason": "Every location needs safe manifest, machinery and spatial sidecars."}
	return {"ok": true}

func _build_world() -> void:
	_world = WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#090e12")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c3d3d1")
	environment.ambient_light_energy = 0.5
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.25
	environment.volumetric_fog_enabled = false
	_world.environment = environment
	_inspection.bind(environment)
	add_child(_world)
	telemetry = Telemetry.new()
	add_child(telemetry)

func load_environment_index(index: int, restore: Dictionary = {}, arrival_anchor: String = "", facing: float = 1.0) -> bool:
	if index < 0 or index >= catalogue.size():
		return _reject("The requested location is outside this catalogue.")
	var entry: Dictionary = catalogue[index]
	var next_stage := Node3D.new()
	next_stage.name = "StagedLocation"
	next_stage.visible = false
	next_stage.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(next_stage)
	var next_renderer = Renderer.new()
	next_stage.add_child(next_renderer)
	var art_result: Dictionary = next_renderer.load_manifest(str(entry.manifest))
	if not art_result.ok:
		return _discard(next_stage, "Art package rejected: " + str(art_result.get("errors", [])))
	var manifest: Dictionary = next_renderer.get_manifest()
	if str(manifest.environment_id) != str(entry.id):
		return _discard(next_stage, "Catalogue and art identities disagree.")
	var next_machinery = Machinery.new()
	next_stage.add_child(next_machinery)
	var machine_result: Dictionary = next_machinery.load_package(str(entry.machinery), manifest)
	if not machine_result.ok:
		return _discard(next_stage, "Machinery package rejected: " + str(machine_result.get("errors", [])))
	var next_fixture = FixtureAuthority.new()
	var fixture_result: Dictionary = next_fixture.configure(next_machinery.get_package())
	if not fixture_result.ok:
		return _discard(next_stage, "Laboratory source rejected: " + str(fixture_result.get("reason", "unknown")))
	var next_spatial = Spatial.new()
	next_stage.add_child(next_spatial)
	next_spatial.set_enabled_input(false)
	var layout_result: Dictionary = next_spatial.load_layout(str(entry.spatial), next_renderer)
	if not layout_result.ok:
		return _discard(next_stage, "Spatial sidecar rejected: " + str(layout_result.get("errors", [])))
	var clearance_result: Dictionary = next_spatial.configure_gate_clearance(next_machinery.get_package())
	if not clearance_result.ok:
		return _discard(next_stage, "Passage clearance rejected: " + str(clearance_result.get("reason", "unknown")))
	var saved: Dictionary = restore if not restore.is_empty() else _locations.get(str(entry.id), {})
	if not saved.is_empty():
		var state_result: Dictionary = next_fixture.restore_state(saved.get("machinery", {}))
		if not state_result.ok:
			return _discard(next_stage, "Saved machinery rejected: " + str(state_result.get("reason", "unknown")))
	var snapshots: Dictionary = next_fixture.snapshots()
	for id: String in snapshots:
		var snapshot_result: Dictionary = next_machinery.apply_snapshot(id, snapshots[id])
		if not snapshot_result.ok:
			return _discard(next_stage, "Initial presentation snapshot rejected: " + str(snapshot_result.get("reason", "unknown")))
		next_spatial.apply_gate_state(id, bool(snapshots[id].state.get("passable", false)), snapshots[id].state)
	# Restore collision gates before the actor: a valid saved pose can occupy the
	# doorway opened by that same saved authoritative fixture state.
	# Both staged locations briefly share one World3D. Ignore only bodies which
	# this successful transaction will retire; otherwise the OLD closed doorway
	# or actor can reject the NEW saved-open pose. Candidate geometry is still
	# admitted by both the pure sidecar guard and the native physics shape query.
	var retiring_bodies: Array[RID] = []
	if is_instance_valid(_stage):
		for body in _stage.find_children("*", "CollisionObject3D", true, false):
			retiring_bodies.append((body as CollisionObject3D).get_rid())
	if not saved.is_empty():
		var pose_result: Dictionary = next_spatial.restore_actor_pose(saved.get("actor", {}), retiring_bodies)
		if not pose_result.ok:
			return _discard(next_stage, "Saved traversal pose rejected: " + str(pose_result.get("reason", "unknown")))
	if not arrival_anchor.is_empty():
		if not next_spatial.teleport_to_anchor(arrival_anchor, facing, retiring_bodies):
			return _discard(next_stage, "Arrival anchor is missing or its actor pose is obstructed.")
	var next_fx = Effects.new()
	next_stage.add_child(next_fx)
	var fx_result: Dictionary = next_fx.set_environment(next_spatial.get_effects_manifest())
	if not fx_result.get("accepted", false):
		return _discard(next_stage, "Spatial effects rejected: " + str(fx_result.get("reason", "unknown")))
	var next_camera := Camera3D.new()
	next_stage.add_child(next_camera)
	next_camera.current = false
	next_renderer.configure_camera(next_camera, get_viewport().get_visible_rect().size.aspect())
	var camera_policy: Dictionary = next_spatial.get_camera_policy(get_viewport().get_visible_rect().size.aspect())
	if camera_policy.get("ok", false):
		next_renderer.set_camera_zoom(float(camera_policy.zoom))
	# Commit as one location. No old visible/collision state is retired before this point.
	_remember_current()
	if is_instance_valid(_stage):
		_stage.visible = false
		_stage.process_mode = Node.PROCESS_MODE_DISABLED
		spatial.set_fixture_authority(false)
		remove_child(_stage)
		_stage.queue_free()
	_stage = next_stage
	compositor = next_renderer
	machinery = next_machinery
	spatial = next_spatial
	fixture = next_fixture
	spatial_fx = next_fx
	camera = next_camera
	fixture.snapshot_ready.connect(_accept_fixture_snapshot)
	machinery.command_requested.connect(_route_command)
	spatial.interaction_requested.connect(_request_anchor_command)
	spatial.transition_requested.connect(_request_passage)
	spatial.fixture_recovered.connect(_set_status)
	spatial.interaction_focus_changed.connect(_focus_changed)
	selected_index = index
	current_manifest = manifest
	current_entry = entry.duplicate(true)
	_stage.name = "Location_" + str(entry.id).validate_node_name()
	_stage.visible = true
	_stage.process_mode = Node.PROCESS_MODE_INHERIT
	camera.current = true
	spatial.set_enabled_input(not _lab_enabled and not paused)
	spatial.set_physics_process(not paused)
	spatial.set_diagnostics_visible(_geometry_enabled)
	spatial.set_lamp_enabled(lamp_enabled)
	ready_ok = true
	last_error = ""
	apply_art_controls()
	set_quality(quality)
	set_debug_view(debug_view)
	_place.text = str(entry.title)
	_subtitle.text = str(entry.get("subtitle", entry.get("description", "")))
	_subtitle.visible = not _subtitle.text.is_empty()
	_sequence_label.text = "%02d / %02d" % [index + 1, catalogue.size()]
	_location_selector.select(index)
	_refresh_location_controls()
	_update_telemetry("exploration")
	_set_status("Location ready. Walk to an interaction point and press F.")
	environment_changed.emit(str(entry.id))
	return true

func _discard(candidate: Node3D, reason: String) -> bool:
	remove_child(candidate)
	candidate.queue_free()
	return _reject(reason)

func _reject(reason: String) -> bool:
	last_error = reason
	_set_status(reason)
	return false

func _remember_current() -> void:
	if ready_ok and fixture != null and is_instance_valid(spatial) and not current_entry.is_empty():
		_locations[str(current_entry.id)] = {"machinery": fixture.export_state(), "actor": spatial.get_actor_pose()}

func _physics_process(delta: float) -> void:
	if ready_ok and fixture != null and not paused:
		fixture.advance(delta)

func _process(delta: float) -> void:
	if not ready_ok:
		return
	machinery.set_camera_pan(compositor.get_camera_pan())
	_ui_timer += delta
	if _ui_timer >= 0.2:
		_ui_timer = 0.0
		_refresh_context()
		if _lab_enabled:
			_refresh_statistics()

func _accept_fixture_snapshot(machine_id: String, snapshot: Dictionary) -> void:
	var result: Dictionary = machinery.apply_snapshot(machine_id, snapshot)
	if not result.ok:
		_reject("Fixture snapshot rejected: " + str(result.get("reason", "unknown")))
		return
	spatial.apply_gate_state(machine_id, bool(snapshot.state.get("passable", false)), snapshot.state)

func _route_command(request: Dictionary) -> void:
	var result: Dictionary = fixture.command(request)
	if result.has("receipt"):
		var receipt_result: Dictionary = machinery.apply_receipt(str(request.machine_id), result.receipt)
		if not receipt_result.ok:
			_reject("Command receipt rejected: " + str(receipt_result.get("reason", "unknown")))
	last_command = result.duplicate(true)
	var accepted: bool = bool(result.get("accepted", false))
	_set_status(("Accepted · " if accepted else "Refused · ") + str(result.get("receipt", {}).get("reason", result.get("reason", request.command))))
	command_observed.emit(result)

func request_machine_command(machine_id: String, command: String, value: Variant = null) -> Dictionary:
	if not ready_ok:
		return {"ok": false, "reason": "No ready location"}
	var requested: Dictionary = machinery.request_command(machine_id, command, value)
	if not requested.ok:
		_set_status("Command request rejected: " + str(requested.get("reason", "unknown")))
	return requested

func _request_anchor_command(_anchor_id: String, machine_id: String, command: String) -> void:
	request_machine_command(machine_id, command)

func _request_passage(environment_id: String, anchor_id: String, outgoing: Dictionary) -> void:
	for index in catalogue.size():
		if str(catalogue[index].id) == environment_id:
			transition_to_index(index, anchor_id, float(outgoing.get("facing", 1.0)))
			return
	_set_status("The connected location is outside this authored collection.")

func transition_to_index(index: int, anchor_id: String = "", facing: float = 1.0) -> void:
	if _transition_busy or not ready_ok:
		return
	_transition_busy = true
	spatial.set_enabled_input(false)
	_update_telemetry("transition")
	var out_tween := create_tween()
	out_tween.tween_property(_fade, "color:a", 1.0, 0.16)
	await out_tween.finished
	var ok: bool = load_environment_index(index, {}, anchor_id, facing)
	var in_tween := create_tween()
	in_tween.tween_property(_fade, "color:a", 0.0, 0.22)
	await in_tween.finished
	_transition_busy = false
	spatial.set_enabled_input(not _lab_enabled and not paused)
	_update_telemetry("exploration")
	transition_completed.emit(ok)

func set_quality(value: String) -> bool:
	if value not in QUALITIES:
		return false
	quality = value
	if ready_ok:
		compositor.set_quality(value)
		spatial_fx.set_quality(value)
		_inspection.set_requested("glow_enabled", value != "performance")
		_inspection.set_requested("volumetric_fog_enabled", false)
		get_viewport().msaa_3d = Viewport.MSAA_2X if value == "full" else Viewport.MSAA_DISABLED
	_quality_selector.select(QUALITIES.find(value))
	_update_telemetry("exploration")
	return true

func set_debug_view(value: String) -> bool:
	if value not in VIEWS:
		return false
	debug_view = value
	_inspection.set_active(value != "lit")
	if ready_ok:
		compositor.set_debug_view(value)
		machinery.set_debug_view(value)
		spatial.visible = value == "lit"
		spatial_fx.set_enabled(effects_enabled and value == "lit")
		machinery.set_effects_enabled(effects_enabled and value == "lit")
	_view_selector.select(VIEWS.find(value))
	_update_telemetry("exploration")
	return true

func set_effects_enabled(enabled: bool) -> void:
	effects_enabled = enabled
	if ready_ok:
		spatial_fx.set_enabled(enabled and debug_view == "lit")
		machinery.set_effects_enabled(enabled and debug_view == "lit")

func apply_art_controls() -> void:
	if not ready_ok:
		return
	compositor.set_normal_strength(normal_gain)
	compositor.set_emission_strength(emission_gain)
	if compositor.has_method("set_relight_strength"):
		compositor.set_relight_strength(relight_gain)

func set_relight_gain(value: float) -> bool:
	if not is_finite(value) or value < 0.0 or value > 4.0:
		return false
	relight_gain = value
	apply_art_controls()
	return true

func set_presentation_visible(enabled: bool) -> void:
	_chrome.visible = enabled

func get_inspection_state() -> Dictionary:
	var state: Dictionary = _inspection.get_state()
	state.merge({"view": debug_view, "effects_requested": effects_enabled,
		"effects_effective": spatial_fx.fx_enabled if ready_ok else false}, true)
	return state

func set_lab_visible(enabled: bool) -> void:
	_lab_enabled = enabled
	_lab.visible = enabled
	if ready_ok:
		spatial.set_enabled_input(not enabled and not paused)
	if enabled:
		_refresh_statistics()

func set_diagnostics_visible(enabled: bool) -> void:
	_geometry_enabled = enabled
	if ready_ok:
		spatial.set_diagnostics_visible(enabled)

func set_paused(enabled: bool) -> void:
	paused = enabled
	if ready_ok:
		spatial.set_enabled_input(not paused and not _lab_enabled)
		spatial.set_physics_process(not paused)
	_set_status("Laboratory motion paused." if paused else "Laboratory motion resumed.")

func save_session(path: String = "") -> Dictionary:
	if not ready_ok:
		return {"ok": false, "reason": "No ready location"}
	_remember_current()
	var result: Dictionary = Sessions.write_session(session_path if path.is_empty() else path, _catalogue_sha256, str(current_entry.id), _locations)
	_set_status("Laboratory session saved." if result.ok else str(result.reason))
	return result

func restore_session(path: String = "") -> Dictionary:
	var read: Dictionary = Sessions.read_session(session_path if path.is_empty() else path, _catalogue_sha256)
	if not read.ok:
		_set_status(str(read.reason))
		return read
	var saved: Dictionary = read.session
	var index: int = -1
	for candidate in catalogue.size():
		if str(catalogue[candidate].id) == str(saved.selected_environment_id):
			index = candidate
	if index < 0:
		return {"ok": false, "reason": "Saved location is absent from the catalogue"}
	# Validate all dormant machine records before replacing the live state.
	for id: String in saved.locations:
		var found: bool = false
		for entry: Dictionary in catalogue:
			if str(entry.id) != id:
				continue
			found = true
			var package: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(entry.machinery)))
			var probe = FixtureAuthority.new()
			var configured: Dictionary = probe.configure(package if package is Dictionary else {})
			var restored: Dictionary = probe.restore_state(saved.locations[id].machinery) if configured.ok else configured
			if not restored.ok:
				return {"ok": false, "reason": "Dormant machinery save rejected: " + str(restored.get("reason", "unknown"))}
			var states: Dictionary = probe.snapshots()
			var passability: Dictionary = Spatial.project_gate_passability(package, states, saved.locations[id].actor)
			var pose_check: Dictionary = Spatial.inspect_saved_pose(str(entry.spatial), saved.locations[id].actor, passability)
			if not pose_check.ok:
				return {"ok": false, "reason": "Dormant actor save rejected: " + str(pose_check.get("reason", "unknown"))}
		if not found:
			return {"ok": false, "reason": "Saved location is unknown: " + id}
	if not load_environment_index(index, saved.locations[str(saved.selected_environment_id)]):
		return {"ok": false, "reason": last_error}
	_locations = saved.locations.duplicate(true)
	_set_status("Laboratory session restored. Actor pose and machinery state recovered.")
	return {"ok": true, "scope": "laboratory_fixture_only"}

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or focus is SpinBox:
		return
	match event.physical_keycode:
		KEY_Q:
			if ready_ok: transition_to_index(posmod(selected_index - 1, catalogue.size()))
		KEY_E:
			if ready_ok: transition_to_index(posmod(selected_index + 1, catalogue.size()))
		KEY_F1:
			set_lab_visible(not _lab_enabled)
		KEY_F5:
			save_session()
		KEY_F9:
			restore_session()
		KEY_C:
			_chrome.visible = not _chrome.visible
		KEY_L:
			lamp_enabled = not lamp_enabled
			if ready_ok: spatial.set_lamp_enabled(lamp_enabled)
		KEY_ESCAPE:
			set_lab_visible(false)
		_:
			return
	get_viewport().set_input_as_handled()

func _build_interface() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 10
	add_child(canvas)
	_chrome = Control.new()
	_chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_chrome)
	var theme := Theme.new()
	theme.default_font_size = 19
	_chrome.theme = theme
	var top := PanelContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 28
	top.offset_top = 22
	top.offset_right = -28
	top.add_theme_stylebox_override("panel", _panel(Color(INK, 0.9), 14))
	_chrome.add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	top.add_child(bar)
	var mark := _label("ENTROPY STATION", 22, CREAM)
	bar.add_child(mark)
	bar.add_child(_label("/  FIELD STUDIES 006", 16, GOLD))
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(space)
	_location_selector = OptionButton.new()
	_location_selector.custom_minimum_size.x = 260
	_location_selector.item_selected.connect(func(index: int): transition_to_index(index))
	bar.add_child(_location_selector)
	_quality_selector = OptionButton.new()
	for title in ["Performance", "Balanced", "Full"]: _quality_selector.add_item(title)
	_quality_selector.select(1)
	_quality_selector.item_selected.connect(func(index: int): set_quality(QUALITIES[index]))
	bar.add_child(_quality_selector)
	bar.add_child(_button("Visual lab · F1", func(): set_lab_visible(not _lab_enabled)))
	var bottom := PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 28
	bottom.offset_right = -28
	bottom.offset_top = -150
	bottom.offset_bottom = -22
	bottom.add_theme_stylebox_override("panel", _panel(Color(INK, 0.88), 12))
	_chrome.add_child(bottom)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	bottom.add_child(body)
	var title_row := HBoxContainer.new()
	body.add_child(title_row)
	_sequence_label = _label("00 / 00", 18, GOLD)
	title_row.add_child(_sequence_label)
	_place = _label("Opening the orbital atlas…", 26, CREAM)
	_place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_place)
	_interact = _button("Interact · F", func():
		if ready_ok:
			var result: Dictionary = spatial.request_nearest_interaction()
			if not result.ok: _set_status(str(result.get("reason", "Move closer."))))
	title_row.add_child(_interact)
	_subtitle = _label("", 16, MUTED)
	body.add_child(_subtitle)
	_context = _label("", 14, GOLD)
	body.add_child(_context)
	_status = _label("Authenticating the authored location…", 13, MUTED)
	body.add_child(_status)
	body.add_child(_label("A D walk   ·   W S climb   ·   Space jump   ·   Ctrl crouch   ·   F interact   ·   Q E locations   ·   L lamp   ·   F5 save / F9 restore   ·   C clean view", 12, MUTED))
	_build_lab()
	_fade = ColorRect.new()
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(INK, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(_fade)

func _build_lab() -> void:
	_lab = PanelContainer.new()
	_lab.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_lab.offset_left = -540
	_lab.offset_right = -28
	_lab.offset_top = 100
	_lab.offset_bottom = 870
	_lab.add_theme_stylebox_override("panel", _panel(Color(INK, 0.97), 18))
	_chrome.add_child(_lab)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_lab.add_child(scroll)
	_lab_body = VBoxContainer.new()
	_lab_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lab_body.add_theme_constant_override("separation", 12)
	scroll.add_child(_lab_body)
	_lab_heading = _label("ENVIRONMENT WORKBENCH", 22, GOLD)
	_lab_body.add_child(_lab_heading)
	var note := _label("Builtin collision and laboratory machinery fixtures. External gameplay authority can replace both. Source image scale and auxiliary maps retain their authored qualifications.", 16, MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lab_body.add_child(note)
	_view_selector = OptionButton.new()
	for view in VIEWS: _view_selector.add_item(str(view).capitalize())
	_view_selector.item_selected.connect(func(index: int): set_debug_view(VIEWS[index]))
	_lab_body.add_child(_view_selector)
	_lab_check("Geometry, anchors and interaction reach", false, set_diagnostics_visible)
	_lab_check("Spatial effects and machinery emission", true, set_effects_enabled)
	_lab_check("Pause laboratory motion", false, set_paused)
	_lab_slider("Exposure", 0.25, 2.0, 1.0, func(value: float): _inspection.set_requested("tonemap_exposure", value))
	_lab_slider("Ambient fill", 0.0, 1.0, 0.5, func(value: float): _world.environment.ambient_light_energy = value)
	_lab_slider("Relighting response", 0.0, 2.0, 1.0, func(value: float):
		set_relight_gain(value))
	_lab_slider("Authored normal strength", 0.0, 2.0, 1.0, func(value: float):
		normal_gain = value
		apply_art_controls())
	_lab_slider("Authored emission", 0.0, 2.0, 1.0, func(value: float):
		emission_gain = value
		apply_art_controls())
	_lab_body.add_child(_label("Art layers", 20, CREAM))
	_layer_rows = VBoxContainer.new()
	_lab_body.add_child(_layer_rows)
	_lab_body.add_child(_label("Laboratory commands", 20, CREAM))
	_machine_rows = VBoxContainer.new()
	_machine_rows.add_theme_constant_override("separation", 8)
	_lab_body.add_child(_machine_rows)
	var row := HBoxContainer.new()
	row.add_child(_button("Save session", func(): save_session()))
	row.add_child(_button("Restore session", func(): restore_session()))
	_lab_body.add_child(row)
	_lab_body.add_child(_button("Open Pale / Breath machinery studies", func():
		get_tree().change_scene_to_file("res://scenes/laboratories/environmental_006/machinery_studies.tscn")))
	_lab_body.add_child(_button("Open five-location ES-006 atlas", func():
		get_tree().change_scene_to_file("res://scenes/laboratories/environmental_006/atlas.tscn")))
	_lab_body.add_child(_button("Open original ES-002 exhibition", func():
		get_tree().change_scene_to_file("res://scenes/laboratories/visual/exhibition.tscn")))
	_lab_body.add_child(_button("Return fixture to entry", func():
		if ready_ok: spatial.teleport_to_anchor("entry")))
	_stats = _label("", 15, MUTED)
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lab_body.add_child(_stats)
	_lab.visible = false

func _refresh_location_controls() -> void:
	for container in [_layer_rows, _machine_rows]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	for layer: Dictionary in current_manifest.layers:
		var check := CheckButton.new()
		check.text = str(layer.id).replace("_", " ").capitalize()
		check.button_pressed = true
		check.toggled.connect(_layer_visibility.bind(str(layer.id)))
		_layer_rows.add_child(check)
	var package: Dictionary = machinery.get_package()
	for machine: Dictionary in package.mechanisms:
		var title := _label(str(machine.get("title", machine.id)), 18, GOLD)
		_machine_rows.add_child(title)
		var description := _label(str(machine.get("description", machine.get("claim", "Snapshot-driven presentation"))), 14, MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_machine_rows.add_child(description)
		var commands := HFlowContainer.new()
		for command: String in machine.commands:
			# Scalar setters are exposed through authored preset buttons; ordinary interaction
			# uses the descriptor's default command and retains reach validation.
			if command in ["set_position", "set_angle", "set_power", "set_frost", "set_pressure_boundary"]:
				continue
			var button := _button(command.replace("_", " ").capitalize(), _lab_command.bind(str(machine.id), command))
			button.add_theme_font_size_override("font_size", 15)
			commands.add_child(button)
		_machine_rows.add_child(commands)

func _lab_command(machine_id: String, command: String) -> void:
	request_machine_command(machine_id, command)

func _layer_visibility(enabled: bool, id: String) -> void:
	if ready_ok: compositor.set_layer_visible(id, enabled)

func _refresh_context() -> void:
	var nearest: Dictionary = spatial.get_nearest_interaction()
	_interact.disabled = not nearest.get("in_reach", false)
	if nearest.is_empty():
		_context.text = "Explore the authored route. Visual laboratory controls remain available above."
	else:
		var title: String = str(nearest.get("title", nearest.get("id", "interaction"))).replace("_", " ")
		_context.text = ("F · " if nearest.get("in_reach", false) else "Nearby · ") + title
		if not nearest.get("in_reach", false):
			_context.text += " · %.1f m from fixture hand" % float(nearest.get("distance_m", 0))
		var machine_id: String = str(nearest.get("machinery_id", nearest.get("required_machine_id", "")))
		if not machine_id.is_empty():
			var state: Dictionary = fixture.get_state(machine_id)
			if not state.is_empty():
				_context.text += "  |  power %d%% · damage %d%%" % [roundi(float(state.get("power_fraction", 0)) * 100), roundi(float(state.get("damage_fraction", 0)) * 100)]
			var clearance_label: String = spatial.get_passage_clearance_label(machine_id)
			if not clearance_label.is_empty():
				_context.text += "  |  " + clearance_label

func _focus_changed(_anchor: Dictionary) -> void:
	_refresh_context()

func _refresh_statistics() -> void:
	if not ready_ok or not is_instance_valid(_stats):
		return
	var render: Dictionary = compositor.get_statistics()
	var mechanism: Dictionary = machinery.get_diagnostics()
	var observations: Dictionary = telemetry.get_summary()
	_stats.text = "%s\n%d art layers · %d full-resolution layer viewports\n%s\nWall frames %s\nSource %s\nDraft / HOLD · owner hardware acceptance pending" % [str(RenderingServer.get_current_rendering_method()), int(render.layer_count), int(render.full_resolution_layer_viewports), str(mechanism), str(observations.get("wall_frame_ms", {})), str(_source_identity.get("source_commit", "local development")).left(12)]

func get_diagnostics() -> Dictionary:
	return {"ready": ready_ok, "environment_id": current_entry.get("id", ""),
		"environment_count": catalogue.size(), "quality": quality, "debug_view": debug_view,
		"renderer": compositor.get_statistics() if ready_ok else {},
		"machinery": machinery.get_diagnostics() if ready_ok else {},
		"actor": spatial.get_actor_pose() if ready_ok else {},
		"camera_policy": spatial.get_camera_policy(get_viewport().get_visible_rect().size.aspect()) if ready_ok else {},
		"session_locations": _locations.size(), "last_error": last_error,
		"authority": "laboratory_fixture_only", "physical_owner_acceptance": false}

func _update_telemetry(phase: String) -> void:
	if not is_instance_valid(telemetry):
		return
	telemetry.set_context({"mission": "ES-006", "phase": phase,
		"environment_id": current_entry.get("id", ""), "quality": quality,
		"surface_view": debug_view, "motion_source": "builtin_collision_laboratory_fixture",
		"machinery_source": "laboratory_fixture", "source_revision": _source_identity.get("source_commit", "UNCOMMITTED_DEVELOPMENT"),
		"target": "Windows 11 / Ryzen 5 5600X / TITAN RTX / 1920x1080 / Forward+",
		"target_is_measurement": false})

func _read_source_identity() -> void:
	var path := "res://presentation/atlas_006/BUILD_IDENTITY.json"
	if FileAccess.file_exists(path):
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if value is Dictionary: _source_identity = value

func _set_status(message: String) -> void:
	if is_instance_valid(_status):
		_status.text = message

func _lab_check(title: String, initial: bool, callback: Callable) -> void:
	var control := CheckButton.new()
	control.text = title
	control.button_pressed = initial
	control.toggled.connect(callback)
	_lab_body.add_child(control)

func _lab_slider(title: String, minimum: float, maximum: float, initial: float, callback: Callable) -> void:
	var row := VBoxContainer.new()
	row.add_child(_label(title, 16, MUTED))
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.01
	slider.value = initial
	slider.value_changed.connect(callback)
	row.add_child(slider)
	_lab_body.add_child(row)

static func _label(text_value: String, size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	return label

static func _button(text_value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button

static func _panel(colour: Color, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style

func _exit_tree() -> void:
	_inspection.set_active(false)
